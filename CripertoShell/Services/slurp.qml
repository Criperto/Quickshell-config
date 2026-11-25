import QtQuick
import Quickshell
import Quickshell.Io

// Fallback standalone sin `import CripertoShell 1.0` para arranque rápido (~100ms)
// cuando el daemon CripertoShell no está en ejecución.
ShellRoot {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ("/run/user/" + (Quickshell.env("UID") || "1000"))

    FileView {
        id: walFile
        path: root.homeDir + "/.cache/wal/colors.json"
        preload: true
        watchChanges: false
        printErrors: false
    }

    FileView {
        id: gamemodeFile
        path: root.runtimeDir + "/hyprland-gamemode"
        preload: true
        watchChanges: false
        printErrors: false
    }

    readonly property var _wal: {
        try {
            var raw = walFile.text();
            return (raw && raw.trim() !== "") ? JSON.parse(raw) : null;
        } catch (e) {
            return null;
        }
    }

    readonly property color _walSurface: (_wal && _wal.colors && _wal.colors.color0) ? Qt.color(_wal.colors.color0) : "#000000"
    readonly property color _walAccent: (_wal && _wal.colors && _wal.colors.color1) ? Qt.color(_wal.colors.color1) : "#ffffff"
    readonly property color _walText: (_wal && _wal.colors && _wal.colors.color15) ? Qt.color(_wal.colors.color15) : "#ffffff"
    readonly property bool _gamemodeActive: (gamemodeFile.text() || "").trim() === "true"

    function _envColor(name, fallback) {
        var raw = Quickshell.env(name);
        return (raw && raw.trim() !== "") ? Qt.color(raw.trim()) : fallback;
    }

    function _envOpacity(name, fallback) {
        var raw = Quickshell.env(name);
        if (!raw || raw.trim() === "") return fallback;
        var v = Number(raw);
        return (!isNaN(v) && v >= 0 && v <= 1) ? v : fallback;
    }

    SlurpOverlay {
        runtimeDir: root.runtimeDir
        bgColor: root._envColor("SLURP_BG_COLOR", root._walSurface)
        bgOpacity: root._envOpacity("SLURP_BG_OPACITY", 0.6)
        borderColor: root._envColor("SLURP_BORDER_COLOR", root._walAccent)
        bubbleColor: root._walSurface
        textColor: root._walText
        fontFamily: "Google Sans"
        showMagnifier: Quickshell.env("SLURP_SHOW_MAGNIFIER") !== "false"
        animationsEnabled: !root._gamemodeActive

        onSelectionFinished: res => {
            console.log("SELECTION:" + res);
            Qt.callLater(Qt.quit);
        }
        onCancelled: {
            console.log("CANCEL");
            Qt.callLater(Qt.quit);
        }
    }
}
