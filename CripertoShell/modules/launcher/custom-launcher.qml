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
            "CUSTOM_HIGH_CONTRAST_HIGHLIGHT"
        ];
        for (var i = 1; i <= 9; i++) {
            keys.push("CUSTOM_KEY_CUSTOM_" + i);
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
                    if (!isNaN(n)) root._bgOpacity = n;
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

        onClosedDone: {
            lockWatcher.running = false;
            lockRemove.running = true;
        }
    }

    Process {
        id: ipcForwarder
        command: ["/bin/sh", "-c",
            "JSON_DATA=$(jq -nc 'env | with_entries(select(.key | startswith(\"CUSTOM_\")))'); " +
            "qs ipc -p \"" + root._launcherPath + "\" call custom-launcher refresh \"$JSON_DATA\""]
        running: false
        onExited: (code, status) => Qt.quit()
    }

    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f " + root.lockFile]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    Process {
        id: lockCheck
        command: ["/bin/sh", "-c",
            "L='" + root.lockFile + "'; " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
            "&& kill -0 \"$PID\" 2>/dev/null && grep -q 'custom-launcher.qml' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
            "  echo exists; " +
            "else " +
            "  echo \"$PPID\" > \"$L\"; rm -f " + root.otherLockFile + "; echo new; " +
            "fi"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim();
                if (t === "exists") {
                    ipcForwarder.running = true;
                } else if (t === "new") {
                    launcher.openFromData(root._collectEnvData());
                    lockWatcher.running = true;
                }
            }
        }
    }

    Process {
        id: lockWatcher
        command: ["/bin/sh", "-c", "exec inotifywait -e delete_self " + root.lockFile + " 2>/dev/null"]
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
    }

    Component.onDestruction: {
        if (ipcForwarder.running) ipcForwarder.running = false;
        if (lockRemove.running) lockRemove.running = false;
        if (lockCheck.running) lockCheck.running = false;
        if (lockWatcher.running) lockWatcher.running = false;
    }
}
