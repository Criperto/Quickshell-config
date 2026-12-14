pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ("/tmp/qs-runtime-" + (Quickshell.env("USER") || "user"))
    readonly property string manualPath: runtimeDir + "/hyprland-gamemode-manual"
    readonly property string activePath: runtimeDir + "/hyprland-gamemode"

    property bool gamemodeManual: false
    property bool _bootHydrated: false
    readonly property bool isPowerSaveActive: CpuPowerService.currentGovernor === "powersave"
                                           || CpuPowerService.currentGovernor === "power-saver"
    readonly property bool gamemodeActive: gamemodeManual || isPowerSaveActive
    readonly property bool isLocked: isPowerSaveActive

    FileView {
        id: manualFile
        path: root.manualPath
        watchChanges: true
        preload: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            var t = text() ? text().trim() : "false"
            if (root.gamemodeManual !== (t === "true")) {
                root.gamemodeManual = (t === "true")
            }
            root._bootHydrated = true
        }
        onLoadFailed: {
            root._bootHydrated = true
        }
        onFileChanged: reload()
    }

    Timer {
        id: bootHydrateTimer
        interval: 250
        repeat: false
        running: true
        onTriggered: root._bootHydrated = true
    }

    Process {
        id: syncActiveProc
        running: false
    }

    function _syncActiveFile(active, doReload) {
        var val = active ? "true" : "false"
        var cmd = "mkdir -p \"$1\" && tmp=\"${2}.tmp.$$\" && printf '%s' \"$3\" > \"$tmp\" && mv -f \"$tmp\" \"$2\""
        if (doReload) {
            cmd += " && hyprctl reload config-only >/dev/null 2>&1 || true"
        }
        syncActiveProc.exec(["/bin/sh", "-c", cmd, "sh", root.runtimeDir, root.activePath, val])
    }

    function setGamemodeManual(enabled) {
        if (root.gamemodeManual !== enabled) {
            manualFile.setText(enabled ? "true" : "false")
            root.gamemodeManual = enabled
        }
    }

    onGamemodeActiveChanged: {
        _syncActiveFile(gamemodeActive, root._bootHydrated)
    }
}
