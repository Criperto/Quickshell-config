import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0

Scope {
    id: root

    property bool overlayVisible: false
    property bool isWarmingUp: false
    property string targetScreenName: ""

    // ── Resolución de pantalla prioritaria (Fullscreen > Focused > Screen0) ───
    function resolveTargetScreenName(): string {
        var scrs = Quickshell.screens;
        if (!scrs || scrs.length === 0) return "";

        // 1. Pantalla con ventana Fullscreen (juego activo)
        if (typeof Hyprland !== "undefined") {
            var focusedName = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
                ? Hyprland.focusedMonitor.name : "";

            if (focusedName) {
                var focusedMon = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(focusedName) : null;
                if (focusedMon && focusedMon.activeWorkspace && focusedMon.activeWorkspace.hasFullscreen) {
                    return focusedName;
                }
                if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) {
                    return focusedName;
                }
            }

            var hyprMons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : [];
            for (var i = 0; i < hyprMons.length; i++) {
                var hm = hyprMons[i];
                if (hm && hm.activeWorkspace && hm.activeWorkspace.hasFullscreen && hm.name) {
                    for (var j = 0; j < scrs.length; j++) {
                        if (scrs[j] && scrs[j].name === hm.name) {
                            return hm.name;
                        }
                    }
                }
            }

            // 2. Pantalla enfocada (cursor / foco actual de Hyprland)
            if (focusedName) {
                for (var k = 0; k < scrs.length; k++) {
                    if (scrs[k] && scrs[k].name === focusedName) {
                        return focusedName;
                    }
                }
            }
        }

        // 3. Fallback a la primera pantalla disponible
        return (scrs && scrs.length > 0 && scrs[0] && scrs[0].name) ? scrs[0].name : "";
    }

    // ── Persistencia reactiva del último submenú en RAM (tmpfs) ─────────────
    readonly property string lastMenuCachePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/qs-gameoverlay-lastmenu.txt"
    property string lastMenuName: ""

    FileView {
        id: lastMenuReader
        path: root.lastMenuCachePath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            try {
                var txt = (text() || "").trim();
                if (txt) root.lastMenuName = txt;
            } catch (e) {
                // Ignorar error si no se puede leer
            }
        }
        onLoadFailed: function(error) {
            // El archivo no existe si aún no se abrió el overlay en la sesión actual
            root.lastMenuName = "";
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

    function setLastMenu(name) {
        var clean = (name || "").trim();
        if (!clean) return;
        if (lastMenuName === clean) return;
        lastMenuName = clean;
        try {
            lastMenuWriter.setText(clean);
        } catch (e) {
            // Ignorar errores al persistir en cache volátil
        }
    }

    // ── Control de ciclo de vida, warmup y apertura ─────────────────────────
    property bool keepActive: false
    property bool preloadActive: false

    Timer {
        id: preloadTimer
        interval: 1500
        running: false
        repeat: false
        onTriggered: root.preloadActive = true
    }

    Timer {
        id: unloadTimer
        interval: 300000 // 5 minutos de inactividad para liberar memoria
        running: !root.overlayVisible && !root.isWarmingUp && root.preloadActive
        repeat: false
        onTriggered: root.preloadActive = false
    }

    Timer {
        id: lingerTimer
        interval: 320
        repeat: false
        onTriggered: root.keepActive = false
    }

    Timer {
        id: warmupTimer
        interval: 850 // Precarga de ~850ms para escaneo y montaje antes de mostrarse
        repeat: false
        onTriggered: {
            if (root.isWarmingUp) {
                root.isWarmingUp = false;
                root.overlayVisible = true;
            }
        }
    }

    function requestOpen() {
        lingerTimer.stop();
        targetScreenName = resolveTargetScreenName();

        var cached = "";
        try {
            cached = (lastMenuReader.text() || "").trim();
        } catch (e) {}
        if (cached) root.lastMenuName = cached;

        // Si ya está activo en memoria (< 5 min de inactividad): apertura instantánea
        if (loader.active && !isWarmingUp) {
            root.keepActive = true;
            root.preloadActive = true;
            root.overlayVisible = true;
            return;
        }

        // Si estaba descargado/destruido: calentamiento suave para renderizar con el menú abierto
        root.isWarmingUp = true;
        root.keepActive = true;
        root.preloadActive = true;
        warmupTimer.restart();
    }

    function requestClose() {
        if (isWarmingUp) {
            isWarmingUp = false;
            warmupTimer.stop();
        }
        overlayVisible = false;
    }

    function toggle() {
        if (overlayVisible || isWarmingUp) {
            requestClose();
        } else {
            requestOpen();
        }
    }

    onOverlayVisibleChanged: {
        if (overlayVisible) {
            lingerTimer.stop();
            root.keepActive = true;
            root.preloadActive = true;
        } else {
            lingerTimer.restart();
        }
    }

    IpcHandler {
        target: "gameOverlay"
        function toggle() { root.toggle(); }
        function show()   { root.requestOpen(); }
        function hide()   { root.requestClose(); }
    }

    // ── Lectura reactiva de side.conf ─────────────────────────────────────
    // watchChanges detecta escrituras del overlay vía inotify → side/savedOrder
    // se actualizan en vivo, reposicionando el panel sin reload.
    FileView {
        id: sideFile
        path: Qt.resolvedUrl("side.conf").toString().replace("file://", "")
        watchChanges: true
        preload: true
        onLoaded:      root._applyConf(text())
        onFileChanged: reload()
    }

    readonly property string sideFilePath: Qt.resolvedUrl("side.conf")
        .toString().replace("file://", "")

    // Propiedades intermedias reales (no computed desde text() — eso no es reactivo)
    property string side:      "left"
    property var    savedOrder: []

    function _applyConf(txt) {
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
                        .map(s => s.trim()).filter(s => s.length > 0)
                }
            }
        } catch(e) {}
        root.side       = result.side
        root.savedOrder = result.order
    }

    LazyLoader {
        id: loader
        active: root.preloadActive || root.keepActive

        Variants {
            model: Quickshell.screens
            GameOverlay {
                property var modelData
                screen:           modelData
                visible:          root.overlayVisible
                side:             root.side
                sideFilePath:     root.sideFilePath
                savedOrder:       root.savedOrder
                targetScreenName: root.targetScreenName
                initialMenuName:  root.lastMenuName
                onMenuSelected:   (menuFile) => root.setLastMenu(menuFile)
                onCloseRequested: root.requestClose()
            }
        }
    }
}
