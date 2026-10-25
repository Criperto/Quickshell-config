// ─────────────────────────────────────────────────────────────────────────────
// Background.qml  —  Capa de wallpaper del shell con parallax, zoom hotplug
//                    y selector interactivo integrado.
// ─────────────────────────────────────────────────────────────────────────────

import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import quickshell 1.0

Scope {
    id: bgRoot

    property bool _ready: false
    readonly property real zoomOutScale: 0.85
    signal pulseRequested()

    // ── IPC: Control y testing de Wallpaper y Selector ─────────────────────
    IpcHandler {
        id: wallpaperIpc
        target: "wallpaper"

        function toggle(): string {
            WallpaperConfig.toggleSelector()
            return WallpaperConfig.selectorActive ? "active" : "inactive"
        }

        function toggleSelector(): string {
            return toggle()
        }

        function open(): string {
            WallpaperConfig.openSelector()
            return "opened"
        }

        function openSelector(): string {
            return open()
        }

        function close(): string {
            WallpaperConfig.closeSelector()
            return "closed"
        }

        function closeSelector(): string {
            return close()
        }

        function zoomOut(): string {
            WallpaperConfig.openSelector()
            return "zoom_out"
        }

        function zoomIn(): string {
            WallpaperConfig.closeSelector()
            return "zoom_in"
        }

        function pulse(): string {
            bgRoot.pulseRequested()
            return "pulsing"
        }

        function status(): string {
            return WallpaperConfig.selectorActive ? "zoomed_out" : "normal"
        }
    }

    IpcHandler {
        target: "background"

        function toggle(): string { return wallpaperIpc.toggle() }
        function toggleSelector(): string { return wallpaperIpc.toggle() }
        function open(): string { return wallpaperIpc.open() }
        function openSelector(): string { return wallpaperIpc.openSelector() }
        function close(): string { return wallpaperIpc.close() }
        function closeSelector(): string { return wallpaperIpc.closeSelector() }
        function zoomOut(): string { return wallpaperIpc.zoomOut() }
        function zoomIn(): string { return wallpaperIpc.zoomIn() }
        function pulse(): string { return wallpaperIpc.pulse() }
        function status(): string { return wallpaperIpc.status() }
    }

    // ── LazyLoader del Selector Flotante (descarga completa de memoria al cerrar) ──
    LazyLoader {
        id: selectorLoader
        active: WallpaperConfig.selectorLoaded

        WallpaperSelector {
            id: selectorOverlay
        }
    }

    // Timer de estabilización inicial
    Timer {
        id: startupDelayTimer
        interval: 200
        running: true
        repeat: false
        onTriggered: {
            bgRoot._ready = true
        }
    }

    Variants {
        id: bgVariants
        model: bgRoot._ready ? Quickshell.screens : []

        readonly property bool _dbg: Quickshell.env("QS_BG_DEBUG") === "1"
        function _log(msg) { if (bgVariants._dbg) console.log("[Background]", msg) }

        Scope {
            id: bgScope
            required property ShellScreen modelData

            readonly property string screenName: modelData ? modelData.name : ""
            readonly property real hotplugPulseScale: 0.90

            readonly property bool isCurrentWallpaperTransparent: WallpaperConfig.isTransparentFormat(bgScope.currentPath)
            readonly property bool isSelectorFocusedScreen: WallpaperConfig.selectorActive && (screenName === WallpaperConfig.activeSelectorMonitor)
            readonly property bool isParallaxEnabled: Theme.animationsEnabled && WallpaperConfig.isParallaxEnabledFor(screenName) && !isZoomedOrZooming
            readonly property bool isParallaxActive: isParallaxEnabled
            readonly property int zoomPercent: WallpaperConfig.getZoomForMonitor(screenName)

            property real animParallaxProgress: isParallaxActive ? 1.0 : 0.0
            Behavior on animParallaxProgress {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
            }

            property real animWorkspaceFrac: workspaceFrac
            Behavior on animWorkspaceFrac {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
            }

            readonly property string _cachePath:
                Quickshell.env("HOME") + "/.cache/qs-wallpaper/current"

            readonly property string _monitorCachePath:
                (screenName !== "") ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + screenName) : _cachePath

            readonly property string _typePath:
                Quickshell.env("HOME") + "/.cache/qs-wallpaper/type"

            property string _currentPath: ""

            readonly property bool _isPrimary: {
                var screens = Quickshell.screens ?? []
                return screens.length > 0 && screens[0] === modelData
            }

            function _resolvePath() {
                var sName = screenName
                if (!sName && modelData) {
                    sName = modelData.name || ""
                }
                var t = ""
                try { t = typeFile.text().trim() } catch (e) {}

                if (t === "video") {
                    var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
                    var monFrame = runtimeDir + "/qs_video_frame_" + sName + ".png"
                    var f = runtimeDir + "/qs_video_frame.png"
                    var cur = ""
                    try { cur = monitorCacheFile.text().trim() } catch(e) {}
                    if (!cur && sName !== "") {
                        cur = WallpaperConfig.getWallpaperForMonitor(sName) || ""
                    }
                    if (!cur && (_isPrimary || _monitorCachePath === _cachePath)) {
                        try { cur = cacheFile.text().trim() } catch(e) {}
                    }
                    return "file://" + (cur !== "" ? cur : (sName !== "" ? monFrame : f))
                }

                var p = ""
                try { p = monitorCacheFile.text().trim() } catch (e) {}
                if (!p && sName !== "") {
                    p = WallpaperConfig.getWallpaperForMonitor(sName) || ""
                    if (p !== "" && _monitorCachePath !== _cachePath) {
                        syncCacheProc.targetFile = _monitorCachePath
                        syncCacheProc.targetContent = p
                        syncCacheProc.running = false
                        syncCacheProc.running = true
                    }
                }
                if (!p && (_isPrimary || _monitorCachePath === _cachePath)) {
                    try { p = cacheFile.text().trim() } catch (e) {}
                }
                return p !== "" ? "file://" + p : ""
            }

            function _checkPathUpdate() {
                var p = _resolvePath()
                if (p !== "" && p !== currentPath) {
                    currentPath = p
                }
            }

            Timer {
                id: hotplugCheckTimer
                interval: 120
                repeat: false
                onTriggered: {
                    monitorCacheFile.reload()
                    bgScope._checkPathUpdate()
                }
            }

            Process {
                id: syncCacheProc
                command: ["python3", "-B", "-c", "import sys; open(sys.argv[1], 'w').write(sys.argv[2] + '\\n')", targetFile, targetContent]
                property string targetFile: ""
                property string targetContent: ""
                running: false
            }

            property int _wsEventTrigger: 0

            readonly property var _monitor: {
                var _e = _wsEventTrigger
                var _mv = HyprlandEvents.monitorsVersion
                var _mons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
                return HyprlandEvents.getMonitor(screenName !== "" ? screenName : (modelData ? modelData.name : ""))
            }

            readonly property var _wsRulesTrigger: (typeof OverviewState !== "undefined") ? OverviewState.workspaceMonitors : ({})
            readonly property int _wsTrigger: {
                var _e = _wsEventTrigger
                var _wv = HyprlandEvents.workspacesVersion
                var _fw = (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id !== undefined) ? Hyprland.focusedWorkspace.id : 0
                var _aw = (_monitor && _monitor.activeWorkspace && _monitor.activeWorkspace.id !== undefined) ? _monitor.activeWorkspace.id : 0
                return _fw | (_aw << 16) | ((_e & 0xFF) << 24)
            }

            readonly property int _currentWs: {
                var _t = _wsTrigger
                var _r = _wsRulesTrigger
                return HyprlandEvents.getActiveWorkspaceId(screenName !== "" ? screenName : (modelData ? modelData.name : ""), 1)
            }
            readonly property int _totalWs: {
                var _t = _wsTrigger
                var _r = _wsRulesTrigger
                return HyprlandEvents.getTotalWorkspaces(10)
            }

            property string currentPath: _resolvePath()
            property string ambientWallpaperPath: ""
            property string _oldPath: ""
            property string _newPath: ""
            property real _progress: 1.0
            property bool _isFirstLoad: true
            property real _firstLoadOpacity: 0.0
            property real zoomOutProgress: WallpaperConfig.selectorActive ? 100.0 : 0.0
            Behavior on zoomOutProgress {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !hotplugPulseAnim.running
                SpringAnimation {
                    spring:  10.00
                    damping: 0.65
                    mass:    1.00
                    epsilon: 2.00
                }
            }

            property real _pulseScale: 1.0
            readonly property real _selectorScale: (Theme.animationsEnabled && !GamemodeService.gamemodeActive)
                ? (1.0 - (zoomOutProgress / 100.0) * (1.0 - bgRoot.zoomOutScale))
                : (WallpaperConfig.selectorActive ? bgRoot.zoomOutScale : 1.0)

            readonly property real hotplugScale: hotplugPulseAnim.running ? _pulseScale : _selectorScale
            readonly property bool isHotplugAnimating: hotplugPulseAnim.running || (zoomOutProgress > 0.5 && zoomOutProgress < 99.5) || (hotplugScale < 0.999)
            readonly property bool isZoomedOrZooming: WallpaperConfig.selectorActive || WallpaperConfig.selectorExiting || (zoomOutProgress > 0.01) || (hotplugScale < 0.999) || (aspectMorphProgress > 0.01)

            readonly property bool isOriginalAspectActive: isSelectorFocusedScreen && WallpaperConfig.originalAspectMode

            readonly property real activeImageW: {
                if (isSelectorFocusedScreen) {
                    if (livePreviewLayer._slotAVisible && previewImgA.implicitWidth > 0) return previewImgA.implicitWidth;
                    if (!livePreviewLayer._slotAVisible && previewImgB.implicitWidth > 0) return previewImgB.implicitWidth;
                }
                if (newWp.implicitWidth > 0) return newWp.implicitWidth;
                return modelData ? modelData.width : 1920;
            }
            readonly property real activeImageH: {
                if (isSelectorFocusedScreen) {
                    if (livePreviewLayer._slotAVisible && previewImgA.implicitHeight > 0) return previewImgA.implicitHeight;
                    if (!livePreviewLayer._slotAVisible && previewImgB.implicitHeight > 0) return previewImgB.implicitHeight;
                }
                if (newWp.implicitHeight > 0) return newWp.implicitHeight;
                return modelData ? modelData.height : 1080;
            }
            readonly property real activeImageAspect: (activeImageW > 0 && activeImageH > 0)
                ? (activeImageW / activeImageH)
                : (modelData ? (modelData.width / Math.max(1, modelData.height)) : (16.0 / 10.0))

            property real aspectMorphProgress: isOriginalAspectActive ? 1.0 : 0.0
            Behavior on aspectMorphProgress {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring:  10.00
                    damping: 0.65
                    mass:    1.00
                    epsilon: 2.00
                }
            }

            readonly property real _sw: modelData ? modelData.width : 1920
            readonly property real _sh: modelData ? modelData.height : 1080
            readonly property int _maxDisplayDim: Math.max(_sw, _sh)

            readonly property real _availTopPad: 28
            readonly property real _availBottomPad: 154
            readonly property real _availH: Math.max(100, _sh - _availTopPad - _availBottomPad)
            readonly property real _availW: Math.round(_sw * 0.92)

            readonly property real targetOrigW: (activeImageAspect <= (_availW / Math.max(1, _availH)))
                ? Math.round(_availH * activeImageAspect)
                : _availW
            readonly property real targetOrigH: (activeImageAspect <= (_availW / Math.max(1, _availH)))
                ? Math.round(_availH)
                : Math.round(_availW / Math.max(0.01, activeImageAspect))

            property real animOrigW: targetOrigW
            Behavior on animOrigW {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring:  10.00
                    damping: 0.65
                    mass:    1.00
                    epsilon: 2.00
                }
            }
            property real animOrigH: targetOrigH
            Behavior on animOrigH {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring:  10.00
                    damping: 0.65
                    mass:    1.00
                    epsilon: 2.00
                }
            }

            readonly property real _stdW: Math.round(_sw * hotplugScale)
            readonly property real _stdH: Math.round(_sh * hotplugScale)
            readonly property real _stdX: Math.round((_sw - _stdW) / 2)
            readonly property real _stdY: Math.round((_sh - _stdH) / 2)

            readonly property real _origX: Math.round((_sw - animOrigW) / 2)
            readonly property real _origY: Math.round(_availTopPad + (_availH - animOrigH) / 2)

            readonly property real clipperWidth: Math.round(_stdW + (animOrigW - _stdW) * aspectMorphProgress)
            readonly property real clipperHeight: Math.round(_stdH + (animOrigH - _stdH) * aspectMorphProgress)
            readonly property real clipperX: Math.round(_stdX + (_origX - _stdX) * aspectMorphProgress)
            readonly property real clipperY: Math.round(_stdY + (_origY - _stdY) * aspectMorphProgress)

            // Publicar el rectángulo de la preview original hacia WallpaperConfig
            readonly property rect _currentOrigRect: Qt.rect(_origX, _origY, animOrigW, animOrigH)
            on_CurrentOrigRectChanged: {
                if (isSelectorFocusedScreen && isOriginalAspectActive) {
                    WallpaperConfig.activePreviewRect = _currentOrigRect
                }
            }
            onIsOriginalAspectActiveChanged: {
                if (isSelectorFocusedScreen && isOriginalAspectActive) {
                    WallpaperConfig.activePreviewRect = _currentOrigRect
                } else if (isSelectorFocusedScreen && !isOriginalAspectActive) {
                    WallpaperConfig.activePreviewRect = Qt.rect(0, 0, 0, 0)
                }
            }

            // ── 3D Tilt Hover Effect para la preview original (estilo Spotify) ──
            readonly property bool tiltActive: isOriginalAspectActive && isSelectorFocusedScreen && WallpaperConfig.previewTiltActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            readonly property real maxTiltAngle: 12.0
            property real tiltAngleX: tiltActive ? (-WallpaperConfig.previewTiltY * maxTiltAngle) : 0.0
            property real tiltAngleY: tiltActive ? (WallpaperConfig.previewTiltX * maxTiltAngle) : 0.0
            property real tiltScale: tiltActive ? 1.03 : 1.0
            readonly property bool isTilting: Math.abs(tiltAngleX) > 0.05 || Math.abs(tiltAngleY) > 0.05 || Math.abs(tiltScale - 1.0) > 0.001

            Behavior on tiltAngleX {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }
            Behavior on tiltAngleY {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }
            Behavior on tiltScale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            readonly property real maxRounding: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0) ? HyprlandConfig.rounding : 20
            readonly property real currentRounding: {
                if (hotplugScale >= 0.999 && aspectMorphProgress <= 0.01) return 0.0
                if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) return maxRounding
                var scaleFrac = Math.min(1.0, (1.0 - hotplugScale) / Math.max(0.001, (1.0 - bgRoot.zoomOutScale)))
                var frac = Math.max(scaleFrac, aspectMorphProgress)
                return Math.round(frac * maxRounding)
            }

            property real _lockedWorkspaceFrac: 0.0
            readonly property real _liveWorkspaceFrac: {
                var _t = _wsTrigger
                var _r = _wsRulesTrigger
                return HyprlandEvents.getWorkspaceFraction(screenName !== "" ? screenName : (modelData ? modelData.name : ""), 10)
            }
            on_LiveWorkspaceFracChanged: {
                if (!isZoomedOrZooming) {
                    _lockedWorkspaceFrac = _liveWorkspaceFrac
                }
            }
            readonly property real workspaceFrac: isZoomedOrZooming ? _lockedWorkspaceFrac : _liveWorkspaceFrac

            onZoomOutProgressChanged: {
                if (zoomOutProgress <= 0.01 && !WallpaperConfig.selectorActive && ambientWallpaperPath !== currentPath) {
                    ambientWallpaperPath = currentPath
                }
            }

            on_ProgressChanged: {
                if (_progress === 1.0 && _oldPath !== _newPath) {
                    _oldPath = _newPath
                }
            }

            onScreenNameChanged: {
                if (screenName !== "") {
                    monitorCacheFile.reload()
                    _checkPathUpdate()
                    hotplugCheckTimer.restart()
                }
            }

            on_MonitorCachePathChanged: {
                monitorCacheFile.reload()
                _checkPathUpdate()
                hotplugCheckTimer.restart()
            }

            property bool _pendingZoom: false
            property bool _pendingPulse: false

            function _startManualZoomOut() {
                zoomOutProgress = 100.0
            }

            Component.onCompleted: {
                var p = _resolvePath()
                if (p !== "") {
                    if (currentPath !== p) {
                        currentPath = p
                    }
                    if (_newPath === "") {
                        _oldPath = p
                        _newPath = p
                        _progress = 1.0
                    }
                    if (ambientWallpaperPath === "") {
                        ambientWallpaperPath = p
                    }
                }
                if (WallpaperConfig.selectorActive) {
                    zoomOutProgress = 100.0
                }
            }

            Connections {
                target: bgRoot
                function onPulseRequested() {
                    if (newWp.status === Image.Ready) {
                        hotplugPulseAnim.restart()
                    } else {
                        bgScope._pendingPulse = true
                    }
                }
            }

            Connections {
                target: WallpaperConfig
                function onSelectorActiveChanged() {
                    if (hotplugPulseAnim.running) hotplugPulseAnim.stop()
                    if (!WallpaperConfig.selectorActive) {
                        bgScope._pendingZoom = false
                        bgScope.zoomOutProgress = 0.0
                    } else {
                        if (newWp.status === Image.Ready) {
                            bgScope.zoomOutProgress = 100.0
                        } else {
                            bgScope._pendingZoom = true
                        }
                    }
                }

                function onMonitorWallpapersChanged() {
                    bgScope._checkPathUpdate()
                }
            }

            readonly property int _screenCount: (Quickshell.screens && Quickshell.screens.length) ? Quickshell.screens.length : 1
            on_ScreenCountChanged: {
                if (!bgScope._isFirstLoad && Theme.animationsEnabled && !GamemodeService.gamemodeActive && !WallpaperConfig.selectorActive) {
                    hotplugDebounce.restart()
                }
            }

            Connections {
                target: HyprlandEvents
                function onWorkspaceChanged() {
                    bgScope._wsEventTrigger++
                }
                function onFocusedMonChanged() {
                    bgScope._wsEventTrigger++
                }
                function onMonitorChanged() {
                    bgScope._wsEventTrigger++
                    monitorCacheFile.reload()
                    WallpaperConfig.refreshMonitorWallpapers()
                    bgScope._checkPathUpdate()
                    hotplugCheckTimer.restart()
                    if (!bgScope._isFirstLoad && Theme.animationsEnabled && !GamemodeService.gamemodeActive && !WallpaperConfig.selectorActive) {
                        hotplugDebounce.restart()
                    }
                }
                function onConfigReloaded() {
                    bgScope._wsEventTrigger++
                    monitorCacheFile.reload()
                    bgScope._checkPathUpdate()
                }
            }

            Timer {
                id: hotplugDebounce
                interval: 100
                repeat: false
                onTriggered: {
                    if (!bgScope._isFirstLoad && Theme.animationsEnabled && !GamemodeService.gamemodeActive && !WallpaperConfig.selectorActive) {
                        if (newWp.status === Image.Ready) {
                            hotplugPulseAnim.restart()
                        } else {
                            bgScope._pendingPulse = true
                        }
                    }
                }
            }

            SequentialAnimation {
                id: hotplugPulseAnim
                NumberAnimation {
                    target: bgScope
                    property: "_pulseScale"
                    to: bgScope.hotplugPulseScale
                    duration: 240
                    easing.type: Easing.OutCubic
                }
                PauseAnimation {
                    duration: 160
                }
                NumberAnimation {
                    target: bgScope
                    property: "_pulseScale"
                    to: 1.0
                    duration: 340
                    easing.type: Easing.OutCubic
                }
                onFinished: bgScope._pulseScale = 1.0
            }

            ParallelAnimation {
                id: firstLoadEntryAnim
                NumberAnimation {
                    target: bgScope
                    property: "_firstLoadOpacity"
                    from: 0.0
                    to: 1.0
                    duration: Math.max(WallpaperConfig.transitionDuration, 240)
                    easing.type: Easing.InOutQuad
                }
                onFinished: {
                    bgScope._isFirstLoad = false
                    bgScope.zoomOutProgress = WallpaperConfig.selectorActive ? 100.0 : 0.0
                }
            }

            onCurrentPathChanged: {
                bgVariants._log("currentPath changed to: " + currentPath)
                if (currentPath === "") return

                if (ambientWallpaperPath === "" || (hotplugScale >= 0.999 && !WallpaperConfig.selectorActive)) {
                    ambientWallpaperPath = currentPath
                }

                if (_newPath === "") {
                    bgVariants._log("Initializing paths to: " + currentPath)
                    _oldPath = currentPath
                    _newPath = currentPath
                    _progress = 1.0
                    return
                }

                if (_newPath === currentPath) {
                    bgVariants._log("_newPath is already equal to currentPath, ignoring")
                    return
                }

                transitionAnimation.stop()
                transitionTimer.stop()

                // Si proviene del selector interactivo, omitir las transiciones de fade/wipe/grow/slide
                if (WallpaperConfig.applyingFromSelector) {
                    _oldPath = currentPath
                    _newPath = currentPath
                    _progress = 1.0
                    return
                }

                _oldPath = _newPath
                _newPath = currentPath
                _progress = 0.0
                bgVariants._log("Transition prepared. _oldPath: " + _oldPath + " _newPath: " + _newPath)

                if (newWp.status === Image.Ready) {
                    bgVariants._log("newWp already ready, starting transition immediately")
                    startTransition()
                } else {
                    bgVariants._log("newWp not ready yet (status: " + newWp.status + "), waiting for Image.Ready")
                }
            }

            function startTransition() {
                if (WallpaperConfig.transitionType === "simple" || WallpaperConfig.transitionDuration <= 0 || WallpaperConfig.applyingFromSelector) {
                    _progress = 1.0
                    return
                }

                if (WallpaperConfig.transitionFps === 0) {
                    transitionAnimation.duration = WallpaperConfig.transitionDuration
                    transitionAnimation.start()
                } else {
                    var fps = WallpaperConfig.transitionFps
                    var duration = WallpaperConfig.transitionDuration
                    var intervalMs = 1000.0 / fps
                    transitionTimer.interval = Math.max(4, Math.round(intervalMs))
                    transitionTimer.stepSize = transitionTimer.interval / duration
                    transitionTimer.start()
                }
            }

            NumberAnimation {
                id: transitionAnimation
                target: bgScope
                property: "_progress"
                from: 0.0
                to: 1.0
                easing.type: Easing.InOutQuad
            }

            Timer {
                id: transitionTimer
                property real stepSize: 0.02
                repeat: true
                onTriggered: {
                    var next = bgScope._progress + stepSize
                    if (next >= 1.0) {
                        bgScope._progress = 1.0
                        stop()
                    } else {
                        bgScope._progress = next
                    }
                }
            }

            // ── Component: WallpaperImage ──────────────────────────────────────────
            component WallpaperImage: Image {
                id: img
                property real workspaceFrac: 0
                property bool isSlide: false

                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                cache: false
                mipmap: false

                opacity: 1
                Behavior on opacity {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 200; easing.type: Easing.InOutQuad }
                }

                readonly property real _imgW: implicitWidth > 0 ? implicitWidth : _screenW
                readonly property real _imgH: implicitHeight > 0 ? implicitHeight : _screenH

                readonly property real _screenW: bgScope.modelData ? bgScope.modelData.width : 1920
                readonly property real _screenH: bgScope.modelData ? bgScope.modelData.height : 1080

                // Headroom constante de 1.35x para que sourceSize nunca cambie al alternar parallax
                // y evitar que Qt destruya/recargue la textura causando un flash negro.
                readonly property real _headroom: 1.35
                readonly property real _targetW: Math.ceil(_screenW * _headroom)
                readonly property real _targetH: Math.ceil(_screenH * _headroom)
                readonly property real _imgAspect: (_imgW > 0 && _imgH > 0) ? (_imgW / _imgH) : (_screenW / Math.max(1, _screenH))
                readonly property real _screenAspect: _screenW / Math.max(1, _screenH)

                readonly property real _minScale: {
                    if (_imgW <= 0 || _imgH <= 0) return 1
                    return Math.max(_screenW / _imgW, _screenH / _imgH)
                }

                // Factor de zoom dinámico derivado continuamente de animParallaxProgress (0.0 a 1.0)
                readonly property real _baseZoomMul: (bgScope.zoomPercent / 100.0)
                readonly property real _parallaxZoomFactor: 1.0 + (_baseZoomMul * 1.1 - 1.0) * bgScope.animParallaxProgress

                sourceSize: (_imgAspect < _screenAspect)
                    ? Qt.size(_targetW, Math.ceil(_targetW / Math.max(0.01, _imgAspect)))
                    : Qt.size(Math.ceil(_targetH * _imgAspect), _targetH)

                readonly property real _baseW: _imgW > 0 ? Math.ceil(_imgW * _minScale) : _screenW
                readonly property real _baseH: _imgH > 0 ? Math.ceil(_imgH * _minScale) : _screenH

                width:  _baseW
                height: _baseH

                scale: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? _parallaxZoomFactor : 1.0
                transformOrigin: Item.Center

                property bool useVertical: {
                    if (WallpaperConfig.autoVertical && _imgW > 0 && _imgH > _imgW) {
                        return true
                    }
                    return WallpaperConfig.direction === "vertical"
                }

                readonly property real _renderedW: _baseW * _parallaxZoomFactor
                readonly property real _renderedH: _baseH * _parallaxZoomFactor

                readonly property real _totalPxX: Math.max(0, _renderedW - _screenW)
                readonly property real _totalPxY: Math.max(0, _renderedH - _screenH)

                readonly property real _centerX: -(_baseW - _screenW) / 2
                readonly property real _centerY: -(_baseH - _screenH) / 2

                readonly property real _effectiveFrac: {
                    var sign = WallpaperConfig.reverseDirection ? 1 : -1
                    return sign * bgScope.animWorkspaceFrac * bgScope.animParallaxProgress
                }

                readonly property real targetX: _centerX + (useVertical ? 0 : (_effectiveFrac * _totalPxX)) - (isSlide ? 0 : (parent ? parent.x : 0))
                readonly property real targetY: _centerY + (!useVertical ? 0 : (_effectiveFrac * _totalPxY)) - (isSlide ? 0 : (parent ? parent.y : 0))

                x: targetX
                y: targetY
            }

            // ── Panel: capa WlrLayer.Bottom ────────────────────────────────────────
            PanelWindow {
                id: bgWindow
                screen: bgScope.modelData
                WlrLayershell.layer: WlrLayer.Bottom
                WlrLayershell.namespace: "qs-wallpaper-bg"
                WlrLayershell.exclusiveZone: -1
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                visible: true
                anchors { top: true; bottom: true; left: true; right: true }

                // ── CAPA 0: Fondo Duplicado con Blur Ambiental (Optimizado 0.25x) ──
                Item {
                    id: ambientBlurLayer
                    anchors.fill: parent
                    visible: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    opacity: (bgScope.isHotplugAnimating || bgScope.isZoomedOrZooming) ? 1.0 : 0.0
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.surface
                    }

                    Item {
                        id: blurContainer
                        width: Math.max(1, Math.round(parent.width * 0.25))
                        height: Math.max(1, Math.round(parent.height * 0.25))
                        scale: 4.0
                        transformOrigin: Item.TopLeft

                        Image {
                            id: ambientBlurImg
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            source: bgScope.ambientWallpaperPath
                            asynchronous: true
                            smooth: true
                            mipmap: false
                            cache: true
                            sourceSize: Qt.size(Math.max(1, parent.width), Math.max(1, parent.height))
                            visible: status === Image.Ready

                            layer.enabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                            layer.smooth: true
                            layer.effect: MultiEffect {
                                blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                                blur: 1.0
                                blurMax: Math.max(8, Math.round(HyprlandConfig.quickshellBlurMax * 0.35))
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, 0.40)
                    }
                }

                // ── CAPA 1: Contenedor 3D Interactivo y Lienzo Frontal ─────────
                Item {
                    id: preview3dContainer
                    x: bgScope.clipperX
                    y: bgScope.clipperY
                    width: bgScope.clipperWidth
                    height: bgScope.clipperHeight
                    transformOrigin: Item.Center

                    transform: [
                        Scale {
                            origin.x: preview3dContainer.width / 2
                            origin.y: preview3dContainer.height / 2
                            xScale: bgScope.tiltScale
                            yScale: bgScope.tiltScale
                        },
                        Rotation {
                            origin.x: preview3dContainer.width / 2
                            origin.y: preview3dContainer.height / 2
                            axis { x: 1; y: 0; z: 0 }
                            angle: bgScope.tiltAngleX
                        },
                        Rotation {
                            origin.x: preview3dContainer.width / 2
                            origin.y: preview3dContainer.height / 2
                            axis { x: 0; y: 1; z: 0 }
                            angle: bgScope.tiltAngleY
                        }
                    ]

                    ClippingRectangle {
                        id: bgClipper
                        anchors.fill: parent
                        color: Theme.color0
                        clip: true
                        radius: bgScope.currentRounding
                        opacity: bgScope._isFirstLoad ? bgScope._firstLoadOpacity : 1.0
                        scale: hotplugPulseAnim.running ? bgScope._pulseScale : 1.0
                        transformOrigin: Item.Center

                        Rectangle {
                            id: cardBorder
                        anchors.fill: parent
                        color: "transparent"
                        radius: bgClipper.radius
                        border.width: 1.5
                        border.color: Qt.rgba(Theme.color9.r, Theme.color9.g, Theme.color9.b, 0.45)
                        opacity: (bgScope.hotplugScale < 0.999 || bgScope.aspectMorphProgress > 0.01) ? 1.0 : 0.0
                        visible: opacity > 0.0
                        z: 99
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
                        }
                    }

                    // ── OLD WALLPAPER LAYER ────────────────────────────────────────
                    Item {
                        id: oldWrapper
                        anchors.fill: parent
                        visible: bgScope._progress < 1.0 && !WallpaperConfig.applyingFromSelector
                        clip: true

                        x: {
                            if (bgScope._progress === 1.0) return 0
                            var type = WallpaperConfig.transitionType
                            if (type === "slide_left")  return -bgScope._progress * parent.width
                            if (type === "slide_right") return bgScope._progress * parent.width
                            return 0
                        }
                        y: {
                            if (bgScope._progress === 1.0) return 0
                            var type = WallpaperConfig.transitionType
                            if (type === "slide_up")    return -bgScope._progress * parent.height
                            if (type === "slide_down")  return bgScope._progress * parent.height
                            return 0
                        }

                        opacity: {
                            var type = WallpaperConfig.transitionType
                            if (type === "fade") return 1.0 - bgScope._progress
                            return 1.0
                        }

                        WallpaperImage {
                            id: oldWp
                            source: (bgScope._progress < 1.0 && !WallpaperConfig.applyingFromSelector) ? bgScope._oldPath : ""
                            workspaceFrac: bgScope.workspaceFrac
                            isSlide: WallpaperConfig.transitionType.startsWith("slide_")
                        }
                    }

                    // ── NEW WALLPAPER LAYER ────────────────────────────────────────
                    Item {
                        id: newWrapper
                        width: bgScope._sw
                        height: bgScope._sh
                        anchors.centerIn: parent
                        scale: bgScope.hotplugScale
                        transformOrigin: Item.Center

                        clip: {
                            if (WallpaperConfig.applyingFromSelector) return false
                            var type = WallpaperConfig.transitionType
                            return type.startsWith("wipe_") || type === "grow" || type.startsWith("slide_")
                        }

                        opacity: {
                            if (WallpaperConfig.applyingFromSelector) return 1.0
                            var type = WallpaperConfig.transitionType
                            if (type === "fade") return bgScope._progress
                            return 1.0
                        }

                        Rectangle {
                            id: newContainerMask
                            width: newContainer.width
                            height: newContainer.height
                            radius: newContainer.radius
                            color: "black"
                            visible: false
                            layer.enabled: newContainer.layer.enabled
                        }

                        Rectangle {
                            id: newContainer
                            color: "transparent"
                            clip: WallpaperConfig.transitionType !== "grow"

                            layer.enabled: (WallpaperConfig.transitionType === "grow") && (bgScope._progress < 1.0) && !WallpaperConfig.applyingFromSelector
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: newContainerMask
                            }

                            anchors.fill: {
                                if (WallpaperConfig.applyingFromSelector) return parent
                                var type = WallpaperConfig.transitionType
                                if (type === "grow" || type.startsWith("slide_") || type.startsWith("wipe_")) {
                                    return undefined
                                }
                                return parent
                            }

                            anchors.centerIn: {
                                return (!WallpaperConfig.applyingFromSelector && WallpaperConfig.transitionType === "grow") ? parent : undefined
                            }

                            readonly property real maxDiagonal: Math.sqrt(parent.width * parent.width + parent.height * parent.height)

                            x: {
                                if (WallpaperConfig.applyingFromSelector) return 0
                                var type = WallpaperConfig.transitionType
                                if (type === "slide_left")  return (1.0 - bgScope._progress) * parent.width
                                if (type === "slide_right") return -(1.0 - bgScope._progress) * parent.width
                                if (type === "wipe_left")   return parent.width - width
                                return 0
                            }

                            y: {
                                if (WallpaperConfig.applyingFromSelector) return 0
                                var type = WallpaperConfig.transitionType
                                if (type === "slide_up")    return (1.0 - bgScope._progress) * parent.height
                                if (type === "slide_down")  return -(1.0 - bgScope._progress) * parent.height
                                if (type === "wipe_up")     return parent.height - height
                                return 0
                            }

                            width: {
                                if (WallpaperConfig.applyingFromSelector) return parent.width
                                var type = WallpaperConfig.transitionType
                                if (type === "grow") return bgScope._progress * maxDiagonal
                                if (type === "wipe_left")  return bgScope._progress * parent.width
                                if (type === "wipe_right") return bgScope._progress * parent.width
                                return parent.width
                            }

                            height: {
                                if (WallpaperConfig.applyingFromSelector) return parent.height
                                var type = WallpaperConfig.transitionType
                                if (type === "grow") return bgScope._progress * maxDiagonal
                                if (type === "wipe_up")   return bgScope._progress * parent.height
                                if (type === "wipe_down") return bgScope._progress * parent.height
                                return parent.height
                            }

                            radius: (!WallpaperConfig.applyingFromSelector && WallpaperConfig.transitionType === "grow") ? width / 2 : 0

                            WallpaperImage {
                                id: newWp
                                source: GamemodeService.gamemodeActive ? "" : bgScope._newPath
                                workspaceFrac: bgScope.workspaceFrac
                                isSlide: !WallpaperConfig.applyingFromSelector && WallpaperConfig.transitionType.startsWith("slide_")
                                visible: status === Image.Ready

                                onUseVerticalChanged: {
                                    if (status === Image.Ready && bgScope._isPrimary) {
                                        WallpaperConfig.effectiveAxis = useVertical ? "vertical" : "horizontal"
                                    }
                                }

                                onStatusChanged: {
                                    bgVariants._log("newWp status changed to: " + status + " for source: " + source)
                                    if (status === Image.Ready) {
                                        if (bgScope._isFirstLoad) {
                                            bgVariants._log("First load: starting entry animation")
                                            firstLoadEntryAnim.start()
                                        } else if (WallpaperConfig.applyingFromSelector) {
                                            bgVariants._log("Wallpaper applied from selector, finishing session")
                                            WallpaperConfig.finishSelectorSession()
                                        } else if (bgScope._progress === 0.0) {
                                            bgVariants._log("Image ready. Starting transition animation.")
                                            bgScope.startTransition()
                                        }

                                        if (bgScope._isPrimary) {
                                            WallpaperConfig.effectiveAxis = useVertical ? "vertical" : "horizontal"
                                        }
                                        if (bgScope._pendingZoom) {
                                            bgScope._pendingZoom = false
                                            bgScope._startManualZoomOut()
                                        }
                                        if (bgScope._pendingPulse) {
                                            bgScope._pendingPulse = false
                                            hotplugPulseAnim.restart()
                                        }
                                    } else if (status === Image.Error) {
                                        console.warn("[Background] ERROR: failed to load image:", source)
                                        if (WallpaperConfig.applyingFromSelector) {
                                            WallpaperConfig.finishSelectorSession()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── PREVIEW EN VIVO EXCLUSIVA DEL MONITOR ENFOCADO ─────────────
                    Item {
                        id: livePreviewLayer
                        anchors.fill: parent
                        visible: bgScope.isSelectorFocusedScreen && WallpaperConfig.previewPath !== ""
                        opacity: visible ? 1.0 : 0.0
                        z: 20

                        Behavior on opacity {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }

                        onVisibleChanged: {
                            if (!visible) {
                                previewResetTimer.restart()
                            }
                        }

                        Timer {
                            id: previewResetTimer
                            interval: 220
                            repeat: false
                            onTriggered: {
                                if (!livePreviewLayer.visible) {
                                    previewImgA.opacity = 0.0
                                    previewImgB.opacity = 0.0
                                    previewImgA.source = ""
                                    previewImgB.source = ""
                                    livePreviewLayer._slotAVisible = false
                                }
                            }
                        }

                        // Capa sólida de fallback: bloquea el sangrado del fondo de escritorio actual
                        // y proporciona soporte para imágenes con transparencia en la preview.
                        Rectangle {
                            id: previewBgFallback
                            anchors.fill: parent
                            color: Theme.color0
                            z: 0
                            visible: WallpaperConfig.isTransparentFormat(WallpaperConfig.previewPath)
                            opacity: visible ? Math.min(1.0, previewImgA.opacity + previewImgB.opacity) : 0.0
                        }

                        function _cleanFilePath(p) {
                            if (!p) return ""
                            var s = p.toString().trim()
                            while (s.startsWith("file://")) s = s.substring(7)
                            return s
                        }

                        property bool _slotAVisible: false
                        readonly property string _targetUrl: (bgScope.isSelectorFocusedScreen && WallpaperConfig.previewPath !== "")
                            ? ("file://" + WallpaperConfig.previewPath)
                            : ""

                        on_TargetUrlChanged: {
                            if (_targetUrl === "") {
                                previewImgA.opacity = 0.0
                                previewImgB.opacity = 0.0
                                previewResetTimer.restart()
                                return
                            }
                            previewResetTimer.stop()

                            var targetClean = _cleanFilePath(_targetUrl)
                            var currentClean = _cleanFilePath(bgScope.currentPath)

                            if (!_slotAVisible && previewImgB.opacity === 0.0) {
                                // Carga inicial: si la ruta de preview coincide con el wallpaper actual,
                                // newWrapper ya lo renderiza directamente, evitando parpadeos en zoomout.
                                if (!bgScope.isOriginalAspectActive && targetClean !== "" && targetClean === currentClean) {
                                    return
                                }
                                if (previewImgA.source.toString() === _targetUrl && previewImgA.status === Image.Ready) {
                                    previewImgA.opacity = 1.0
                                    _slotAVisible = true
                                } else {
                                    previewImgA.source = _targetUrl
                                }
                            } else if (_slotAVisible) {
                                // Slot A visible: cargar en slot B manteniendo slot A visible al 100%
                                if (previewImgA.source.toString() === _targetUrl) {
                                    return
                                }
                                if (previewImgB.source.toString() === _targetUrl && previewImgB.status === Image.Ready) {
                                    previewImgB.opacity = 1.0
                                    previewImgA.opacity = 0.0
                                    _slotAVisible = false
                                } else {
                                    previewImgB.source = _targetUrl
                                }
                            } else {
                                // Slot B visible: cargar en slot A manteniendo slot B visible al 100%
                                if (previewImgB.source.toString() === _targetUrl) {
                                    return
                                }
                                if (previewImgA.source.toString() === _targetUrl && previewImgA.status === Image.Ready) {
                                    previewImgA.opacity = 1.0
                                    previewImgB.opacity = 0.0
                                    _slotAVisible = true
                                } else {
                                    previewImgA.source = _targetUrl
                                }
                            }
                        }

                        Connections {
                            target: bgScope
                            function onIsOriginalAspectActiveChanged() {
                                if (bgScope.isOriginalAspectActive && livePreviewLayer._targetUrl !== "") {
                                    if (previewImgA.opacity === 0.0 && previewImgB.opacity === 0.0) {
                                        if (previewImgA.source.toString() === livePreviewLayer._targetUrl && previewImgA.status === Image.Ready) {
                                            previewImgA.opacity = 1.0
                                            livePreviewLayer._slotAVisible = true
                                        } else {
                                            previewImgA.source = livePreviewLayer._targetUrl
                                        }
                                    }
                                }
                            }
                        }

                        Image {
                            id: previewImgA
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                            mipmap: false
                            z: 1
                            sourceSize: Qt.size(bgScope._maxDisplayDim, bgScope._maxDisplayDim)
                            opacity: 0.0
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                            }
                            onStatusChanged: {
                                if (status === Image.Ready) {
                                    if (source.toString() === livePreviewLayer._targetUrl) {
                                        previewImgA.opacity = 1.0
                                        previewImgB.opacity = 0.0
                                        livePreviewLayer._slotAVisible = true
                                    }
                                }
                            }
                        }

                        Image {
                            id: previewImgB
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                            mipmap: false
                            z: 1
                            sourceSize: Qt.size(bgScope._maxDisplayDim, bgScope._maxDisplayDim)
                            opacity: 0.0
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                            }
                            onStatusChanged: {
                                if (status === Image.Ready) {
                                    if (source.toString() === livePreviewLayer._targetUrl) {
                                        previewImgB.opacity = 1.0
                                        previewImgA.opacity = 0.0
                                        livePreviewLayer._slotAVisible = false
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

            FileView {
                id: monitorCacheFile
                path: bgScope._monitorCachePath
                preload: true
                watchChanges: true
                printErrors: false
                onLoaded: bgScope._checkPathUpdate()
                onFileChanged: {
                    reload()
                    bgScope._checkPathUpdate()
                }
            }

            FileView {
                id: cacheFile
                path: bgScope._cachePath
                preload: true
                watchChanges: true
                printErrors: false
                onLoaded: bgScope._checkPathUpdate()
                onFileChanged: {
                    reload()
                    bgScope._checkPathUpdate()
                }
            }

            FileView {
                id: typeFile
                path: bgScope._typePath
                preload: true
                watchChanges: true
                printErrors: false
                onLoaded: bgScope._checkPathUpdate()
                onFileChanged: {
                    reload()
                    bgScope._checkPathUpdate()
                }
            }
        }
    }
}
