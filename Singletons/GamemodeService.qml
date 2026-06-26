pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""
    readonly property string manualPath: homeDir + "/.cache/hyprland-gamemode-manual"
    readonly property string activePath: homeDir + "/.cache/hyprland-gamemode"

    property bool gamemodeManual: false
    readonly property bool gamemodeActive: gamemodeManual || (CpuPowerService.currentGovernor === "powersave")
    readonly property bool isLocked: CpuPowerService.currentGovernor === "powersave"

    FileView {
        id: manualFile
        path: root.manualPath
        watchChanges: true
        preload: true
        onLoaded: {
            var t = text() ? text().trim() : "false"
            root.gamemodeManual = (t === "true")
        }
        onFileChanged: reload()
    }

    FileView {
        id: activeFile
        path: root.activePath
    }

    Process {
        id: reloadProc
        command: ["hyprctl", "reload"]
        running: false
    }

    function setGamemodeManual(enabled) {
        if (root.gamemodeManual !== enabled) {
            manualFile.setText(enabled ? "true" : "false")
            root.gamemodeManual = enabled
        }
    }

    onGamemodeActiveChanged: {
        activeFile.setText(gamemodeActive ? "true" : "false")
        reloadProc.running = true
    }
}
