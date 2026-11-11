pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp"
    readonly property string manualPath: runtimeDir + "/hyprland-gamemode-manual"
    readonly property string activePath: runtimeDir + "/hyprland-gamemode"

    property bool gamemodeManual: false
    readonly property bool isPowerSaveActive: CpuPowerService.currentGovernor === "powersave"
                                           || CpuPowerService.currentGovernor === "power-saver"
    readonly property bool gamemodeActive: gamemodeManual || isPowerSaveActive
    readonly property bool isLocked: isPowerSaveActive

    FileView {
        id: manualFile
        path: root.manualPath
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: {
            var t = text() ? text().trim() : "false"
            root.gamemodeManual = (t === "true")
        }
        onFileChanged: reload()
    }

    FileView {
        id: activeFile
        path: root.activePath
        printErrors: false
    }

    function setGamemodeManual(enabled) {
        if (root.gamemodeManual !== enabled) {
            manualFile.setText(enabled ? "true" : "false")
            root.gamemodeManual = enabled
        }
    }

    onGamemodeActiveChanged: {
        activeFile.setText(gamemodeActive ? "true" : "false")
        Quickshell.execDetached(["hyprctl", "reload"])
    }
}
