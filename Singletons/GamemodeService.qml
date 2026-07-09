pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp"
    readonly property string manualPath: runtimeDir + "/hyprland-gamemode-manual"
    readonly property string activePath: runtimeDir + "/hyprland-gamemode"

    property bool gamemodeManual: false
    readonly property bool gamemodeActive: gamemodeManual || (CpuPowerService.currentGovernor === "powersave")
    readonly property bool isLocked: CpuPowerService.currentGovernor === "powersave"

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
        // No disparamos hyprctl reload: los bindings `enabled: !gamemodeActive`
        // en Behaviors/animaciones se actualizan reactivamente al cambiar esta
        // propiedad, y recargar todo el shell es caro (reinstancia todo).
    }
}
