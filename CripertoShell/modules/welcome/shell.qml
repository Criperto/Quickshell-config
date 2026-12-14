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
    property bool _restored: false
    property bool _welcomeModeApplied: false
    property int _selfPid: 0
    readonly property bool testMode: Quickshell.env("QS_WELCOME_TEST") === "1" || Quickshell.env("QS_WELCOME_DRY_RUN") === "1"
    readonly property string targetScreenName: {
        var scr = HyprlandEvents.resolveFocusedScreen()
        return (scr && scr.name) ? scr.name : ""
    }

    function setWelcomeMode(active, pid) {
        Quickshell.execDetached([
            "qs", "-c", "CripertoShell", "ipc", "call", "shell", "setWelcomeMode",
            active ? "true" : "false", String(pid > 0 ? pid : 0)
        ])
    }

    function restoreDesktopState() {
        if (root._isDuplicateExit || root._restored || !root._welcomeModeApplied) return
        root._restored = true
        root.setWelcomeMode(false, root._selfPid)
    }

    function finishClose() {
        if (!root.testMode) {
            WelcomeConfig.markCompleted()
            Quickshell.execDetached([
                "qs", "-c", "CripertoShell", "ipc", "call", "shell", "markWelcomeDone"
            ])
        }
        root.restoreDesktopState()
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
            "  echo \"$PPID\" > \"$L\"; echo \"new $PPID\"; " +
            "fi"
        ]
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim()
                if (t === "exists") {
                    root._isDuplicateExit = true
                    Qt.quit()
                } else if (t.indexOf("new ") === 0) {
                    var parsedPid = parseInt(t.substring(4), 10)
                    root._selfPid = isNaN(parsedPid) ? 0 : parsedPid
                    root._welcomeModeApplied = true
                    root.setWelcomeMode(true, root._selfPid)
                    root.showWindow = true
                }
            }
        }
    }

    Component.onDestruction: {
        closeAnimTimer.stop()
        if (lockCheck.running) lockCheck.running = false
        if (!root._isDuplicateExit) {
            root.restoreDesktopState()
            Quickshell.execDetached(["rm", "-f", root.lockFile])
        }
    }

    WelcomeOverlay {
        screen: HyprlandEvents.resolveFocusedScreen()
        targetScreenName: root.targetScreenName
        showWindow: root.showWindow
        closing: root.closing
        testMode: root.testMode
        onCloseRequested: root.requestClose()
    }
}
