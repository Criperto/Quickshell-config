import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0

Scope {
    id: root

    readonly property string sideFilePath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/game_overlay.conf"
    readonly property string lastMenuCachePath: Quickshell.env("XDG_RUNTIME_DIR")
        ? (Quickshell.env("XDG_RUNTIME_DIR") + "/qs-gameoverlay-lastmenu.txt")
        : ("/dev/shm/qs-gameoverlay-lastmenu-" + (Quickshell.env("USER") || "user") + ".txt")

    property string side: "left"
    property var savedOrder: []
    property string lastMenuName: ""

    function _findScreenByName(scrs, name): ShellScreen {
        if (!scrs || !name) return null
        for (var i = 0; i < scrs.length; i++) {
            if (scrs[i] && scrs[i].name === name) return scrs[i]
        }
        return null
    }

    function resolveTargetScreen(): ShellScreen {
        var scrs = Quickshell.screens
        if (!scrs || scrs.length === 0) return null

        // 1. Pantalla con ventana Fullscreen (prioridad: foco actual → cualquier monitor)
        if (typeof Hyprland !== "undefined") {
            var focusedName = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
                ? Hyprland.focusedMonitor.name : ""

            if (focusedName) {
                var focusedMon = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(focusedName) : null
                if ((focusedMon && focusedMon.activeWorkspace && focusedMon.activeWorkspace.hasFullscreen)
                    || (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen)) {
                    var fScr = _findScreenByName(scrs, focusedName)
                    if (fScr) return fScr
                }
            }

            var hyprMons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
            for (var i = 0; i < hyprMons.length; i++) {
                var hm = hyprMons[i]
                if (hm && hm.activeWorkspace && hm.activeWorkspace.hasFullscreen && hm.name) {
                    var fsScr = _findScreenByName(scrs, hm.name)
                    if (fsScr) return fsScr
                }
            }

            // 2. Pantalla enfocada (cursor / foco actual de Hyprland)
            var curScr = _findScreenByName(scrs, focusedName)
            if (curScr) return curScr
        }

        // 3. Fallback a la primera pantalla disponible
        return scrs[0] || null
    }

    function resolveTargetScreenName(): string {
        var scr = resolveTargetScreen()
        return (scr && scr.name) ? scr.name : ""
    }

    function hasFullscreenOnScreen(screenName): bool {
        if (!screenName || typeof Hyprland === "undefined") return false
        var mon = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(screenName) : null
        if (mon && mon.activeWorkspace && mon.activeWorkspace.hasFullscreen) return true
        var hyprMons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
        for (var i = 0; i < hyprMons.length; i++) {
            var hm = hyprMons[i]
            if (hm && hm.name === screenName && hm.activeWorkspace && hm.activeWorkspace.hasFullscreen) {
                return true
            }
        }
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === screenName
            && Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) {
            return true
        }
        return false
    }

    function applyConf(txt) {
        var result = { side: "left", order: [] }
        try {
            var lines = (txt || "").split("\n")
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].replace(/#.*$/, "").trim()
                if (!line) continue
                var eq = line.indexOf("=")
                if (eq < 0) continue
                var key = line.substring(0, eq).trim()
                var val = line.substring(eq + 1).trim()
                if (key === "side") {
                    result.side = val === "right" ? "right" : "left"
                } else if (key === "order" && val) {
                    result.order = val.split(",")
                        .map(function(s) { return s.trim() })
                        .filter(function(s) { return s.length > 0 })
                }
            }
        } catch (e) {}
        root.side = result.side
        root.savedOrder = result.order
    }

    function refreshLastMenu() {
        if (root.lastMenuName !== "") return
        var cached = ""
        try {
            cached = (lastMenuReader.text() || "").trim()
        } catch (e) {}
        if (cached) root.lastMenuName = cached
    }

    function setLastMenu(name) {
        var clean = (name || "").trim()
        if (!clean) return
        if (root.lastMenuName !== clean)
            root.lastMenuName = clean
        try {
            lastMenuWriter.setText(clean)
        } catch (e) {}
    }

    FileView {
        id: sideFile
        path: root.sideFilePath
        watchChanges: true
        preload: true
        onLoaded: root.applyConf(text())
        onFileChanged: reload()
    }

    FileView {
        id: lastMenuReader
        path: root.lastMenuCachePath
        preload: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            try {
                var txt = (text() || "").trim()
                if (txt && root.lastMenuName === "")
                    root.lastMenuName = txt
            } catch (e) {}
        }
        onLoadFailed: function(error) {
            // Nunca borrar lastMenuName en RAM si ya fue seleccionado en esta sesión
        }
    }

    FileView {
        id: lastMenuWriter
        path: root.lastMenuCachePath
        preload: false
        watchChanges: false
        printErrors: false
    }
}
