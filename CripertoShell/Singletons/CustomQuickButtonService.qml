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

    function testScript(commandStr, evalMode, callback) {
        var cmd = (commandStr || "").trim();
        if (cmd === "") {
            if (callback) {
                callback({
                    exitCode: -1,
                    stdout: "",
                    stderr: "Comando vacío",
                    parsed: { active: false, text: "", subtitle: "", icon: "", valid: false, error: "Comando vacío" }
                });
            }
            return;
        }
        if (testProc.running) {
            testProc.running = false;
        }
        root._testCallback = callback;
        root._testEvalMode = evalMode || "auto";
        root._testStdout = "";
        root._testStderr = "";
        testProc.command = ["bash", "-c", cmd];
        testProc.running = true;
    }

    Process {
        id: testProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: root._testStdout = text
        }
        stderr: StdioCollector {
            onStreamFinished: root._testStderr = text
        }
        onExited: (exitCode, exitStatus) => {
            if (root._destroyed) return;
            var cb = root._testCallback;
            var mode = root._testEvalMode;
            root._testCallback = null;
            if (cb) {
                var parsed = QuickLogic.parseStatusOutput(mode, exitCode, root._testStdout);
                cb({
                    exitCode: exitCode,
                    stdout: root._testStdout,
                    stderr: root._testStderr,
                    parsed: parsed
                });
            }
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

            function runStatus() {
                if (root._destroyed || statusCmd.trim() === "" || statusProc.running) return;
                _stdoutBuf = "";
                _stderrBuf = "";
                root._updateButtonState(btnId, { running: true });
                statusProc.command = ["bash", "-c", statusCmd];
                statusProc.running = true;
            }

            function runAction(cmd) {
                if (root._destroyed || !cmd || cmd.trim() === "") return;
                if (actionProc.running) {
                    actionProc.running = false;
                }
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
                onTriggered: runnerItem.runStatus()
            }

            Process {
                id: actionProc
                running: false
                onExited: (exitCode, exitStatus) => {
                    if (root._destroyed) return;
                    runnerItem.runStatus();
                    recheckTimer.restart();
                }
            }

            Process {
                id: statusProc
                running: false
                stdout: StdioCollector {
                    onStreamFinished: runnerItem._stdoutBuf = text
                }
                stderr: StdioCollector {
                    onStreamFinished: runnerItem._stderrBuf = text
                }
                onExited: (exitCode, exitStatus) => {
                    if (root._destroyed) return;
                    var parsed = QuickLogic.parseStatusOutput(runnerItem.evalMode, exitCode, runnerItem._stdoutBuf);
                    root._updateButtonState(runnerItem.btnId, {
                        active: parsed.active,
                        text: parsed.text,
                        subtitle: parsed.subtitle,
                        icon: parsed.icon,
                        running: false,
                        lastExitCode: exitCode,
                        lastError: parsed.valid ? (runnerItem._stderrBuf || "").trim() : parsed.error,
                        lastUpdatedMs: Date.now()
                    });
                }
            }
        }
    }

    Component.onDestruction: {
        root._destroyed = true;
        pollTimer.stop();
        testProc.running = false;
        _testCallback = null;
    }
}
