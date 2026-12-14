pragma Singleton
import QtQuick
import QtQml
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import "SidePanelQuickSettingsLogic.js" as QuickLogic

// CustomQuickButtonService.qml — Ejecuta acciones y scripts de estado para botones personalizados del SidePanel.
Singleton {
    id: root

    property bool panelActive: false
    property var statesById: ({})
    property var _runnersById: ({})
    property bool _destroyed: false

    // Lista filtrada de botones custom con statusCommand activo y colocados actualmente en la grilla
    readonly property var monitoredButtons: {
        var rows = QuickLogic.asArray(SidePanelConfig.quickSettingsRows);
        var activeIds = {};
        for (var i = 0; i < rows.length; i++) {
            var r = rows[i];
            if (!r || r.type !== "tiles") continue;
            var items = QuickLogic.asArray(r.items);
            for (var c = 0; c < items.length; c++) {
                var tid = items[c];
                if (tid && String(tid).indexOf("custom_") === 0) {
                    activeIds[tid] = true;
                }
            }
        }

        var buttons = SidePanelConfig.customQuickButtons || [];
        var out = [];
        for (var j = 0; j < buttons.length; j++) {
            var b = buttons[j];
            if (b && b.id && activeIds[b.id] && b.statusCommand && b.statusCommand.trim() !== "") {
                out.push(b);
            }
        }
        return out;
    }

    readonly property bool hasPollingButtons: {
        var list = root.monitoredButtons;
        for (var i = 0; i < list.length; i++) {
            if (list[i].statusIntervalSec > 0) return true;
        }
        return false;
    }

    function stateFor(btnId) {
        if (!btnId || !statesById[btnId]) {
            return {
                active: false,
                text: "",
                subtitle: "",
                icon: "",
                running: false,
                lastExitCode: 0,
                lastError: "",
                lastUpdatedMs: 0
            };
        }
        return statesById[btnId];
    }

    function _updateButtonState(btnId, patch) {
        if (!btnId || root._destroyed) return;
        var next = Object.assign({}, root.statesById);
        var prev = next[btnId] || stateFor(btnId);
        next[btnId] = Object.assign({}, prev, patch);
        root.statesById = next;
    }

    function _removeButtonState(btnId) {
        if (!btnId || !(btnId in root.statesById)) return;
        var next = Object.assign({}, root.statesById);
        delete next[btnId];
        root.statesById = next;
    }

    function refreshButton(btnId) {
        if (!btnId || root._destroyed) return;
        var runner = root._runnersById[btnId];
        if (runner && typeof runner.runStatus === "function") {
            runner.runStatus();
        }
    }

    function refreshAll() {
        if (root._destroyed) return;
        var list = root.monitoredButtons;
        for (var i = 0; i < list.length; i++) {
            refreshButton(list[i].id);
        }
    }

    function triggerClick(btnObj, isRightClick) {
        if (!btnObj || root._destroyed) return;
        var cmd = isRightClick ? (btnObj.onRightClickCommand || "") : (btnObj.onClickCommand || "");
        cmd = cmd.trim();
        if (cmd === "") return;

        var hasStatus = btnObj.statusCommand && btnObj.statusCommand.trim() !== "";
        if (!hasStatus) {
            Quickshell.execDetached(["bash", "-c", cmd]);
            return;
        }

        var runner = root._runnersById[btnObj.id];
        if (runner && typeof runner.runAction === "function") {
            runner.runAction(cmd);
        } else {
            Quickshell.execDetached(["bash", "-c", cmd]);
        }
    }

    // Prueba única para el editor en ConfigApp
    property var _testCallback: null
    property string _testEvalMode: "auto"
    property string _testStdout: ""
    property string _testStderr: ""
    property int _testSeq: 0
    property int _activeTestSeq: 0
    property var _pendingTestReq: null

    function _launchTestReq(req) {
        if (!req || root._destroyed) return;
        root._activeTestSeq = req.seq;
        root._testCallback = req.callback;
        root._testEvalMode = req.evalMode;
        root._testStdout = "";
        root._testStderr = "";
        testProc.command = ["timeout", "-k", "1s", "8s", "bash", "-c", req.cmd];
        testProc.running = true;
    }

    function testScript(commandStr, evalMode, callback) {
        var cmd = (commandStr || "").trim();
        if (cmd === "") {
            if (callback) {
                callback({
                    exitCode: -1,
                    stdout: "",
                    stderr: I18n.t("config.sidepanel.empty_command", "Comando vacío"),
                    parsed: { active: false, text: "", subtitle: "", icon: "", valid: false, error: "Comando vacío" }
                });
            }
            return;
        }
        root._testSeq += 1;
        var req = {
            seq: root._testSeq,
            cmd: cmd,
            evalMode: evalMode || "auto",
            callback: callback
        };
        if (testProc.running) {
            root._testCallback = null;
            root._pendingTestReq = req;
            testProc.running = false;
            return;
        }
        _launchTestReq(req);
    }

    Process {
        id: testProc
        property bool _exited: false
        property bool _outDone: false
        property bool _errDone: false
        property int _exitCode: 0
        running: false
        function _tryFinish() {
            if (root._destroyed || !_exited || !_outDone || !_errDone) return;
            var exitCode = _exitCode;
            var outBuf = root._testStdout;
            var errOut = root._testStderr;
            root._testStdout = "";
            root._testStderr = "";
            var cb = (root._activeTestSeq === root._testSeq) ? root._testCallback : null;
            var mode = root._testEvalMode;
            root._testCallback = null;
            if (cb) {
                var parsed = (exitCode === 124)
                    ? { active: false, text: "", subtitle: "", icon: "", valid: false, error: I18n.t("config.sidepanel.script_timeout", "Timeout (8s)") }
                    : QuickLogic.parseStatusOutput(mode, exitCode, outBuf);
                if (exitCode === 124 && (!errOut || errOut.trim() === "")) {
                    errOut = I18n.t("config.sidepanel.script_timeout_detail", "El script superó el límite de 8 segundos.");
                }
                cb({
                    exitCode: exitCode,
                    stdout: outBuf,
                    stderr: errOut,
                    parsed: parsed
                });
            }
            if (root._pendingTestReq) {
                var nextReq = root._pendingTestReq;
                root._pendingTestReq = null;
                Qt.callLater(function() {
                    if (!root._destroyed) root._launchTestReq(nextReq);
                });
            }
        }
        onStarted: {
            root._testStdout = "";
            root._testStderr = "";
            _exited = false;
            _outDone = false;
            _errDone = false;
            _exitCode = 0;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                root._testStdout = text || "";
                testProc._outDone = true;
                testProc._tryFinish();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                root._testStderr = text || "";
                testProc._errDone = true;
                testProc._tryFinish();
            }
        }
        onExited: (exitCode, exitStatus) => {
            testProc._exitCode = exitCode;
            testProc._exited = true;
            testProc._tryFinish();
        }
    }

    onPanelActiveChanged: {
        if (panelActive) {
            Qt.callLater(root.refreshAll);
        }
    }

    Timer {
        id: pollTimer
        interval: 1000
        repeat: true
        running: root.panelActive && root.hasPollingButtons
        onTriggered: {
            var now = Date.now();
            var list = root.monitoredButtons;
            for (var i = 0; i < list.length; i++) {
                var b = list[i];
                if (!b || b.statusIntervalSec <= 0) continue;
                var st = root.stateFor(b.id);
                if (!st.running && (now - st.lastUpdatedMs) >= (b.statusIntervalSec * 1000)) {
                    root.refreshButton(b.id);
                }
            }
        }
    }

    Instantiator {
        id: runnersInstantiator
        model: root.monitoredButtons

        delegate: Item {
            id: runnerItem
            required property var modelData

            readonly property string btnId: modelData.id
            readonly property string statusCmd: modelData.statusCommand || ""
            readonly property string evalMode: modelData.statusEvalMode || "auto"

            property string _stdoutBuf: ""
            property string _stderrBuf: ""
            property string _pendingActionCmd: ""

            function runStatus() {
                if (root._destroyed || statusCmd.trim() === "" || statusProc.running) return;
                _stdoutBuf = "";
                _stderrBuf = "";
                root._updateButtonState(btnId, { running: true });
                statusProc.command = ["timeout", "-k", "1s", "5s", "bash", "-c", statusCmd];
                statusProc.running = true;
            }

            function runAction(cmd) {
                if (root._destroyed || !cmd || cmd.trim() === "") return;
                if (actionProc.running) {
                    _pendingActionCmd = cmd;
                    actionProc.running = false;
                    return;
                }
                _pendingActionCmd = "";
                actionProc.command = ["bash", "-c", cmd];
                actionProc.running = true;
            }

            Component.onCompleted: {
                var next = Object.assign({}, root._runnersById);
                next[btnId] = runnerItem;
                root._runnersById = next;
                if (root.panelActive) {
                    Qt.callLater(runnerItem.runStatus);
                }
            }

            Component.onDestruction: {
                _pendingActionCmd = "";
                statusProc.running = false;
                actionProc.running = false;
                recheckTimer.stop();
                var next = Object.assign({}, root._runnersById);
                if (next[btnId] === runnerItem) {
                    delete next[btnId];
                    root._runnersById = next;
                }
            }

            Timer {
                id: recheckTimer
                interval: 220
                repeat: false
                onTriggered: {
                    if (root.panelActive && !root._destroyed) {
                        runnerItem.runStatus();
                    }
                }
            }

            Process {
                id: actionProc
                running: false
                onExited: (exitCode, exitStatus) => {
                    if (root._destroyed) return;
                    if (runnerItem._pendingActionCmd !== "") {
                        var nextCmd = runnerItem._pendingActionCmd;
                        runnerItem._pendingActionCmd = "";
                        Qt.callLater(function() {
                            if (!root._destroyed) runnerItem.runAction(nextCmd);
                        });
                        return;
                    }
                    if (root.panelActive) {
                        runnerItem.runStatus();
                        recheckTimer.restart();
                    }
                }
            }

            Process {
                id: statusProc
                property bool _exited: false
                property bool _outDone: false
                property bool _errDone: false
                property int _exitCode: 0
                running: false
                function _tryFinish() {
                    if (root._destroyed || !_exited || !_outDone || !_errDone) return;
                    var exitCode = _exitCode;
                    var outBuf = runnerItem._stdoutBuf;
                    var errBuf = runnerItem._stderrBuf;
                    runnerItem._stdoutBuf = "";
                    runnerItem._stderrBuf = "";
                    var parsed = (exitCode === 124)
                        ? { active: false, text: "", subtitle: "", icon: "", valid: false, error: "statusCmd timeout (5s)" }
                        : QuickLogic.parseStatusOutput(runnerItem.evalMode, exitCode, outBuf);
                    var errText = parsed.valid ? (errBuf || "").trim() : parsed.error;
                    if (!parsed.valid && errText !== "") {
                        console.warn("[CustomQuickButtonService]", runnerItem.btnId, errText);
                    }
                    root._updateButtonState(runnerItem.btnId, {
                        active: parsed.active,
                        text: parsed.text,
                        subtitle: parsed.subtitle,
                        icon: parsed.icon,
                        running: false,
                        lastExitCode: exitCode,
                        lastError: errText,
                        lastUpdatedMs: Date.now()
                    });
                }
                onStarted: {
                    runnerItem._stdoutBuf = "";
                    runnerItem._stderrBuf = "";
                    _exited = false;
                    _outDone = false;
                    _errDone = false;
                    _exitCode = 0;
                }
                stdout: StdioCollector {
                    onStreamFinished: {
                        runnerItem._stdoutBuf = text || "";
                        statusProc._outDone = true;
                        statusProc._tryFinish();
                    }
                }
                stderr: StdioCollector {
                    onStreamFinished: {
                        runnerItem._stderrBuf = text || "";
                        statusProc._errDone = true;
                        statusProc._tryFinish();
                    }
                }
                onExited: (exitCode, exitStatus) => {
                    statusProc._exitCode = exitCode;
                    statusProc._exited = true;
                    statusProc._tryFinish();
                }
            }
        }
    }

    Component.onDestruction: {
        root._destroyed = true;
        pollTimer.stop();
        testProc.running = false;
        _testCallback = null;
        _pendingTestReq = null;
    }
}
