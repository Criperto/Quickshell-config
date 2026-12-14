pragma Singleton
// UpdateState.qml — Estado unificado (SSOT) para verificación, selección de ramas
// y ejecución de actualizaciones de CripertoOS / CripertoShell / Hyprland / paquetes / dotfiles.
//
// Lee y persiste sus opciones en $XDG_CONFIG_HOME/cripertoshell/updates.conf vía ConfigBinder.

import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    // Opciones persistidas en updates.conf (auto-regeneradas si falta el .conf)
    property bool notifyOnStartup: true
    property bool includeOptionalDots: false
    property bool installMissingPackages: true
    property bool syncSystemWide: true
    property string channelBranch: ""
    property bool customBranchesMode: false
    property string osBranchOverride: ""
    property string qsBranchOverride: ""
    property string hyprBranchOverride: ""

    readonly property var schema: [
        {
            "key": "notifyOnStartup",
            "type": "bool",
            "default": true,
            "comment": "Buscar actualizaciones al iniciar sesión (excluye reloads)"
        },
        {
            "key": "includeOptionalDots",
            "type": "bool",
            "default": false,
            "comment": "Incluir otros .confs opcionales (OS/dots) al actualizar"
        },
        {
            "key": "installMissingPackages",
            "type": "bool",
            "default": true,
            "comment": "Detectar e instalar paquetes faltantes o nuevos de packages.txt"
        },
        {
            "key": "syncSystemWide",
            "type": "bool",
            "default": true,
            "comment": "Sincronizar /etc/skel y binarios compartidos (solo sudoers)"
        },
        {
            "key": "channelBranch",
            "type": "string",
            "default": "",
            "comment": "Rama objetivo unificada para actualizaciones/betas (vacío = rama actual)"
        },
        {
            "key": "customBranchesMode",
            "type": "bool",
            "default": false,
            "comment": "Permitir elegir ramas distintas por cada repositorio"
        },
        {
            "key": "osBranchOverride",
            "type": "string",
            "default": "",
            "comment": "Rama objetivo para CripertoOS (en modo ramas individuales)"
        },
        {
            "key": "qsBranchOverride",
            "type": "string",
            "default": "",
            "comment": "Rama objetivo para CripertoShell (en modo ramas individuales)"
        },
        {
            "key": "hyprBranchOverride",
            "type": "string",
            "default": "",
            "comment": "Rama objetivo para Hyprland-config (en modo ramas individuales)"
        }
    ]

    ConfigBinder {
        id: updatesBinder
        target: root
        configName: "updates"
    }

    // Estado de comprobación en vivo
    property bool checking: false
    property bool hasChecked: false
    property bool offline: false
    property string lastError: ""
    property string lastCheckedAt: ""
    property bool hasRollback: false
    property string lastBackupAt: ""
    property bool hasUpdates: false
    property int totalUpdatesCount: 0

    // CripertoOS
    property string osBranch: "main"
    property string osActiveBranch: "main"
    property string osLocalCommit: ""
    property string osRemoteCommit: ""
    property int osBehind: 0
    property string osStatus: "unknown"

    // CripertoShell
    property string qsBranch: "main"
    property string qsActiveBranch: "main"
    property string qsLocalCommit: ""
    property string qsRemoteCommit: ""
    property int qsBehind: 0
    property bool qsIsGitDev: false
    property bool qsDirty: false
    property string qsStatus: "unknown"

    // Hyprland-config
    property string hyprBranch: "main"
    property string hyprActiveBranch: "main"
    property string hyprLocalCommit: ""
    property string hyprRemoteCommit: ""
    property int hyprBehind: 0
    property bool hyprIsGitDev: false
    property bool hyprDirty: false
    property int hyprLocalOverrides: 0
    property string hyprStatus: "unknown"

    // Otros dotfiles opcionales
    property int dotsOutdatedCount: 0
    property int dotsConflictCount: 0
    property var dotsChangedFiles: []

    // Paquetes faltantes / nuevos / criperto-notes
    property var missingPacmanPkgs: []
    property var missingAurPkgs: []
    property string notesLocalVersion: ""
    property string notesRemoteVersion: ""
    property bool notesUpdateAvailable: false

    // Integridad local y meta-paquete quickshell-deps
    property var brokenFiles: []
    property var luaErrors: []
    property var missingBins: []
    property string depsMetaStatus: "unknown"

    // Ramas remotas detectadas para testing/betas
    property bool loadingBranches: false
    property bool branchesLoaded: false
    property var availableOsBranches: ["main"]
    property var availableQsBranches: ["main"]
    property var availableHyprBranches: ["main"]
    property var availableAllBranches: ["main"]

    readonly property int missingPkgsCount:
        (missingPacmanPkgs ? missingPacmanPkgs.length : 0) +
        (missingAurPkgs ? missingAurPkgs.length : 0) +
        (notesUpdateAvailable ? 1 : 0)

    readonly property bool hasBranchNotFound:
        osStatus === "branch_not_found" ||
        qsStatus === "branch_not_found" ||
        hyprStatus === "branch_not_found"

    readonly property bool hasBranchSwitchPending:
        osStatus === "branch_switch" ||
        qsStatus === "branch_switch" ||
        hyprStatus === "branch_switch"

    readonly property bool hasIntegrityIssues:
        (brokenFiles && brokenFiles.length > 0) ||
        (luaErrors && luaErrors.length > 0) ||
        (missingBins && missingBins.length > 0)

    property bool _pendingStartupNotify: false
    property bool _startupCheckDone: false
    property bool _startupNotified: false

    function _assign(propName, val) {
        if (root[propName] !== val) {
            root[propName] = val;
        }
    }

    function _extractJsonObjectLine(rawText) {
        var trimmed = (rawText || "").trim();
        if (trimmed === "") return "";
        if (trimmed.startsWith("{") && trimmed.endsWith("}")) return trimmed;
        var lines = trimmed.split(/\r?\n/);
        for (var i = lines.length - 1; i >= 0; i--) {
            var line = lines[i].trim();
            if (line.startsWith("{") && line.endsWith("}")) {
                return line;
            }
        }
        return trimmed;
    }

    function _buildBranchCliArgs() {
        var args = [];
        if (root.customBranchesMode) {
            var ob = (root.osBranchOverride || "").trim();
            var qb = (root.qsBranchOverride || "").trim();
            var hb = (root.hyprBranchOverride || "").trim();
            if (ob !== "") args.push("--os-branch=" + ob);
            if (qb !== "") args.push("--qs-branch=" + qb);
            if (hb !== "") args.push("--hypr-branch=" + hb);
        } else {
            var ch = (root.channelBranch || "").trim();
            if (ch !== "") args.push("--channel=" + ch);
        }
        return args;
    }

    function _applyCheckPayload(rawText, isStartupCheck) {
        var jsonStr = _extractJsonObjectLine(rawText);
        if (jsonStr === "") {
            if (!isStartupCheck) {
                _assign("lastError", I18n.t("config.updates.error_empty", "Empty response while checking updates."));
            }
            return;
        }

        var data = null;
        try {
            data = JSON.parse(jsonStr);
        } catch (e) {
            if (!isStartupCheck) {
                _assign("lastError", I18n.t("config.updates.error_parse", "Could not parse update status response."));
            }
            return;
        }

        if (!data || typeof data !== "object") return;
        if (data.skippedReload === true) return;

        _assign("offline", !!data.offline);
        _assign("lastError", data.error ? String(data.error) : "");
        _assign("lastCheckedAt", data.checkedAt ? String(data.checkedAt) : "");
        _assign("hasRollback", !!data.hasRollback);
        _assign("lastBackupAt", data.lastBackupAt ? String(data.lastBackupAt) : "");
        _assign("hasChecked", true);

        if (data.os && typeof data.os === "object") {
            _assign("osBranch", String(data.os.branch || "main"));
            _assign("osActiveBranch", String(data.os.activeBranch || data.os.branch || "main"));
            _assign("osLocalCommit", String(data.os.localCommit || ""));
            _assign("osRemoteCommit", String(data.os.remoteCommit || ""));
            _assign("osBehind", Number(data.os.behind || 0));
            _assign("osStatus", String(data.os.status || "unknown"));
        }

        if (data.quickshell && typeof data.quickshell === "object") {
            _assign("qsBranch", String(data.quickshell.branch || "main"));
            _assign("qsActiveBranch", String(data.quickshell.activeBranch || data.quickshell.branch || "main"));
            _assign("qsLocalCommit", String(data.quickshell.localCommit || ""));
            _assign("qsRemoteCommit", String(data.quickshell.remoteCommit || ""));
            _assign("qsBehind", Number(data.quickshell.behind || 0));
            _assign("qsIsGitDev", !!data.quickshell.isGitDev);
            _assign("qsDirty", !!data.quickshell.dirty);
            _assign("qsStatus", String(data.quickshell.status || "unknown"));
        }

        if (data.hyprland && typeof data.hyprland === "object") {
            _assign("hyprBranch", String(data.hyprland.branch || "main"));
            _assign("hyprActiveBranch", String(data.hyprland.activeBranch || data.hyprland.branch || "main"));
            _assign("hyprLocalCommit", String(data.hyprland.localCommit || ""));
            _assign("hyprRemoteCommit", String(data.hyprland.remoteCommit || ""));
            _assign("hyprBehind", Number(data.hyprland.behind || 0));
            _assign("hyprIsGitDev", !!data.hyprland.isGitDev);
            _assign("hyprDirty", !!data.hyprland.dirty);
            _assign("hyprLocalOverrides", Number(data.hyprland.localOverrides || 0));
            _assign("hyprStatus", String(data.hyprland.status || "unknown"));
        }

        if (data.dots && typeof data.dots === "object") {
            _assign("dotsOutdatedCount", Number(data.dots.outdatedCount || 0));
            _assign("dotsConflictCount", Number(data.dots.conflictCount || 0));
            root.dotsChangedFiles = Array.isArray(data.dots.changedFiles) ? data.dots.changedFiles : [];
        }

        if (data.packages && typeof data.packages === "object") {
            root.missingPacmanPkgs = Array.isArray(data.packages.missingPacman) ? data.packages.missingPacman : [];
            root.missingAurPkgs = Array.isArray(data.packages.missingAur) ? data.packages.missingAur : [];
            _assign("notesLocalVersion", String(data.packages.notesLocalVersion || ""));
            _assign("notesRemoteVersion", String(data.packages.notesRemoteVersion || ""));
            _assign("notesUpdateAvailable", !!data.packages.notesUpdateAvailable);
        }

        if (data.integrity && typeof data.integrity === "object") {
            root.brokenFiles = Array.isArray(data.integrity.brokenFiles) ? data.integrity.brokenFiles : [];
            root.luaErrors = Array.isArray(data.integrity.luaErrors) ? data.integrity.luaErrors : [];
            root.missingBins = Array.isArray(data.integrity.missingBins) ? data.integrity.missingBins : [];
            _assign("depsMetaStatus", String(data.integrity.depsMetaStatus || "unknown"));
        }

        _assign("hasUpdates", !!data.hasUpdates);
        _assign("totalUpdatesCount", Number(data.totalUpdatesCount || 0));

        if (isStartupCheck && data.hasUpdates && root.notifyOnStartup && !root._startupNotified) {
            root._startupNotified = true;
            root._sendStartupNotification();
        }
    }

    function _applyBranchesPayload(rawText) {
        var jsonStr = _extractJsonObjectLine(rawText);
        if (jsonStr === "") return;
        var data = null;
        try {
            data = JSON.parse(jsonStr);
        } catch (e) {
            return;
        }
        if (!data || typeof data !== "object") return;
        if (Array.isArray(data.os) && data.os.length > 0) root.availableOsBranches = data.os;
        if (Array.isArray(data.quickshell) && data.quickshell.length > 0) root.availableQsBranches = data.quickshell;
        if (Array.isArray(data.hyprland) && data.hyprland.length > 0) root.availableHyprBranches = data.hyprland;
        if (Array.isArray(data.common) && data.common.length > 0) root.availableAllBranches = data.common;
        if (!data.offline) _assign("branchesLoaded", true);
    }

    function _sendStartupNotification() {
        var parts = [];
        if (root.qsBehind > 0)
            parts.push("CripertoShell (" + root.qsBehind + ")");
        if (root.hyprBehind > 0)
            parts.push("Hyprland (" + root.hyprBehind + ")");
        if (root.osBehind > 0)
            parts.push("CripertoOS (" + root.osBehind + ")");
        if (root.installMissingPackages && root.missingPkgsCount > 0)
            parts.push(I18n.t("config.updates.notif_packages", "Packages") + " (" + root.missingPkgsCount + ")");
        if (root.includeOptionalDots && root.dotsOutdatedCount > 0)
            parts.push("Dotfiles (" + root.dotsOutdatedCount + ")");

        var body = parts.length > 0
            ? I18n.t("config.updates.notif_body_list", "Available:") + " " + parts.join(" · ")
            : I18n.t("config.updates.notif_body_generic", "Open Settings → Updates to review and update.");

        var openLabel = I18n.t("config.updates.notif_action", "Open Updates");
        var title = I18n.t("config.updates.notif_title", "Dotfiles updates available");

        if (notifyProc.running) notifyProc.running = false;
        notifyProc.selectedAction = "";
        notifyProc.command = [
            "notify-send",
            "--urgency=low",
            "--app-name=" + I18n.t("config.updates.title", "Updates"),
            "--icon=system-software-update",
            "--action=open=" + openLabel,
            title,
            body
        ];
        notifyProc.running = true;
    }

    function checkUpdates(isStartupCheck) {
        if (root.checking) return;
        var startup = !!isStartupCheck;
        if (startup && (!root.notifyOnStartup || root._startupCheckDone)) return;
        if (startup) root._startupCheckDone = true;

        root._pendingStartupNotify = startup;
        _assign("checking", true);
        if (!startup) _assign("lastError", "");

        var script = ConfigIO.shellDir + "/scripts/cli/criperto-update";
        var args = ["bash", script, "--check-updates", "--json"];
        if (startup) args.push("--startup");
        var bArgs = _buildBranchCliArgs();
        for (var i = 0; i < bArgs.length; i++) args.push(bArgs[i]);

        checkProc.collectedOut = "";
        checkProc.collectedErr = "";
        checkProc.command = args;
        checkProc.running = true;
    }

    function fetchAvailableBranches() {
        if (root.loadingBranches) return;
        _assign("loadingBranches", true);
        var script = ConfigIO.shellDir + "/scripts/cli/criperto-update";
        branchesProc.collectedOut = "";
        branchesProc.command = ["bash", script, "--list-branches", "--json"];
        branchesProc.running = true;
    }

    function selectUnifiedBranch(branchName) {
        var b = (branchName || "").trim();
        _assign("channelBranch", b);
        if (!root.checking) checkUpdates(false);
    }

    function selectRepoBranch(repoKey, branchName) {
        var b = (branchName || "").trim();
        if (repoKey === "os") _assign("osBranchOverride", b);
        else if (repoKey === "qs") _assign("qsBranchOverride", b);
        else if (repoKey === "hypr") _assign("hyprBranchOverride", b);
        if (!root.checking) checkUpdates(false);
    }

    function resetBranchesToMain() {
        _assign("customBranchesMode", false);
        _assign("channelBranch", "main");
        _assign("osBranchOverride", "");
        _assign("qsBranchOverride", "");
        _assign("hyprBranchOverride", "");
        if (!root.checking) checkUpdates(false);
    }

    function triggerStartupCheckIfNeeded() {
        if (root._startupCheckDone || !root.notifyOnStartup) return;
        if (NotificationStore.isSecondaryProcess || NotificationStore._wasReload) return;
        startupDelayTimer.restart();
    }

    function launchUpdateTerminal(repairMode) {
        var updScript = ConfigIO.shellDir + "/scripts/cli/criperto-update";
        var openTerm = ConfigIO.shellDir + "/scripts/lib/open-terminal.sh";
        var args = [
            "bash", openTerm, "--",
            "bash", updScript,
            "--pause-on-exit",
            "--update-dots=" + (root.includeOptionalDots ? "all" : "none"),
            "--conflict-policy=ask"
        ];
        if (repairMode === true || root.hasIntegrityIssues) args.push("--repair");
        if (!root.installMissingPackages) args.push("--skip-pkgs");
        if (!root.syncSystemWide || !UsersState.currentUserIsSudoer) args.push("--no-system-wide");
        var bArgs = _buildBranchCliArgs();
        for (var i = 0; i < bArgs.length; i++) args.push(bArgs[i]);
        Quickshell.execDetached(args);
    }

    function launchRollbackTerminal() {
        var updScript = ConfigIO.shellDir + "/scripts/cli/criperto-update";
        var openTerm = ConfigIO.shellDir + "/scripts/lib/open-terminal.sh";
        Quickshell.execDetached([
            "bash", openTerm, "--",
            "bash", updScript, "--rollback", "--pause-on-exit"
        ]);
    }

    property bool _destroyed: false

    Timer {
        id: startupDelayTimer
        property int waitCount: 0
        interval: 2800
        repeat: false
        onTriggered: {
            if (NotificationStore.isSecondaryProcess || NotificationStore._wasReload) return;
            if (updatesBinder._loading && waitCount < 6) {
                waitCount++;
                startupDelayTimer.interval = 400;
                startupDelayTimer.restart();
                return;
            }
            if (!root.notifyOnStartup) return;
            root.checkUpdates(true);
        }
    }

    Process {
        id: checkProc
        property string collectedOut: ""
        property string collectedErr: ""
        property bool _exited: false
        property bool _outDone: false
        property bool _errDone: false
        property int _exitCode: 0
        running: false
        function _tryFinish() {
            if (root._destroyed || !_exited || !_outDone || !_errDone) return;
            var exitCode = _exitCode;
            var out = (collectedOut || "").trim();
            var err = (collectedErr || "").trim();
            collectedOut = "";
            collectedErr = "";
            var isStartup = root._pendingStartupNotify;
            root._pendingStartupNotify = false;
            root._assign("checking", false);
            if (exitCode !== 0 && out.indexOf("{") === -1) {
                if (!isStartup) {
                    var errDetail = err.split("\n")[0] || "";
                    var msg = I18n.t("config.updates.error_exec", "Update check failed (code {code}).").replace("{code}", String(exitCode));
                    root._assign("lastError", errDetail ? (msg + " (" + errDetail + ")") : msg);
                }
                return;
            }
            if (out === "") {
                if (!isStartup) {
                    var errEmpty = err.split("\n")[0] || "";
                    root._assign("lastError", errEmpty || I18n.t("config.updates.error_empty", "Empty response while checking updates."));
                }
                return;
            }
            root._applyCheckPayload(out, isStartup);
        }
        onStarted: {
            collectedOut = "";
            collectedErr = "";
            _exited = false;
            _outDone = false;
            _errDone = false;
            _exitCode = 0;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                checkProc.collectedOut = text || "";
                checkProc._outDone = true;
                checkProc._tryFinish();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                checkProc.collectedErr = text || "";
                checkProc._errDone = true;
                checkProc._tryFinish();
            }
        }
        onExited: (exitCode, exitStatus) => {
            checkProc._exitCode = exitCode;
            checkProc._exited = true;
            checkProc._tryFinish();
        }
    }

    Process {
        id: branchesProc
        property string collectedOut: ""
        property bool _exited: false
        property bool _outDone: false
        property int _exitCode: 0
        running: false
        function _tryFinish() {
            if (root._destroyed || !_exited || !_outDone) return;
            var exitCode = _exitCode;
            var out = collectedOut;
            collectedOut = "";
            root._assign("loadingBranches", false);
            if (exitCode === 0) {
                root._applyBranchesPayload(out);
            }
        }
        onStarted: {
            collectedOut = "";
            _exited = false;
            _outDone = false;
            _exitCode = 0;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                branchesProc.collectedOut = text || "";
                branchesProc._outDone = true;
                branchesProc._tryFinish();
            }
        }
        onExited: (exitCode, exitStatus) => {
            branchesProc._exitCode = exitCode;
            branchesProc._exited = true;
            branchesProc._tryFinish();
        }
    }

    Process {
        id: notifyProc
        property string selectedAction: ""
        running: false
        stdout: SplitParser {
            onRead: line => {
                if (line && line.trim() === "open") {
                    notifyProc.selectedAction = "open";
                }
            }
        }
        onExited: (code, status) => {
            var act = notifyProc.selectedAction;
            notifyProc.selectedAction = "";
            if (act === "open") {
                ConfigAppState.select("updates");
            }
        }
    }

    Component.onDestruction: {
        _destroyed = true;
        startupDelayTimer.stop();
        if (checkProc.running) checkProc.running = false;
        if (branchesProc.running) branchesProc.running = false;
        if (notifyProc.running) notifyProc.running = false;
    }
}
