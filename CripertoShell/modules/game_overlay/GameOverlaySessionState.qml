import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0

Scope {
    id: root

    readonly property string sideFilePath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/game_overlay.conf"
    readonly property string lastMenuCachePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/qs-gameoverlay-lastmenu.txt"

    property string side: "left"
    property var savedOrder: []
    property string lastMenuName: ""

    function resolveTargetScreenName(): string {
        var scrs = Quickshell.screens
        if (!scrs || scrs.length === 0) return ""

        // 1. Pantalla con ventana Fullscreen (juego activo)
        if (typeof Hyprland !== "undefined") {
            var focusedName = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
                ? Hyprland.focusedMonitor.name : ""

            if (focusedName) {
                var focusedMon = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(focusedName) : null
                if (focusedMon && focusedMon.activeWorkspace && focusedMon.activeWorkspace.hasFullscreen) {
                    return focusedName
                }
                if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) {
                    return focusedName
                }
            }

            var hyprMons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
            for (var i = 0; i < hyprMons.length; i++) {
                var hm = hyprMons[i]
                if (hm && hm.activeWorkspace && hm.activeWorkspace.hasFullscreen && hm.name) {
                    for (var j = 0; j < scrs.length; j++) {
                        if (scrs[j] && scrs[j].name === hm.name) {
                            return hm.name
                        }
                    }
                }
            }

            // 2. Pantalla enfocada (cursor / foco actual de Hyprland)
            if (focusedName) {
                for (var k = 0; k < scrs.length; k++) {
                    if (scrs[k] && scrs[k].name === focusedName) {
                        return focusedName
                    }
                }
            }
        }

        // 3. Fallback a la primera pantalla disponible
        return (scrs && scrs.length > 0 && scrs[0] && scrs[0].name) ? scrs[0].name : ""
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
        var cached = ""
        try {
            cached = (lastMenuReader.text() || "").trim()
        } catch (e) {}
        if (cached) root.lastMenuName = cached
    }

    function setLastMenu(name) {
        var clean = (name || "").trim()
        if (!clean || root.lastMenuName === clean) return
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
        watchChanges: true
        printErrors: false
        onLoaded: {
            try {
                var txt = (text() || "").trim()
                if (txt) root.lastMenuName = txt
            } catch (e) {}
        }
        onLoadFailed: function(error) {
            root.lastMenuName = ""
        }
        onFileChanged: reload()
    }

    FileView {
        id: lastMenuWriter
        path: root.lastMenuCachePath
        preload: false
        watchChanges: false
        printErrors: false
    }
}
