// WallpaperConfig.qml — Configuración persistente del wallpaper y parallax.
// • enableParallax: activa/desactiva el efecto de desplazamiento
// • zoomPercent: multiplicador de zoom adicional sobre el ajuste mínimo
// • direction: eje del desplazamiento entre workspaces
// • autoVertical: detecta imagen vertical y usa el eje Y automáticamente
//   • reverseDirection: invierte el sentido del desplazamiento (WS 1↔N)
// • wallpaperDir: ruta por defecto del selector
// • sortOrder: criterio de orden del listado
// • recents: últimos N wallpapers aplicados (migrado de sort-pref.txt)
// Patrón idéntico a DockConfig.qml: schema declarativo + .conf + FileView.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0
Singleton {
    id: root

    readonly property var schema: [{
        "header": I18n.t("config.wallpaper.header_parallax")
    }, {
        "key": "enableParallax",
        "type": "bool",
        "default": true,
        "label": I18n.t("config.wallpaper.enable_parallax"),
        "comment": I18n.t("config.wallpaper.enable_parallax_comment")
    }, {
        "key": "zoomPercent",
        "type": "int",
        "min": 100,
        "max": 200,
        "default": 110,
        "label": I18n.t("config.wallpaper.zoom_percent"),
        "comment": I18n.t("config.wallpaper.zoom_percent_comment")
    }, {
        "key": "direction",
        "type": "enum",
        "values": ["horizontal", "vertical"],
        "default": "horizontal",
        "labels": [I18n.t("config.wallpaper.direction_horizontal"), I18n.t("config.wallpaper.direction_vertical")],
        "label": I18n.t("config.wallpaper.direction"),
        "comment": I18n.t("config.wallpaper.direction_comment"),
        "disabledWhen": {
            "key": "enableParallax",
            "equals": false
        }
    }, {
        "key": "autoVertical",
        "type": "bool",
        "default": true,
        "label": I18n.t("config.wallpaper.auto_vertical"),
        "comment": I18n.t("config.wallpaper.auto_vertical_comment"),
        "disabledWhen": {
            "key": "enableParallax",
            "equals": false
        }
    }, {
        "key": "reverseDirection",
        "type": "bool",
        "default": false,
        "label": I18n.t("config.wallpaper.reverse_direction"),
        "comment": I18n.t("config.wallpaper.reverse_direction_comment"),
        "disabledWhen": {
            "key": "enableParallax",
            "equals": false
        }
    }, {
        "header": I18n.t("config.wallpaper.header_folder")
    }, {
        "key": "wallpaperDir",
        "type": "directory",
        "multiple": true,
        "default": "$XDG_PICTURES_DIR/Wallpapers:/usr/share/wallpapers",
        "label": I18n.t("config.wallpaper.wallpaper_dir"),
        "comment": I18n.t("config.wallpaper.wallpaper_dir_comment")
    }, {
        "key": "sortOrder",
        "type": "enum",
        "values": ["name_asc", "name_desc", "date_asc", "date_desc", "random"],
        "default": "date_desc",
        "labels": [I18n.t("wallpaper.sort.name_asc"), I18n.t("wallpaper.sort.name_desc"), I18n.t("wallpaper.sort.date_asc"), I18n.t("wallpaper.sort.date_desc"), I18n.t("wallpaper.sort.random")],
        "label": I18n.t("config.wallpaper.sort_order"),
        "comment": I18n.t("config.wallpaper.sort_order_comment")
    }, {
        "header": I18n.t("config.wallpaper.header_transition", "Efecto de transición")
    }, {
        "key": "transitionType",
        "type": "enum",
        "values": ["simple", "fade", "slide_left", "slide_right", "slide_up", "slide_down", "wipe_left", "wipe_right", "wipe_up", "wipe_down", "grow", "shrink", "grow_rect", "shrink_rect"],
        "default": "fade",
        "labels": [
            I18n.t("config.wallpaper.transition_simple"),
            I18n.t("config.wallpaper.transition_fade"),
            I18n.t("config.wallpaper.transition_slide_left"),
            I18n.t("config.wallpaper.transition_slide_right"),
            I18n.t("config.wallpaper.transition_slide_up"),
            I18n.t("config.wallpaper.transition_slide_down"),
            I18n.t("config.wallpaper.transition_wipe_left"),
            I18n.t("config.wallpaper.transition_wipe_right"),
            I18n.t("config.wallpaper.transition_wipe_up"),
            I18n.t("config.wallpaper.transition_wipe_down"),
            I18n.t("config.wallpaper.transition_grow"),
            I18n.t("config.wallpaper.transition_shrink"),
            I18n.t("config.wallpaper.transition_grow_rect"),
            I18n.t("config.wallpaper.transition_shrink_rect")
        ],
        "label": I18n.t("config.wallpaper.transition_type"),
        "comment": I18n.t("config.wallpaper.transition_type_comment")
    }, {
        "key": "transitionDuration",
        "type": "int",
        "min": 0,
        "max": 5000,
        "default": 250,
        "label": I18n.t("config.wallpaper.transition_duration"),
        "comment": I18n.t("config.wallpaper.transition_duration_comment")
    }, {
        "key": "transitionFps",
        "type": "int",
        "min": 0,
        "max": 240,
        "default": 0,
        "label": I18n.t("config.wallpaper.transition_fps"),
        "comment": I18n.t("config.wallpaper.transition_fps_comment")
    }, {
        "header": I18n.t("config.wallpaper.header_video", "Videos en vivo")
    }, {
        "key": "videoEnabled",
        "type": "bool",
        "default": true,
        "label": I18n.t("config.wallpaper.video_enabled", "Reproducir fondos de video"),
        "comment": I18n.t("config.wallpaper.video_enabled_comment", "Si está desactivado, los videos se muestran usando su frame de portada estático.")
    }, {
        "key": "videoPlaybackRate",
        "type": "real",
        "min": 0.25,
        "max": 2.0,
        "default": 1.0,
        "label": I18n.t("config.wallpaper.video_playback_rate", "Velocidad de reproducción"),
        "comment": I18n.t("config.wallpaper.video_playback_rate_comment", "Multiplicador de velocidad para los fondos de video (0.25× a 2.0×)."),
        "disabledWhen": {
            "key": "videoEnabled",
            "equals": false
        }
    }, {
        "key": "videoPauseOnFullscreen",
        "type": "bool",
        "default": true,
        "label": I18n.t("config.wallpaper.video_pause_fullscreen", "Pausar en pantalla completa"),
        "comment": I18n.t("config.wallpaper.video_pause_fullscreen_comment", "Pausa la decodificación mientras haya juegos o videos en pantalla completa."),
        "disabledWhen": {
            "key": "videoEnabled",
            "equals": false
        }
    }, {
        "key": "videoFullscreenScope",
        "type": "enum",
        "values": ["monitor", "any"],
        "default": "monitor",
        "labels": [I18n.t("config.wallpaper.video_fs_scope_monitor", "Solo esa pantalla"), I18n.t("config.wallpaper.video_fs_scope_any", "Todas las pantallas")],
        "label": I18n.t("config.wallpaper.video_fs_scope", "Alcance de pausa fullscreen"),
        "comment": I18n.t("config.wallpaper.video_fs_scope_comment", "Pausa únicamente el monitor con pantalla completa o todos a la vez."),
        "disabledWhen": {
            "key": "videoPauseOnFullscreen",
            "equals": false
        }
    }, {
        "key": "videoPauseOnBattery",
        "type": "bool",
        "default": true,
        "label": I18n.t("config.wallpaper.video_pause_battery", "Pausar con batería"),
        "comment": I18n.t("config.wallpaper.video_pause_battery_comment", "Pausa automáticamente los videos cuando la laptop está descargando."),
        "disabledWhen": {
            "key": "videoEnabled",
            "equals": false
        }
    }, {
        "key": "videoUnloadWhenPaused",
        "type": "bool",
        "default": false,
        "label": I18n.t("config.wallpaper.video_unload_paused", "Liberar VRAM al pausar"),
        "comment": I18n.t("config.wallpaper.video_unload_paused_comment", "Tras 2 s pausado descarga el decodificador y muestra la portada para liberar memoria de GPU."),
        "disabledWhen": {
            "key": "videoEnabled",
            "equals": false
        }
    }, {
        "key": "videoPosterPercent",
        "type": "int",
        "min": 0,
        "max": 90,
        "default": 15,
        "label": I18n.t("config.wallpaper.video_poster_percent", "Frame de portada y Matugen"),
        "comment": I18n.t("config.wallpaper.video_poster_percent_comment", "Porcentaje de duración usado para extraer la portada, miniaturas, blur y colores del tema.")
    }, {
        "key": "videoOptimizeMode",
        "type": "enum",
        "values": ["off", "auto_hw"],
        "default": "off",
        "labels": [I18n.t("config.wallpaper.video_opt_off", "Desactivado"), I18n.t("config.wallpaper.video_opt_auto_hw", "Compatible HW (H.264)")],
        "label": I18n.t("config.wallpaper.video_optimize_mode", "Optimización automática"),
        "comment": I18n.t("config.wallpaper.video_optimize_mode_comment", "Transcodifica en caché videos incompatibles con VA-API (ej. VP9/AV1) o mayores al límite.")
    }, {
        "key": "videoMaxHeight",
        "type": "enum",
        "values": ["0", "720", "1080", "1440", "2160"],
        "default": "0",
        "labels": [I18n.t("config.wallpaper.video_native", "Nativo"), "720p", "1080p", "1440p", "2160p"],
        "label": I18n.t("config.wallpaper.video_max_height", "Resolución máxima (optimización)"),
        "comment": I18n.t("config.wallpaper.video_max_height_comment", "Limita la altura del video al optimizar en caché.")
    }, {
        "key": "videoMaxFps",
        "type": "enum",
        "values": ["0", "24", "30", "60"],
        "default": "0",
        "labels": [I18n.t("config.wallpaper.video_native", "Nativo"), "24 FPS", "30 FPS", "60 FPS"],
        "label": I18n.t("config.wallpaper.video_max_fps", "FPS máximos (optimización)"),
        "comment": I18n.t("config.wallpaper.video_max_fps_comment", "Limita los cuadros por segundo al optimizar en caché.")
    }, {
        "header": I18n.t("config.wallpaper.header_recents", "Recientes")
    }, {
        "key": "recents",
        "type": "list",
        "separator": "|",
        "default": [],
        "comment": I18n.t("config.wallpaper.recents_comment", "Últimos wallpapers aplicados (uso interno, no editar manualmente)"),
        "internal": true
    }]
    property bool enableParallax: true
    property int zoomPercent: 110
    property string direction: "horizontal"
    property bool autoVertical: true
    property bool reverseDirection: false
    property string wallpaperDir: "$XDG_PICTURES_DIR/Wallpapers:/usr/share/wallpapers"
    property string sortOrder: "date_desc"
    property string transitionType: "fade"
    property int transitionDuration: 250
    property int transitionFps: 0
    property bool videoEnabled: true
    property real videoPlaybackRate: 1.0
    property bool videoPauseOnFullscreen: true
    property string videoFullscreenScope: "monitor"
    property bool videoPauseOnBattery: true
    property bool videoUnloadWhenPaused: false
    property int videoPosterPercent: 15
    property string videoOptimizeMode: "off"
    property string videoMaxHeight: "0"
    property string videoMaxFps: "0"
    property var recents: []

    // Soporte de wallpapers de video (audio siempre muteado por diseño)
    readonly property var supportedVideoExtensions: ["mp4", "webm", "mkv", "mov", "m4v", "avi"]
    readonly property var supportedMediaExtensions: ["jpg", "jpeg", "png", "webp", "bmp", "gif", "mp4", "webm", "mkv", "mov", "m4v", "avi"]
    readonly property string _qsCacheRoot: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/qs-wallpaper"
    readonly property string videoPosterCacheDir: _qsCacheRoot + "/video_posters"
    readonly property string videoOptimizedMapDir: _qsCacheRoot + "/video_optimized_map"
    readonly property string _videoThumbScript: (Quickshell.shellDir ? Quickshell.shellDir.toString().replace(/^file:\/\//, "") : ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell")) + "/scripts/runtime/wallpaper-video-thumb.sh"
    readonly property string _videoOptimizeScript: (Quickshell.shellDir ? Quickshell.shellDir.toString().replace(/^file:\/\//, "") : ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell")) + "/scripts/runtime/wallpaper-video-optimize.sh"
    readonly property string _wallpaperScriptPath: (Quickshell.shellDir ? Quickshell.shellDir.toString().replace(/^file:\/\//, "") : ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell")) + "/scripts/runtime/wallpaper.sh"

    property bool videoManualPaused: false
    property int posterCacheVersion: 0
    property int optimizedVersion: 0
    property bool videoOptimizing: false
    property string videoOptimizingPath: ""
    property var videoMetaByPath: ({})
    property int videoMetaVersion: 0
    property var _thumbQueue: []
    property var _thumbInFlight: ({})
    property var _thumbFailed: ({})
    property var _activeVideoPlayers: ({})
    property var _monitorVideoSnapshots: ({})
    property var _lockVideoReadyScreens: ({})

    signal videoOptimized(string path, string optimizedPath)
    signal lockVideoReadyChanged(string screenName, bool ready)
    signal unlockVideoResumeRequested(string screenName, string path, real positionMs)
    signal selectorApplyRequested(string screenName, string path)

    function toggleVideoPause() {
        root.videoManualPaused = !root.videoManualPaused;
    }

    function cleanPath(filePath) {
        if (!filePath) return "";
        var s = String(filePath).trim();
        while (s.indexOf("file://") === 0) {
            s = s.substring(7);
        }
        return s;
    }

    function getFileExtension(filePath) {
        var clean = root.cleanPath(filePath);
        if (clean === "") return "";
        var slashIdx = clean.lastIndexOf("/");
        var name = slashIdx >= 0 ? clean.substring(slashIdx + 1) : clean;
        var dotIdx = name.lastIndexOf(".");
        if (dotIdx <= 0 || dotIdx === name.length - 1) return "";
        return name.substring(dotIdx + 1).toUpperCase();
    }

    function isVideoFile(filePath) {
        var ext = root.getFileExtension(filePath).toLowerCase();
        if (ext === "") return false;
        return root.supportedVideoExtensions.indexOf(ext) !== -1;
    }

    function getPosterPath(filePath) {
        var clean = root.cleanPath(filePath);
        if (clean === "") return "";
        if (!root.isVideoFile(clean)) return clean;
        return root.videoPosterCacheDir + "/" + Qt.md5(clean) + ".jpg";
    }

    function getPosterUrl(filePath) {
        var _v = root.posterCacheVersion;
        var p = root.getPosterPath(filePath);
        return p !== "" ? ("file://" + p) : "";
    }

    function getOptimizedMapPath(filePath) {
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return "";
        return root.videoOptimizedMapDir + "/" + Qt.md5(clean);
    }

    function ensureVideoPoster(filePath) {
        if (root._destroyed) return;
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return;
        if (root._thumbInFlight[clean] || root._thumbFailed[clean]) return;
        root._thumbInFlight[clean] = true;
        var q = root._thumbQueue.slice();
        q.push({ path: clean, force: false, refreshPalette: false });
        root._thumbQueue = q;
        root._pumpThumbQueue();
    }

    function regenerateVideoPoster(filePath, refreshPalette) {
        if (root._destroyed) return;
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return;
        delete root._thumbFailed[clean];
        root._thumbInFlight[clean] = true;
        var q = root._thumbQueue.slice();
        q.unshift({ path: clean, force: true, refreshPalette: !!refreshPalette });
        root._thumbQueue = q;
        root._pumpThumbQueue();
    }

    function _pumpThumbQueue() {
        if (root._destroyed || videoThumbProc.running || root._thumbQueue.length === 0) return;
        var q = root._thumbQueue.slice();
        var item = q.shift();
        root._thumbQueue = q;
        if (!item || !item.path) {
            root._pumpThumbQueue();
            return;
        }
        var args = ["nice", "-n", "19", root._videoThumbScript, item.path, "--pct", String(root.videoPosterPercent)];
        if (item.force) args.push("--force");
        videoThumbProc.targetPath = item.path;
        videoThumbProc.refreshPaletteAfter = !!item.refreshPalette;
        videoThumbProc.command = args;
        videoThumbProc.running = true;
    }

    function probeVideoMeta(filePath) {
        if (root._destroyed) return;
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return;
        videoMetaProc.targetPath = clean;
        videoMetaProc.command = [root._videoThumbScript, clean, "--pct", String(root.videoPosterPercent), "--print-meta"];
        videoMetaProc.running = false;
        videoMetaProc.running = true;
    }

    function optimizeVideoNow(filePath) {
        if (root._destroyed) return;
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return;
        root.videoOptimizing = true;
        root.videoOptimizingPath = clean;
        videoOptimizeProc.targetPath = clean;
        videoOptimizeProc.outBuf = "";
        videoOptimizeProc.command = [
            "nice", "-n", "19", root._videoOptimizeScript,
            clean,
            "--max-height", String(root.videoMaxHeight || "0"),
            "--max-fps", String(root.videoMaxFps || "0"),
            "--force"
        ];
        videoOptimizeProc.running = false;
        videoOptimizeProc.running = true;
    }

    function registerActiveVideoLayer(screenName, layerObj) {
        if (!screenName || !layerObj) return;
        root._activeVideoPlayers[screenName] = layerObj;
    }

    function unregisterActiveVideoLayer(screenName, layerObj) {
        if (!screenName) return;
        if (!layerObj || root._activeVideoPlayers[screenName] === layerObj) {
            delete root._activeVideoPlayers[screenName];
        }
    }

    function getLiveVideoPosition(screenName, expectedPath) {
        if (!screenName) return 0;
        var cleanExpected = root.cleanPath(expectedPath);
        var layer = root._activeVideoPlayers[screenName];
        if (layer && layer.isVideo && (cleanExpected === "" || root.cleanPath(layer.source) === cleanExpected)) {
            var livePos = Number(layer.currentPositionMs);
            if (!isNaN(livePos) && livePos >= 0) return Math.round(livePos);
        }
        var snap = root._monitorVideoSnapshots[screenName];
        if (snap && (cleanExpected === "" || snap.path === cleanExpected)) {
            return Math.max(0, Math.round(Number(snap.positionMs) || 0));
        }
        return 0;
    }

    function setLockVideoReady(screenName, ready) {
        if (!screenName) return;
        var nextReady = !!ready;
        var prevReady = !!root._lockVideoReadyScreens[screenName];
        if (prevReady === nextReady) return;
        var copy = Object.assign({}, root._lockVideoReadyScreens);
        if (nextReady) copy[screenName] = true;
        else delete copy[screenName];
        root._lockVideoReadyScreens = copy;
        root.lockVideoReadyChanged(screenName, nextReady);
    }

    function isLockVideoReady(screenName) {
        if (!screenName) return false;
        return !!root._lockVideoReadyScreens[screenName];
    }

    function prepareUnlockVideo(screenName, path, posMs) {
        if (!screenName) return;
        if (path && posMs !== undefined) {
            root.setMonitorVideoSnapshot(screenName, path, posMs);
        }
        root.setLockVideoReady(screenName, false);
        root.unlockVideoResumeRequested(screenName, root.cleanPath(path), Math.max(0, Math.round(Number(posMs) || 0)));
    }

    function setMonitorVideoSnapshot(screenName, path, posMs) {
        if (!screenName) return;
        var clean = root.cleanPath(path);
        root._monitorVideoSnapshots[screenName] = {
            path: clean,
            positionMs: Math.max(0, Math.round(Number(posMs) || 0)),
            timestampMs: Date.now()
        };
    }

    function getMonitorVideoSnapshot(screenName) {
        if (!screenName) return null;
        return root._monitorVideoSnapshots[screenName] || null;
    }

    // Runtime State para el Selector Dinámico e Integrado
    property bool selectorActive: false
    property bool selectorExiting: false
    property bool selectorLoaded: false
    property bool originalAspectMode: false
    property string activeSelectorMonitor: ""
    property string previewPath: ""
    property bool applyingFromSelector: false
    property bool isApplying: false
    property var selectorItems: []
    property int recentCount: 0
    property int globalIndex: 0

    // 3D Tilt State para el modo Preview
    property rect activePreviewRect: Qt.rect(0, 0, 0, 0)
    property real previewTiltX: 0.0
    property real previewTiltY: 0.0
    property bool previewTiltActive: false

    function resetPreviewTilt() {
        if (root.previewTiltX !== 0.0) root.previewTiltX = 0.0;
        if (root.previewTiltY !== 0.0) root.previewTiltY = 0.0;
        if (root.previewTiltActive) root.previewTiltActive = false;
    }

    function toggleOriginalAspectMode() {
        if (!root.selectorActive) return;
        root.resetPreviewTilt();
        root.originalAspectMode = !root.originalAspectMode;
    }

    function setOriginalAspectMode(active) {
        if (!root.selectorActive) return;
        if (root.originalAspectMode !== active) {
            root.resetPreviewTilt();
            root.originalAspectMode = active;
        }
    }

    // Apertura y Cierre del Selector (reutiliza DesktopHideService para ocultar ventanas)
    function openSelector() {
        if (root.selectorActive) return;
        if (!OverlayManager.requestOpen("wallpaper_selector")) return;

        root.refreshMonitorWallpapers();
        root.activeSelectorMonitor = DesktopHideService.hideWindows();

        deferredScanTimer.restart();
        unloadTimer.stop();
        exitSequenceTimer.stop();
        root.selectorExiting = false;
        root.selectorLoaded = true;
        root.selectorActive = true;
    }

    Timer {
        id: deferredScanTimer
        interval: 24
        repeat: false
        onTriggered: root.scanSelectorItems()
    }

    function closeSelector() {
        OverlayManager.release("wallpaper_selector");
        if (!root.selectorActive && !root.selectorLoaded) return;
        if (root.selectorExiting) return;

        root.resetPreviewTilt();
        root.originalAspectMode = false;
        root.selectorActive = false;
        root.selectorExiting = true;
        previewDebounceTimer.stop();
        root.previewPath = "";
        root.isApplying = false;

        exitSequenceTimer.restart();
    }

    function closeSelectorImmediate() {
        OverlayManager.release("wallpaper_selector");
        deferredScanTimer.stop();
        exitSequenceTimer.stop();
        previewDebounceTimer.stop();
        root.resetPreviewTilt();
        root.originalAspectMode = false;
        root.selectorActive = false;
        root.selectorExiting = false;
        root.previewPath = "";
        root.isApplying = false;
        if (!OverlayManager.isBlockerActive("welcome")) {
            DesktopHideService.restoreWindows();
        }
        if (root.selectorLoaded) {
            unloadTimer.restart();
        }
    }

    function toggleSelector() {
        if (root.selectorActive) root.closeSelector();
        else root.openSelector();
    }

    Timer {
        id: exitSequenceTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (!OverlayManager.isBlockerActive("welcome")) {
                DesktopHideService.restoreWindows();
            }

            root.selectorExiting = false;
            unloadTimer.restart();
        }
    }

    Timer {
        id: unloadTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (!root.selectorActive && !root.selectorExiting) {
                root.selectorLoaded = false;
                root.selectorItems = [];
                root.applyingFromSelector = false;
                root.isApplying = false;
            }
        }
    }

    // Navegación en el Carrusel
    Timer {
        id: previewDebounceTimer
        interval: 35
        repeat: false
        onTriggered: root._doUpdatePreview()
    }

    function nextItem() {
        if (root.selectorItems.length === 0) return;
        if (root.globalIndex < root.selectorItems.length - 1) {
            root.globalIndex++;
            root._updatePreview(false);
        }
    }

    function prevItem() {
        if (root.selectorItems.length === 0) return;
        if (root.globalIndex > 0) {
            root.globalIndex--;
            root._updatePreview(false);
        }
    }

    function selectIndex(idx) {
        if (idx >= 0 && idx < root.selectorItems.length) {
            root.globalIndex = idx;
            root._updatePreview(true);
        }
    }

    function _updatePreview(immediate) {
        if (immediate) {
            previewDebounceTimer.stop();
            root._doUpdatePreview();
        } else {
            previewDebounceTimer.restart();
        }
    }

    function _doUpdatePreview() {
        if (root.globalIndex >= 0 && root.globalIndex < root.selectorItems.length) {
            root.previewPath = root.selectorItems[root.globalIndex];
        } else {
            root.previewPath = "";
        }
    }

    function applyCurrent() {
        previewDebounceTimer.stop();
        if (root.isApplying || root.selectorItems.length === 0) return;
        var p = root.previewPath || root.selectorItems[root.globalIndex];
        if (!p) return;

        // Salir inmediatamente del modo de formato original al aplicar
        root.resetPreviewTilt();
        root.originalAspectMode = false;

        root.isApplying = true;
        root.applyingFromSelector = true;
        root.selectorApplyRequested(root.activeSelectorMonitor, p);

        applyWallpaperProc.targetPath = p;
        applyWallpaperProc.targetMonitor = root.activeSelectorMonitor;
        applyWallpaperProc.running = false;
        applyWallpaperProc.running = true;
    }

    function finishSelectorSession() {
        if (root.selectorActive) {
            root.closeSelector();
        }
    }

    // Actualización de Recientes con Límite de 15
    function addToRecents(path) {
        if (!path || path.trim() === "") return;
        var updated = [path];
        var curRecents = root.recents || [];
        for (var i = 0; i < curRecents.length && updated.length < 15; i++) {
            if (curRecents[i] !== path) {
                updated.push(curRecents[i]);
            }
        }
        root.recents = updated;
    }

    // Escaneo y Filtrado de Wallpapers
    function scanSelectorItems() {
        var dirs = root.resolvePaths(root.wallpaperDir);
        if (!dirs || dirs.length === 0) {
            root.selectorItems = [];
            return;
        }

        root.refreshMonitorWallpapers();

        // 1. Filtrar las primeras 3 recientes
        var rawRecents = (root.recents || []).slice(0, 3);

        // 2. Agregar los wallpapers actuales de todas las pantallas conectadas si no están ya en la lista
        var screens = Quickshell.screens || [];
        var curMons = root.monitorWallpapers || {};
        for (var s = 0; s < screens.length; s++) {
            var mName = screens[s] ? screens[s].name : "";
            if (mName && curMons[mName]) {
                var sWp = curMons[mName].trim();
                if (sWp !== "" && rawRecents.indexOf(sWp) === -1) {
                    rawRecents.push(sWp);
                }
            }
        }
        for (var monKey in curMons) {
            var wPath = (curMons[monKey] || "").trim();
            if (wPath !== "" && rawRecents.indexOf(wPath) === -1) {
                rawRecents.push(wPath);
            }
        }

        if (rawRecents.length > 0) {
            validateRecentsProc.targetRecents = rawRecents;
            var parts = [];
            for (var r = 0; r < rawRecents.length; r++) {
                parts.push("test -f '" + rawRecents[r].replace(/'/g, "'\\''") + "' && echo '" + rawRecents[r].replace(/'/g, "'\\''") + "'");
            }
            validateRecentsProc.command = ["/bin/sh", "-c", parts.join("; ")];
            validateRecentsProc.running = false;
            validateRecentsProc.running = true;
        } else {
            validateRecentsProc.validRecents = [];
            root._runFindProc([]);
        }
    }

    property bool _destroyed: false

    Process {
        id: validateRecentsProc
        property var targetRecents: []
        property var validRecents: []
        command: ["/bin/sh", "-c", "true"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim();
                if (p !== "") validateRecentsProc.validRecents.push(p);
            }
        }
        onStarted: validRecents = []
        onExited: {
            if (root._destroyed) return;
            root._runFindProc(validRecents);
        }
    }

    function _runFindProc(validRecents) {
        var dirs = root.resolvePaths(root.wallpaperDir);
        if (!dirs || dirs.length === 0) {
            findProc.validRecents = validRecents || [];
            findProc.collectedFiles = [];
            findProc.command = ["/bin/sh", "-c", "true"];
            findProc.running = false;
            findProc.running = true;
            return;
        }

        var findSuffix = "";
        switch (root.sortOrder) {
            case "name_asc":  findSuffix = " | awk '!seen[$0]++' | sort"; break;
            case "name_desc": findSuffix = " | awk '!seen[$0]++' | sort -r"; break;
            case "date_desc": findSuffix = " -printf '%T@ %p\\n' | awk '{ p=$0; sub(/^[^ ]+ /, \"\", p); if (!seen[p]++) print }' | sort -rn | cut -d' ' -f2-"; break;
            case "date_asc":  findSuffix = " -printf '%T@ %p\\n' | awk '{ p=$0; sub(/^[^ ]+ /, \"\", p); if (!seen[p]++) print }' | sort -n | cut -d' ' -f2-"; break;
            case "random":    findSuffix = " | awk '!seen[$0]++' | shuf"; break;
            default:          findSuffix = " | awk '!seen[$0]++' | sort"; break;
        }

        var script =
            "valid_dirs=()\n" +
            "for d in \"$@\"; do\n" +
            "    [ -d \"$d\" ] && valid_dirs+=(\"$d\")\n" +
            "done\n" +
            "[ ${#valid_dirs[@]} -eq 0 ] && exit 0\n" +
            "find -L \"${valid_dirs[@]}\" -type f ! -path '*/.*' \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' -o -iname '*.m4v' -o -iname '*.avi' \\)" + findSuffix;

        findProc.validRecents = validRecents;
        findProc.command = ["/bin/bash", "-c", script, "bash"].concat(dirs);
        findProc.running = false;
        findProc.running = true;
    }

    Process {
        id: findProc
        property var validRecents: []
        property var collectedFiles: []
        command: ["/bin/sh", "-c", "true"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim();
                if (p !== "") findProc.collectedFiles.push(p);
            }
        }
        onStarted: collectedFiles = []
        onExited: {
            if (root._destroyed) return;
            var rec = validRecents || [];
                var recMap = {};
                for (var i = 0; i < rec.length; i++) recMap[rec[i]] = true;

                var filtered = [];
                for (var j = 0; j < collectedFiles.length; j++) {
                    if (!recMap[collectedFiles[j]]) {
                        filtered.push(collectedFiles[j]);
                    }
                }

                var fullList = rec.concat(filtered);
                root.selectorItems = fullList;
                root.recentCount = rec.length;

                // Buscar el índice del wallpaper actualmente activo en el monitor enfocado
                var curWp = root.getWallpaperForMonitor(root.activeSelectorMonitor);
                var foundIdx = -1;
                if (curWp) {
                    for (var k = 0; k < fullList.length; k++) {
                        if (fullList[k] === curWp) {
                            foundIdx = k;
                            break;
                        }
                    }
                }
                root.globalIndex = (foundIdx >= 0) ? foundIdx : 0;
                root._updatePreview(true);
        }
    }

    Process {
        id: applyWallpaperProc
        property string targetPath: ""
        property string targetMonitor: ""
        command: {
            var home = Quickshell.env("HOME") || "";
            var script = (Quickshell.shellDir ?? ((Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")) + "/quickshell/CripertoShell")) + "/scripts/runtime/wallpaper.sh";
            var args = [script];
            if (targetMonitor !== "") {
                args.push("-m", targetMonitor);
            }
            args.push(targetPath);
            return args;
        }
        running: false
        onExited: exitCode => {
            if (root._destroyed) return;
            root.isApplying = false;
            if (exitCode === 0) {
                root.addToRecents(targetPath);
                if (root.isVideoFile(targetPath)) {
                    root.posterCacheVersion++;
                }
                root.refreshMonitorWallpapers();
            }
            // Fallback de seguridad por si Background ya estaba en la misma imagen
            fallbackExitTimer.restart();
        }
    }

    Timer {
        id: fallbackExitTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (root.selectorActive && root.applyingFromSelector) {
                root.finishSelectorSession();
            }
        }
    }

    // Seguimiento dinámico de foco y cambios de monitor
    Connections {
        target: HyprlandEvents
        function onFocusedMonChanged() {
            if (root.selectorActive) {
                var mon = (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : "";
                if (mon && mon !== root.activeSelectorMonitor) {
                    root.activeSelectorMonitor = mon;
                    var curWp = root.getWallpaperForMonitor(mon);
                    if (curWp) {
                        for (var i = 0; i < root.selectorItems.length; i++) {
                            if (root.selectorItems[i] === curWp) {
                                root.globalIndex = i;
                                root._updatePreview(true);
                                break;
                            }
                        }
                    }
                }
            }
        }
        function onMonitorChanged() {
            root.refreshMonitorWallpapers();
        }
    }

    Process {
        id: readMonitorCachesProc
        property var _parsedWallpapers: ({})
        command: ["/bin/sh", "-c",
            "cd \"${XDG_CACHE_HOME:-$HOME/.cache}/qs-wallpaper\" 2>/dev/null || exit 0; " +
            "for f in current_*; do " +
            "  [ -f \"$f\" ] || continue; " +
            "  case \"$f\" in current_mask*|*alpha*|*lock*) continue;; esac; " +
            "  m=\"${f#current_}\"; " +
            "  p=$(tr -d '\\r' < \"$f\" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | tr -d '\\n'); " +
            "  [ -n \"$p\" ] && printf '%s\\t%s\\n' \"$m\" \"$p\"; " +
            "done"]
        running: false
        onStarted: _parsedWallpapers = ({})
        stdout: SplitParser {
            onRead: line => {
                var tabIdx = line.indexOf("\t");
                if (tabIdx <= 0) return;
                var mon = line.slice(0, tabIdx).trim();
                var p = line.slice(tabIdx + 1).trim();
                if (mon !== "" && p !== "") {
                    readMonitorCachesProc._parsedWallpapers[mon] = p;
                }
            }
        }
        onExited: {
            if (root._destroyed) return;
            var merged = Object.assign({}, root.monitorWallpapers, readMonitorCachesProc._parsedWallpapers);
            root.monitorWallpapers = merged;
        }
    }

    function refreshMonitorWallpapers() {
        readMonitorCachesProc.running = false;
        readMonitorCachesProc.running = true;
    }

    Component.onCompleted: {
        OverlayManager.register("wallpaper_selector", function(immediate) {
            if (immediate) root.closeSelectorImmediate();
            else root.closeSelector();
        }, OverlayManager.tierInteractive);
        root.refreshMonitorWallpapers();
    }

    // Path Resolution (delegated to ConfigIO)
    function resolvePath(path) {
        return ConfigIO.resolvePath(path)
    }

    function resolvePaths(rawDirs) {
        return ConfigIO.resolvePaths(rawDirs)
    }

    readonly property string resolvedWallpaperDir: ConfigIO.resolvePaths(wallpaperDir).join(" : ")

    // Configuraciones por monitor
    property var monitorWallpapers: ({})
    property var monitorMasks: ({})
    property var monitorParallax: ({})
    property var monitorZoom: ({})

    readonly property string activeMonitorWallpaper: {
        var mon = activeSelectorMonitor;
        var map = monitorWallpapers;
        if (mon && map && (mon in map)) return map[mon];
        return "";
    }

    function isTransparentFormat(filePath) {
        if (!filePath || root.isVideoFile(filePath)) return false;
        var lower = filePath.toLowerCase();
        return lower.endsWith(".png") || lower.endsWith(".webp") || lower.endsWith(".svg") || lower.endsWith(".gif");
    }

    function getWallpaperForMonitor(monName) {
        if (monName && monitorWallpapers && (monName in monitorWallpapers) && monitorWallpapers[monName] !== "") {
            return monitorWallpapers[monName];
        }
        return "";
    }

    function getMaskForMonitor(monName) {
        if (monName && monitorMasks && (monName in monitorMasks) && monitorMasks[monName] !== "") {
            return monitorMasks[monName];
        }
        return "";
    }

    function isParallaxEnabledFor(monName) {
        if (!enableParallax) return false;
        if (monName && monitorParallax && (monName in monitorParallax)) {
            return monitorParallax[monName];
        }
        return enableParallax;
    }

    function getZoomForMonitor(monName) {
        if (monName && monitorZoom && (monName in monitorZoom)) {
            return monitorZoom[monName];
        }
        return zoomPercent;
    }

    function setMonitorWallpaper(monName, path) {
        if (!monName) return;
        var map = Object.assign({}, root.monitorWallpapers);
        map[monName] = path;
        root.monitorWallpapers = map;
        _persistMonitorKey("monitor." + monName + ".wallpaper", path);
    }

    function setMonitorMask(monName, path) {
        if (!monName) return;
        var map = Object.assign({}, root.monitorMasks);
        map[monName] = path;
        root.monitorMasks = map;
        _persistMonitorKey("monitor." + monName + ".mask", path);
    }

    function setMonitorParallax(monName, enabled) {
        if (!monName) return;
        var map = Object.assign({}, root.monitorParallax);
        map[monName] = enabled;
        root.monitorParallax = map;
        _persistMonitorKey("monitor." + monName + ".enableParallax", enabled ? "true" : "false");
    }

    function setMonitorZoom(monName, zoom) {
        if (!monName) return;
        var map = Object.assign({}, root.monitorZoom);
        map[monName] = zoom;
        root.monitorZoom = map;
        _persistMonitorKey("monitor." + monName + ".zoomPercent", zoom.toString());
    }

    function _persistMonitorKey(key, value) {
        saveMonitorKeyProc.keyToSave = key;
        saveMonitorKeyProc.valToSave = value;
        saveMonitorKeyProc.running = false;
        saveMonitorKeyProc.running = true;
    }

    function postApply(raw) {
        if (!raw) return;
        var mWp = {};
        var mMk = {};
        var mPar = {};
        var mZoom = {};
        for (var k in raw) {
            var match = k.match(/^monitor\.([^.]+)\.(.+)$/);
            if (match) {
                var mon = match[1];
                var prop = match[2];
                if (prop === "wallpaper") {
                    mWp[mon] = raw[k];
                } else if (prop === "mask") {
                    mMk[mon] = raw[k];
                } else if (prop === "enableParallax") {
                    mPar[mon] = (raw[k] === "true" || raw[k] === true);
                } else if (prop === "zoomPercent") {
                    mZoom[mon] = parseInt(raw[k], 10) || 110;
                }
            }
        }
        root.monitorWallpapers = mWp;
        root.monitorMasks = mMk;
        root.monitorParallax = mPar;
        root.monitorZoom = mZoom;
    }

    Process {
        id: saveMonitorKeyProc
        property string keyToSave: ""
        property string valToSave: ""
        command: ["/bin/sh", "-c",
            "conf=\"${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/wallpaper.conf\"; " +
            "[ -f \"$conf\" ] && [ -n \"$1\" ] || exit 0; " +
            "tmp=\"${conf}.tmp.$$\"; " +
            "awk -v k=\"$1\" -v v=\"$2\" '" +
            "{ eq = index($0, \"=\"); if (eq > 0) { lhs = substr($0, 1, eq - 1); sub(/^[ \\t]+|[ \\t]+$/, \"\", lhs); if (lhs == k && !done) { print k \" = \" v; done = 1; next } } print } " +
            "END { if (!done) print k \" = \" v }' \"$conf\" > \"$tmp\" && mv -f \"$tmp\" \"$conf\"",
            "sh", keyToSave, valToSave]
        running: false
    }

    // Eje efectivo del parallax en el monitor primario.
    // "horizontal" | "vertical". Lo actualiza Background.qml (monitor primario).
    property string effectiveAxis: "horizontal"
    // Último style aplicado a theme.lua, para evitar escrituras/reloads redundantes.
    property string _lastAppliedStyle: ""
    // Style que se aplicaría AHORA, sin filtrar.
    readonly property string _desiredStyle: {
        var axis = root.effectiveAxis;
        var rev = root.reverseDirection;
        var base = (axis === "vertical") ? "slidevert" : "slide";
        return rev ? (base + " -100%") : base;
    }
    function _scheduleStyleApply() {
        styleDebounce.restart();
    }

    onReverseDirectionChanged: _scheduleStyleApply()
    onEffectiveAxisChanged: _scheduleStyleApply()

    ConfigBinder { target: root; configName: "wallpaper" }



    // Sync animation style de Hyprland en user_settings.lua con debounce para coalescer scroll rápido
    Timer {
        id: styleDebounce

        interval: 400
        repeat: false
        onTriggered: {
            var s = root._desiredStyle;
            if (s === root._lastAppliedStyle)
                return ;

            root._lastAppliedStyle = s;
            var patchJson = JSON.stringify({
                __animations: {
                    workspaces: {
                        enabled: true,
                        speed: 7,
                        bezier: "menu_decel",
                        style: s
                    }
                }
            });
            Quickshell.execDetached(["hyprctl", "eval", "hl.animation({ leaf = \"workspaces\", enabled = true, speed = 7, bezier = \"menu_decel\", style = " + JSON.stringify(s) + " })"]);
            themeStyleProc.command = [
                Quickshell.shellDir + "/bin/qs-helper",
                "hypr-config", "patch",
                "--file", "theme",
                "--json", patchJson
            ];
            themeStyleProc.running = true;
        }
    }

    Process {
        id: themeStyleProc

        command: ["/bin/sh", "-c", "true"]
        running: false
        onExited: function(exitCode) {
            if (root._destroyed) return;
            if (exitCode !== 0) {
                console.warn("[wallpaper] themeStyleProc exit=" + exitCode);
                root._lastAppliedStyle = "";
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return console.log(line);
            }
        }

        stderr: SplitParser {
            onRead: (line) => {
                return console.warn(line);
            }
        }

    }

    Process {
        id: videoThumbProc
        property string targetPath: ""
        property bool refreshPaletteAfter: false
        command: ["/bin/sh", "-c", "true"]
        running: false
        onExited: exitCode => {
            if (root._destroyed) return;
            var p = videoThumbProc.targetPath;
            var doPal = videoThumbProc.refreshPaletteAfter;
            if (p !== "") delete root._thumbInFlight[p];
            if (exitCode === 0) {
                root.posterCacheVersion++;
                if (doPal && p !== "") {
                    Quickshell.execDetached(["env", "FORCE_WALLPAPER_COLOR=true", "FORCE_REGEN_POSTER=false", root._wallpaperScriptPath, "--theme-only", p]);
                }
            } else if (p !== "") {
                root._thumbFailed[p] = true;
            }
            root._pumpThumbQueue();
        }
    }

    Process {
        id: videoMetaProc
        property string targetPath: ""
        property string outBuf: ""
        command: ["/bin/sh", "-c", "true"]
        running: false
        onStarted: outBuf = ""
        stdout: SplitParser {
            onRead: line => {
                if (line && line.trim() !== "") videoMetaProc.outBuf = line.trim();
            }
        }
        onExited: exitCode => {
            if (root._destroyed) return;
            var p = videoMetaProc.targetPath;
            if (exitCode === 0 && p !== "" && videoMetaProc.outBuf !== "") {
                try {
                    var parsed = JSON.parse(videoMetaProc.outBuf);
                    var next = Object.assign({}, root.videoMetaByPath);
                    next[p] = parsed;
                    root.videoMetaByPath = next;
                    root.videoMetaVersion++;
                } catch (e) {}
            }
            videoMetaProc.outBuf = "";
        }
    }

    Process {
        id: videoOptimizeProc
        property string targetPath: ""
        property string outBuf: ""
        command: ["/bin/sh", "-c", "true"]
        running: false
        onStarted: outBuf = ""
        stdout: SplitParser {
            onRead: line => {
                if (line && line.trim() !== "") videoOptimizeProc.outBuf = line.trim();
            }
        }
        onExited: exitCode => {
            if (root._destroyed) return;
            var srcPath = videoOptimizeProc.targetPath;
            var optPath = videoOptimizeProc.outBuf;
            root.videoOptimizing = false;
            root.videoOptimizingPath = "";
            videoOptimizeProc.outBuf = "";
            if (exitCode === 0 && srcPath !== "" && optPath !== "") {
                root.optimizedVersion++;
                root.videoOptimized(srcPath, optPath);
            }
        }
    }

    Component.onDestruction: {
        _destroyed = true;
        deferredScanTimer.stop();
        exitSequenceTimer.stop();
        unloadTimer.stop();
        previewDebounceTimer.stop();
        fallbackExitTimer.stop();
        styleDebounce.stop();
        if (validateRecentsProc.running) validateRecentsProc.running = false;
        if (findProc.running) findProc.running = false;
        if (applyWallpaperProc.running) applyWallpaperProc.running = false;
        if (readMonitorCachesProc.running) readMonitorCachesProc.running = false;
        if (saveMonitorKeyProc.running) saveMonitorKeyProc.running = false;
        if (themeStyleProc.running) themeStyleProc.running = false;
        if (videoThumbProc.running) videoThumbProc.running = false;
        if (videoMetaProc.running) videoMetaProc.running = false;
        if (videoOptimizeProc.running) videoOptimizeProc.running = false;
    }

}
