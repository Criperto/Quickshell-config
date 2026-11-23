import "."
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

// shell.qml — Entrypoint standalone para la pantalla de bienvenida (`qs -p CripertoShell/modules/welcome/shell.qml`).
ShellRoot {
    id: root
    settings.watchFiles: false

    readonly property string lockFile: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR")
        if (runtimeDir) return runtimeDir + "/qs-welcome.lock"
        var user = Quickshell.env("USER") || "user"
        return "/dev/shm/qs-welcome-" + user + ".lock"
    }

    property bool showWindow: false
    property bool closing: false
    property bool _isDuplicateExit: false
    property bool _barRestored: false
    property bool _barHiddenApplied: false
    readonly property string targetScreenName: {
        var scr = HyprlandEvents.resolveFocusedScreen()
        return (scr && scr.name) ? scr.name : ""
    }

    function setBarAndDockHidden(hidden) {
        Quickshell.execDetached([
            "qs", "-c", "CripertoShell", "ipc", "call", "shell", "setBarAndDockHidden", hidden ? "true" : "false"
        ])
    }

    function restoreBarAndDock() {
        if (root._isDuplicateExit || root._barRestored || !root._barHiddenApplied) return
        root._barRestored = true
        root.setBarAndDockHidden(false)
    }

    function finishClose() {
        root.restoreBarAndDock()
        if (!root._isDuplicateExit) {
            Quickshell.execDetached(["rm", "-f", root.lockFile])
        }
        Qt.quit()
    }

    function requestClose() {
        if (root.closing) return
        root.closing = true
        if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            closeAnimTimer.restart()
        } else {
            root.finishClose()
        }
    }

    Timer {
        id: closeAnimTimer
        interval: 210
        repeat: false
        onTriggered: root.finishClose()
    }

    Process {
        id: lockCheck
        running: true
        command: [
            "/bin/sh", "-c",
            "L='" + root.lockFile + "'; " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
            "&& kill -0 \"$PID\" 2>/dev/null && grep -q 'welcome' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
            "  echo exists; " +
            "else " +
            "  echo \"$PPID\" > \"$L\"; echo new; " +
            "fi"
        ]
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim()
                if (t === "exists") {
                    root._isDuplicateExit = true
                    Qt.quit()
                } else if (t === "new") {
                    root._barHiddenApplied = true
                    root.setBarAndDockHidden(true)
                    root.showWindow = true
                }
            }
        }
    }

    Component.onDestruction: {
        closeAnimTimer.stop()
        if (!root._isDuplicateExit) {
            root.restoreBarAndDock()
            Quickshell.execDetached(["rm", "-f", root.lockFile])
        }
    }

    Variants {
        model: Quickshell.screens
        WelcomeOverlay {
            property var modelData
            targetScreenName: root.targetScreenName
            showWindow: root.showWindow
            closing: root.closing
            onCloseRequested: root.requestClose()
        }
    }
}
