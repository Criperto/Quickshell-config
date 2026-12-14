// custom-launcher.qml ─── Fallback standalone (ShellRoot) para CustomLauncher
// Uso principal (residente e instantáneo): qs-helper custom-launcher
// Fallback directo cuando CripertoShell no está en ejecución:
//   env -u QS_CONFIG_NAME QML_IMPORT_PATH="$HOME/.config/quickshell:$HOME/.config" qs -p ~/.config/quickshell/CripertoShell/modules/launcher/custom-launcher.qml

import CripertoShell 1.0
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
    readonly property string lockFile: _xdgDir + "/qs-custom-launcher.lock"
    readonly property string otherLockFile: _xdgDir + "/qs-app-launcher.lock"
    readonly property string _launcherPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell/modules/launcher/custom-launcher.qml"

    property real _bgOpacity: 0.75
    property int  _compactRadius: -1
    property int  _expandedRadius: -1
    property int  _highlightRadius: 10
    property bool _showSeparator: true
    property bool _showHighlightIndicator: true
    property bool _adaptiveHighlightContrast: true
    property bool _highContrastHighlight: false
    property bool _enableAltShortcuts: true
    property bool _showAltBadges: true
    property var  _pendingEnvData: null
    property string _capturedStdinFile: ""

    function _collectEnvData() {
        var keys = [
            "CUSTOM_CWD", "CUSTOM_PLACEHOLDER", "CUSTOM_ICON", "CUSTOM_LIST_CMD",
            "CUSTOM_EXEC_CMD", "CUSTOM_EXEC_SEARCH_CMD", "CUSTOM_INITIAL_QUERY",
            "CUSTOM_MESG", "CUSTOM_DISPLAY_SEP", "CUSTOM_OUTPUT_SEP", "CUSTOM_FORMAT",
            "CUSTOM_PASSWORD", "CUSTOM_NO_MATCH_EXEC", "CUSTOM_AUTO_SELECT",
            "CUSTOM_TOKENIZE", "CUSTOM_MULTI_SELECT", "CUSTOM_ICONS_IN_ROWS",
            "CUSTOM_IMAGES_IN_ROWS", "CUSTOM_ICONS_COLORIZE", "CUSTOM_MARKUP",
            "CUSTOM_IGNORE_ACCENTS", "CUSTOM_CLOSE_ON_EXEC", "CUSTOM_LINES",
            "CUSTOM_SEP", "CUSTOM_DEBOUNCE_MS", "CUSTOM_MATCH", "CUSTOM_WIDTH",
            "CUSTOM_ANCHOR", "CUSTOM_MARGIN_TOP", "CUSTOM_MARGIN_BOTTOM",
            "CUSTOM_BG_OPACITY", "CUSTOM_COMPACT_RADIUS", "CUSTOM_EXPANDED_RADIUS",
            "CUSTOM_HIGHLIGHT_RADIUS", "CUSTOM_SHOW_SEPARATOR",
            "CUSTOM_SHOW_HIGHLIGHT_INDICATOR", "CUSTOM_ADAPTIVE_HIGHLIGHT_CONTRAST",
            "CUSTOM_HIGH_CONTRAST_HIGHLIGHT",
            "CUSTOM_PRINT", "CUSTOM_PREVIEW_CMD", "CUSTOM_PREVIEW_POS",
            "CUSTOM_PREVIEW_WIDTH", "CUSTOM_PREVIEW_HEIGHT",
            "CUSTOM_PREVIEW_DEBOUNCE_MS", "CUSTOM_PREVIEW_MODE",
            "CUSTOM_LAYOUT", "CUSTOM_COLUMNS", "CUSTOM_CELL_HEIGHT",
            "CUSTOM_JSON_ROWS", "CUSTOM_ROFI_SCRIPT",
            "CUSTOM_BACK_CMD", "CUSTOM_BACK_ON_EMPTY_BACKSPACE",
            "CUSTOM_REFRESH_ON_KEY", "CUSTOM_POLL_MS",
            "CUSTOM_VALIDATE_CMD", "CUSTOM_HISTORY_FILE",
            "CUSTOM_STDIN_FILE"
        ];
        for (var i = 1; i <= 9; i++) {
            keys.push("CUSTOM_KEY_CUSTOM_" + i);
            keys.push("CUSTOM_KEY_CUSTOM_" + i + "_REFRESH");
        }
        var data = {};
        for (var k = 0; k < keys.length; k++) {
            var name = keys[k];
            var val = Quickshell.env(name);
            if (val !== null && val !== undefined) {
                data[name] = val;
            }
        }
        return data;
    }

    FileView {
        id: _appConf
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/applauncher.conf"
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            var lines = (text() || "").split("\n");
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim();
                if (line === "" || line.charAt(0) === "#") continue;
                var eq = line.indexOf("=");
                if (eq < 0) continue;
                var k = line.substring(0, eq).trim();
                var v = line.substring(eq + 1).trim();
                if (k === "bgOpacity") {
                    var n = parseFloat(v);
                    if (!isNaN(n)) root._bgOpacity = Math.max(0.1, Math.min(1.0, n));
                } else if (k === "compactRadius") {
                    var cr = parseInt(v, 10);
                    if (!isNaN(cr)) root._compactRadius = cr;
                } else if (k === "expandedRadius") {
                    var er = parseInt(v, 10);
                    if (!isNaN(er)) root._expandedRadius = er;
                } else if (k === "highlightRadius") {
                    var hr = parseInt(v, 10);
                    if (!isNaN(hr)) root._highlightRadius = hr;
                } else if (k === "show_separator") {
                    root._showSeparator = v === "true";
                } else if (k === "show_highlight_indicator") {
                    root._showHighlightIndicator = v === "true";
                } else if (k === "adaptive_highlight_contrast") {
                    root._adaptiveHighlightContrast = v === "true";
                } else if (k === "high_contrast_highlight") {
                    root._highContrastHighlight = v === "true";
                } else if (k === "enable_alt_number_shortcuts") {
                    root._enableAltShortcuts = v === "true";
                } else if (k === "show_alt_number_badges") {
                    root._showAltBadges = v === "true";
                }
            }
        }
        onFileChanged: reload()
    }

    CustomLauncher {
        id: launcher
        standaloneMode: true
        confBgOpacity: GamemodeService.gamemodeActive ? 1.0 : root._bgOpacity
        confCompactRadius: root._compactRadius
        confExpandedRadius: root._expandedRadius
        confHighlightRadius: root._highlightRadius
        confShowSeparator: root._showSeparator
        confShowHighlightIndicator: root._showHighlightIndicator
        confAdaptiveHighlightContrast: root._adaptiveHighlightContrast
        confHighContrastHighlight: root._highContrastHighlight
        confEnableAltShortcuts: root._enableAltShortcuts
        confShowAltBadges: root._showAltBadges

        onClosedDone: {
            lockWatcher.running = false;
            if (launcher.printSelection && (launcher._exitCode === 0 || launcher._exitCode >= 10)) {
                printProc.command = ["/bin/sh", "-c", "printf '%s\\n' \"$0\" > \"/proc/$PPID/fd/1\"", launcher.lastOutput];
                printProc.running = true;
            } else {
                lockRemove.running = true;
            }
        }
    }

    Process {
        id: printProc
        running: false
        onExited: (code, status) => lockRemove.running = true
    }

    Process {
        id: stdinToTempProc
        command: ["/bin/sh", "-c",
            "if [ -p \"/proc/$PPID/fd/0\" ] || [ -f \"/proc/$PPID/fd/0\" ]; then " +
            "_f=$(mktemp \"$0/qs-stdin-XXXXXX\") && cat \"/proc/$PPID/fd/0\" > \"$_f\" 2>/dev/null && printf '%s\\n' \"$_f\"; " +
            "fi",
            root._xdgDir]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var s = line.trim();
                if (s !== "") root._capturedStdinFile = s;
            }
        }
        onExited: (code, status) => {
            var d = root._pendingEnvData || root._collectEnvData();
            root._pendingEnvData = null;
            if (root._capturedStdinFile !== "") {
                d._stdinFile = root._capturedStdinFile;
                root._capturedStdinFile = "";
            }
            launcher.openFromData(d);
            lockWatcher.running = true;
        }
    }

    function _forwardIpc() {
        var data = root._collectEnvData();
        delete data.CUSTOM_STDIN_FILE;
        delete data.CUSTOM_PRINT;
        ipcForwarder.exec(["qs", "ipc", "-p", root._launcherPath, "call", "custom-launcher", "refresh", JSON.stringify(data)]);
    }

    Process {
        id: ipcForwarder
        running: false
        onExited: (code, status) => Qt.quit()
    }

    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f -- \"$0\"", root.lockFile]
        running: false
        onRunningChanged: {
            if (!running) {
                Qt.exit(launcher._exitCode);
            }
        }
    }

    Process {
        id: lockCheck
        command: ["/bin/sh", "-c",
            "L=\"$0\"; O=\"$1\"; " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
            "&& kill -0 \"$PID\" 2>/dev/null && grep -q 'custom-launcher.qml' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
            "  echo exists; " +
            "else " +
            "  printf '%s\\n' \"$PPID\" > \"$L\"; rm -f -- \"$O\"; echo new; " +
            "fi",
            root.lockFile, root.otherLockFile]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim();
                if (t === "exists") {
                    root._forwardIpc();
                } else if (t === "new") {
                    var envData = root._collectEnvData();
                    var isFreeFormat = envData.CUSTOM_FORMAT !== undefined && String(envData.CUSTOM_FORMAT).trim().charAt(0) === "f";
                    if (!envData.CUSTOM_LIST_CMD && !envData.CUSTOM_EXEC_SEARCH_CMD && !envData.CUSTOM_STDIN_FILE && !isFreeFormat) {
                        root._pendingEnvData = envData;
                        root._capturedStdinFile = "";
                        stdinToTempProc.running = true;
                    } else {
                        launcher.openFromData(envData);
                        lockWatcher.running = true;
                    }
                }
            }
        }
    }

    Process {
        id: lockWatcher
        command: ["/bin/sh", "-c", "exec inotifywait -e delete_self -- \"$0\" 2>/dev/null", root.lockFile]
        running: false
        onExited: (code, status) => {
            if (code === 0) {
                Qt.quit()
            } else if (code === 127 || code === 126) {
                console.warn("[custom-launcher] inotifywait no encontrado (code=" + code + "), manteniendo launcher abierto")
            }
        }
    }

    IpcHandler {
        target: "custom-launcher"
        function refresh(jsonData: string) {
            var data = {};
            if (jsonData && jsonData.trim() !== "") {
                try {
                    data = JSON.parse(jsonData);
                } catch (e) {}
            }
            launcher.openFromData(data);
        }

        function reloadList() {
            launcher.reloadList(true);
        }

        function close() {
            launcher.closeLauncher();
        }
    }

    Component.onDestruction: {
        if (ipcForwarder.running) ipcForwarder.running = false;
        if (lockRemove.running) lockRemove.running = false;
        if (lockCheck.running) lockCheck.running = false;
        if (lockWatcher.running) lockWatcher.running = false;
        if (stdinToTempProc.running) stdinToTempProc.running = false;
        if (printProc.running) printProc.running = false;
    }
}
