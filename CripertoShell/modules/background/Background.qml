// Capa de wallpaper del shell con parallax, zoom hotplug y selector interactivo.

import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import CripertoShell 1.0

Scope {
    id: bgRoot

    property bool _ready: false
    readonly property real zoomOutScale: 0.85
    signal pulseRequested()

    // IPC: Control y testing de Wallpaper y Selector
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

        function pauseVideo(): string {
            WallpaperConfig.videoManualPaused = true
            return "paused"
        }

        function resumeVideo(): string {
            WallpaperConfig.videoManualPaused = false
            return "playing"
        }

        function toggleVideoPause(): string {
            WallpaperConfig.toggleVideoPause()
            return WallpaperConfig.videoManualPaused ? "paused" : "playing"
        }

        function videoStatus(): string {
            var screens = []
            var inst = bgVariants.instances || []
            for (var i = 0; i < inst.length; i++) {
                var sc = inst[i]
                if (!sc) continue
                var wp = sc.activeWp
                var prevItem = sc._slotItemFor(sc._inactiveSlot)
                var prevWp = prevItem ? prevItem.imageItem : null
                screens.push({
                    screen: sc.screenName,
                    path: WallpaperConfig.cleanPath(sc.currentPath),
                    activeSlot: sc._activeSlot,
                    promotedSlot: sc._promotedPreviewSlot,
                    isVideo: WallpaperConfig.isVideoFile(sc.currentPath),
                    paused: sc.isVideoPaused,
                    lockVideoActive: sc._pausedByLock,
                    fullscreen: sc._isMonFullscreen,
                    positionMs: wp && wp.currentPositionMs !== undefined ? Math.round(wp.currentPositionMs) : 0,
                    previewVideo: sc._previewVideoPath,
                    previewReady: !!(prevWp && prevWp.videoFrameReady),
                    previewPositionMs: (sc.isPreviewingOtherVideo && prevWp && prevWp.currentPositionMs !== undefined) ? Math.round(prevWp.currentPositionMs) : 0,
                    reasons: {
                        disabled: !WallpaperConfig.videoEnabled,
                        manual: WallpaperConfig.videoManualPaused,
                        gamemode: GamemodeService.gamemodeActive,
                        dpms: PowerManagementService._dpmsOff,
                        lock: sc._pausedByLock,
                        fs: sc._pausedByFullscreen,
                        battery: sc._pausedByBattery,
                        selector: sc._pausedBySelector
                    }
                })
            }
            return JSON.stringify({
                enabled: WallpaperConfig.videoEnabled,
                manualPaused: WallpaperConfig.videoManualPaused,
                optimizeMode: WallpaperConfig.videoOptimizeMode,
                fullscreenScope: WallpaperConfig.videoFullscreenScope,
                lockscreenVideoMode: LockscreenConfig.lockscreenVideoMode,
                screens: screens
            })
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
        function pauseVideo(): string { return wallpaperIpc.pauseVideo() }
        function resumeVideo(): string { return wallpaperIpc.resumeVideo() }
        function toggleVideoPause(): string { return wallpaperIpc.toggleVideoPause() }
        function videoStatus(): string { return wallpaperIpc.videoStatus() }
    }

    // LazyLoader del Selector Flotante (descarga completa de memoria al cerrar)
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
            readonly property bool isParallaxEnabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && WallpaperConfig.isParallaxEnabledFor(screenName) && !isZoomedOrZooming
            readonly property bool isParallaxActive: isParallaxEnabled
            readonly property int zoomPercent: WallpaperConfig.getZoomForMonitor(screenName)

            property string _previewVideoPath: ""
            property string _promotedPreviewSlot: ""
            readonly property string _inactiveSlot: (_activeSlot === "A") ? "B" : "A"
            readonly property bool _previewMatchesActive: isSelectorFocusedScreen
                && WallpaperConfig.previewPath !== ""
                && WallpaperConfig.cleanPath(WallpaperConfig.previewPath) === WallpaperConfig.cleanPath(bgScope.currentPath)
            readonly property bool isPreviewingOtherVideo: (isSelectorFocusedScreen || _promotedPreviewSlot !== "")
                && !bgScope._transitioning
                && _previewVideoPath !== ""
                && _previewVideoPath !== WallpaperConfig.cleanPath(bgScope.currentPath)
                && WallpaperConfig.isVideoFile(_previewVideoPath)
            readonly property bool _previewSlotHasVideoFrame: {
                if (!bgScope.isPreviewingOtherVideo) return false
                if (bgScope._promotedPreviewSlot === "" && bgScope._previewVideoPath !== WallpaperConfig.cleanPath(WallpaperConfig.previewPath || "")) return false
                var slotIt = bgScope._slotItemFor(bgScope._inactiveSlot)
                return !!(slotIt && slotIt.imageItem && WallpaperConfig.cleanPath(slotIt.imageSource) === bgScope._previewVideoPath && slotIt.imageItem.videoFrameReady)
            }
            readonly property bool _hidePreviewPoster: (bgScope._previewMatchesActive && bgScope.activeWp && bgScope.activeWp.isVideo && bgScope.activeWp.videoFrameReady)
                || bgScope._previewSlotHasVideoFrame
                || (bgScope._promotedPreviewSlot !== "" && bgScope.isPreviewingOtherVideo)

            readonly property bool _isMonFullscreen: {
                var _t = _wsTrigger
                var mon = bgScope._monitor
                return !!(mon && mon.activeWorkspace && mon.activeWorkspace.hasFullscreen)
            }
            readonly property bool _pausedByFullscreen: WallpaperConfig.videoPauseOnFullscreen && (
                WallpaperConfig.videoFullscreenScope === "any"
                    ? PowerManagementService.hasFullscreen
                    : bgScope._isMonFullscreen
            )
            readonly property bool _pausedByBattery: WallpaperConfig.videoPauseOnBattery && BatteryState.hasBattery && BatteryState.state === 2
            readonly property bool _pausedByLock: !!WallpaperConfig._lockVideoReadyScreens[bgScope.screenName]
            readonly property bool _pausedBySelector: WallpaperConfig.selectorActive && !bgScope.isSelectorFocusedScreen
            readonly property bool _previewPaused: !WallpaperConfig.videoEnabled
                || WallpaperConfig.videoManualPaused
                || GamemodeService.gamemodeActive
                || PowerManagementService._dpmsOff
                || bgScope._pausedByLock
                || bgScope._pausedByBattery
            readonly property bool isVideoPaused: !WallpaperConfig.videoEnabled
                || WallpaperConfig.videoManualPaused
                || GamemodeService.gamemodeActive
                || PowerManagementService._dpmsOff
                || bgScope._pausedByLock
                || bgScope._pausedByFullscreen
                || bgScope._pausedByBattery
                || bgScope._pausedBySelector

            Timer {
                id: previewVideoDebounceTimer
                interval: 160
                repeat: false
                onTriggered: {
                    if (!WallpaperConfig.selectorActive || !bgScope.isSelectorFocusedScreen || bgScope._transitioning) return
                    var raw = WallpaperConfig.previewPath || ""
                    var clean = WallpaperConfig.cleanPath(raw)
                    var curClean = WallpaperConfig.cleanPath(bgScope.currentPath)
                    if (clean !== "" && clean !== curClean && WallpaperConfig.isVideoFile(clean) && WallpaperConfig.videoEnabled) {
                        bgScope._previewVideoPath = clean
                        if (bgScope._slotPath(bgScope._inactiveSlot) !== ("file://" + clean)) {
                            bgScope._setSlotPath(bgScope._inactiveSlot, "file://" + clean)
                        }
                    } else {
                        bgScope._clearPreviewVideo()
                    }
                }
            }

            function _clearPreviewVideo() {
                previewVideoDebounceTimer.stop()
                if (bgScope._promotedPreviewSlot !== "") return
                if (bgScope._previewVideoPath !== "") {
                    bgScope._previewVideoPath = ""
                }
                if (!bgScope._transitioning && bgScope._stagedSlot === "" && bgScope._slotPath(bgScope._inactiveSlot) !== "") {
                    bgScope._setSlotPath(bgScope._inactiveSlot, "")
                }
            }

            function _syncPreviewVideo() {
                if (!WallpaperConfig.selectorActive || !bgScope.isSelectorFocusedScreen) {
                    if (bgScope._promotedPreviewSlot === "") {
                        bgScope._clearPreviewVideo()
                    }
                    return
                }
                if (bgScope._promotedPreviewSlot !== "") return
                var clean = WallpaperConfig.cleanPath(WallpaperConfig.previewPath || "")
                var curClean = WallpaperConfig.cleanPath(bgScope.currentPath)
                if (clean === "" || clean === curClean || !WallpaperConfig.isVideoFile(clean) || !WallpaperConfig.videoEnabled) {
                    bgScope._clearPreviewVideo()
                    return
                }
                if (bgScope._previewVideoPath === clean) return
                bgScope._clearPreviewVideo()
                previewVideoDebounceTimer.restart()
            }

            property real animParallaxProgress: isParallaxActive ? 1.0 : 0.0
            Behavior on animParallaxProgress {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
            }

            property real animWorkspaceFrac: workspaceFrac
            Behavior on animWorkspaceFrac {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
            }

            readonly property string _cachePath:
                Quickshell.env("HOME") + "/.cache/qs-wallpaper/current"

            readonly property string _monitorCachePath:
                (screenName !== "") ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + screenName) : _cachePath

            readonly property string _vaultDir:
                (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/cripertoshell/wallpapers"

            readonly property string _vaultFallbackFile:
                _vaultDir + "/fallback_" + (screenName !== "" ? screenName : "global")

            property string vaultFallbackPath: ""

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
                var p = ""
                try { p = monitorCacheFile.text().trim() } catch (e) {}
                if (!p && sName !== "") {
                    p = WallpaperConfig.getWallpaperForMonitor(sName) || ""
                    if (p !== "" && _monitorCachePath !== _cachePath) {
                        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"", "sh", _monitorCachePath, p])
                    }
                }
                if (!p && (_isPrimary || _monitorCachePath === _cachePath)) {
                    try { p = cacheFile.text().trim() } catch (e) {}
                }
                if (!p) {
                    var shellDir = (Quickshell.shellDir ? Quickshell.shellDir.toString() : "").replace(/^file:\/\//, "").replace(/\/+$/, "")
                    if (shellDir !== "") {
                        p = shellDir + "/assets/default-wallpaper.jpg"
                    }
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
            property string _activeSlot: "A"
            property string _slotAPath: ""
            property string _slotBPath: ""
            property string _stagedSlot: ""
            property string _activeTransitionType: "fade"
            property bool _transitioning: false
            property real _progress: 1.0
            property bool _isFirstLoad: true
            property bool _firstLoadAnimStarted: false
            property real _firstLoadOpacity: 0.0
            readonly property var activeWp: {
                var sItem = _slotItemFor(_activeSlot)
                return sItem ? sItem.imageItem : null
            }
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
                    if (bgScope.isPreviewingOtherVideo) {
                        var pvW = bgScope._slotItemFor(bgScope._inactiveSlot)
                        if (pvW && pvW.imageItem && pvW.imageItem.implicitWidth > 0) return pvW.imageItem.implicitWidth;
                    }
                    if (livePreviewLayer._slotAVisible && previewImgA.implicitWidth > 0) return previewImgA.implicitWidth;
                    if (!livePreviewLayer._slotAVisible && previewImgB.implicitWidth > 0) return previewImgB.implicitWidth;
                }
                if (bgScope.activeWp && bgScope.activeWp.implicitWidth > 0) return bgScope.activeWp.implicitWidth;
                return modelData ? modelData.width : 1920;
            }
            readonly property real activeImageH: {
                if (isSelectorFocusedScreen) {
                    if (bgScope.isPreviewingOtherVideo) {
                        var pvH = bgScope._slotItemFor(bgScope._inactiveSlot)
                        if (pvH && pvH.imageItem && pvH.imageItem.implicitHeight > 0) return pvH.imageItem.implicitHeight;
                    }
                    if (livePreviewLayer._slotAVisible && previewImgA.implicitHeight > 0) return previewImgA.implicitHeight;
                    if (!livePreviewLayer._slotAVisible && previewImgB.implicitHeight > 0) return previewImgB.implicitHeight;
                }
                if (bgScope.activeWp && bgScope.activeWp.implicitHeight > 0) return bgScope.activeWp.implicitHeight;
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

            // 3D Tilt Hover Effect para la preview original (estilo Spotify)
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
                    if (_slotAPath === "" && _slotBPath === "") {
                        _activeSlot = "A"
                        _slotAPath = p
                        _slotBPath = ""
                        _stagedSlot = ""
                        _transitioning = false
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
                    if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) return
                    if (bgScope.activeWp && bgScope.activeWp.status === Image.Ready) {
                        hotplugPulseAnim.restart()
                    } else {
                        bgScope._pendingPulse = true
                    }
                }
            }

            Connections {
                target: GamemodeService
                function onGamemodeActiveChanged() {
                    if (GamemodeService.gamemodeActive) {
                        bgScope._pendingPulse = false
                        if (hotplugPulseAnim.running) {
                            hotplugPulseAnim.stop()
                            bgScope._pulseScale = 1.0
                        }
                        if (firstLoadEntryAnim.running) {
                            firstLoadEntryAnim.stop()
                            bgScope._firstLoadOpacity = 1.0
                            bgScope._isFirstLoad = false
                            bgScope.zoomOutProgress = WallpaperConfig.selectorActive ? 100.0 : 0.0
                        }
                        if (bgScope._transitioning && bgScope._stagedSlot !== "") {
                            transitionAnimation.stop()
                            transitionTimer.stop()
                            bgScope._commitTransition(bgScope._stagedSlot)
                        }
                    }
                }
            }

            Connections {
                target: WallpaperConfig
                function onSelectorActiveChanged() {
                    if (hotplugPulseAnim.running) hotplugPulseAnim.stop()
                    bgScope._pendingZoom = false
                    bgScope.zoomOutProgress = WallpaperConfig.selectorActive ? 100.0 : 0.0
                    if (WallpaperConfig.selectorActive) {
                        bgScope._syncPreviewVideo()
                    } else {
                        previewVideoDebounceTimer.stop()
                        if (bgScope._promotedPreviewSlot !== "") {
                            var promPath = bgScope._slotPath(bgScope._promotedPreviewSlot)
                            if (promPath === bgScope.currentPath) {
                                bgScope._commitTransition(bgScope._promotedPreviewSlot)
                            } else {
                                bgScope._promotedPreviewSlot = ""
                                bgScope._clearPreviewVideo()
                            }
                        } else {
                            bgScope._clearPreviewVideo()
                        }
                    }
                }

                function onPreviewPathChanged() {
                    bgScope._syncPreviewVideo()
                }

                function onSelectorApplyRequested(monName, targetPath) {
                    if (monName !== "" && monName !== bgScope.screenName) return
                    previewVideoDebounceTimer.stop()
                    var clean = WallpaperConfig.cleanPath(targetPath)
                    var curClean = WallpaperConfig.cleanPath(bgScope.currentPath)
                    if (clean !== "" && clean !== curClean && WallpaperConfig.isVideoFile(clean) && WallpaperConfig.videoEnabled) {
                        bgScope._previewVideoPath = clean
                        bgScope._promotedPreviewSlot = bgScope._inactiveSlot
                        if (bgScope._slotPath(bgScope._inactiveSlot) !== ("file://" + clean)) {
                            bgScope._setSlotPath(bgScope._inactiveSlot, "file://" + clean)
                        }
                    }
                }

                function onUnlockVideoResumeRequested(scName, path, posMs) {
                    if (scName !== bgScope.screenName) return
                    var wp = bgScope.activeWp
                    if (wp && WallpaperConfig.isVideoFile(bgScope.currentPath) && WallpaperConfig.cleanPath(bgScope.currentPath) === WallpaperConfig.cleanPath(path)) {
                        wp.seekAndResume(posMs)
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
                function onFullscreenChanged() {
                    bgScope._wsEventTrigger++
                }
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
                        if (bgScope.activeWp && bgScope.activeWp.status === Image.Ready) {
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

            function _slotItemFor(slotName) {
                if (typeof slotRepeater === "undefined") return null
                var idx = (slotName === "A") ? 0 : 1
                return idx < slotRepeater.count ? slotRepeater.itemAt(idx) : null
            }

            function _slotPath(slotName) {
                return slotName === "A" ? _slotAPath : _slotBPath
            }

            function _setSlotPath(slotName, path) {
                if (slotName === "A") _slotAPath = path
                else _slotBPath = path
            }

            function _handleActiveSlotReady() {
                if (bgScope._isFirstLoad && !bgScope._firstLoadAnimStarted) {
                    bgScope._firstLoadAnimStarted = true
                    if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                        bgScope._firstLoadOpacity = 1.0
                        bgScope._isFirstLoad = false
                        bgScope.zoomOutProgress = WallpaperConfig.selectorActive ? 100.0 : 0.0
                    } else {
                        bgVariants._log("First load: starting entry animation")
                        firstLoadEntryAnim.start()
                    }
                }
                if (bgScope._isPrimary && bgScope.activeWp && bgScope.activeWp.status === Image.Ready) {
                    WallpaperConfig.effectiveAxis = bgScope.activeWp.useVertical ? "vertical" : "horizontal"
                }
                if (bgScope._pendingZoom) {
                    bgScope._pendingZoom = false
                    bgScope._startManualZoomOut()
                }
                if (bgScope._pendingPulse) {
                    bgScope._pendingPulse = false
                    if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                        hotplugPulseAnim.restart()
                    }
                }
            }

            function _commitTransition(slotName) {
                transitionAnimation.stop()
                transitionTimer.stop()
                var oldSlot = (slotName === "A") ? "B" : "A"
                bgScope._progress = 1.0
                bgScope._transitioning = false
                bgScope._activeSlot = slotName
                bgScope._stagedSlot = ""
                bgScope._promotedPreviewSlot = ""
                bgScope._previewVideoPath = ""
                bgScope._setSlotPath(oldSlot, "")

                if (bgScope._isPrimary && bgScope.activeWp && bgScope.activeWp.status === Image.Ready) {
                    WallpaperConfig.effectiveAxis = bgScope.activeWp.useVertical ? "vertical" : "horizontal"
                }
                if (bgScope._pendingZoom) {
                    bgScope._pendingZoom = false
                    bgScope._startManualZoomOut()
                }
                if (bgScope._pendingPulse) {
                    bgScope._pendingPulse = false
                    if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                        hotplugPulseAnim.restart()
                    }
                }
            }

            function _onStagedImageReady(slotName) {
                if (slotName !== bgScope._stagedSlot || bgScope._transitioning) return
                var slotItem = bgScope._slotItemFor(slotName)
                var stagedImg = slotItem ? slotItem.imageItem : null
                if (!slotItem || slotItem.imageSource !== bgScope.currentPath || !stagedImg || stagedImg.status !== Image.Ready || stagedImg.source.toString() === "") return

                if (WallpaperConfig.applyingFromSelector) {
                    bgVariants._log("Wallpaper applied from selector, committing silently and finishing session")
                    bgScope._commitTransition(slotName)
                    WallpaperConfig.finishSelectorSession()
                    return
                }

                if (WallpaperConfig.transitionType === "simple" || WallpaperConfig.transitionDuration <= 0 || !Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                    bgVariants._log("Direct transition commit (simple/instant)")
                    bgScope._commitTransition(slotName)
                    return
                }

                bgVariants._log("Staged image ready. Starting transition: " + WallpaperConfig.transitionType)
                bgScope._activeTransitionType = WallpaperConfig.transitionType
                bgScope._progress = 0.0
                bgScope._transitioning = true
                bgScope.startTransition()
            }

            function _onStagedImageError(slotName, failedSource) {
                console.warn("[Background] ERROR: failed to load image:", failedSource)
                if (WallpaperConfig.applyingFromSelector) {
                    WallpaperConfig.finishSelectorSession()
                }
                if (slotName === bgScope._stagedSlot) {
                    transitionAnimation.stop()
                    transitionTimer.stop()
                    bgScope._transitioning = false
                    bgScope._progress = 1.0
                    bgScope._stagedSlot = ""
                    bgScope._setSlotPath(slotName, "")
                }
            }

            onCurrentPathChanged: {
                bgVariants._log("currentPath changed to: " + currentPath)
                if (currentPath === "") return

                if (ambientWallpaperPath === "" || (hotplugScale >= 0.999 && !WallpaperConfig.selectorActive)) {
                    ambientWallpaperPath = currentPath
                }

                if (_slotAPath === "" && _slotBPath === "") {
                    bgVariants._log("Initializing active slot A to: " + currentPath)
                    _activeSlot = "A"
                    _slotAPath = currentPath
                    _slotBPath = ""
                    _stagedSlot = ""
                    _transitioning = false
                    _progress = 1.0
                    return
                }

                if (_isFirstLoad && !_firstLoadAnimStarted) {
                    bgVariants._log("Updating initial pre-entry path to: " + currentPath)
                    _setSlotPath(_activeSlot, currentPath)
                    return
                }

                if (_transitioning) {
                    transitionAnimation.stop()
                    transitionTimer.stop()
                    if (_stagedSlot !== "" && _slotPath(_stagedSlot) !== "") {
                        _commitTransition(_stagedSlot)
                    } else {
                        _transitioning = false
                        _progress = 1.0
                    }
                }

                var activePath = _slotPath(_activeSlot)
                var otherSlot = (_activeSlot === "A") ? "B" : "A"

                if (bgScope._promotedPreviewSlot !== "" && bgScope._slotPath(bgScope._promotedPreviewSlot) === currentPath) {
                    bgVariants._log("Promoting live preview slot " + bgScope._promotedPreviewSlot + " without restarting playback")
                    bgScope._commitTransition(bgScope._promotedPreviewSlot)
                    WallpaperConfig.finishSelectorSession()
                    return
                }

                if (currentPath === activePath) {
                    if (_stagedSlot !== "") {
                        _stagedSlot = ""
                        _setSlotPath(otherSlot, "")
                        _progress = 1.0
                    }
                    if (WallpaperConfig.applyingFromSelector) {
                        WallpaperConfig.finishSelectorSession()
                    }
                    bgVariants._log("Active slot already equals currentPath, ignoring")
                    return
                }

                if (_stagedSlot === otherSlot && _slotPath(otherSlot) === currentPath) {
                    bgVariants._log("Already staging currentPath in slot " + otherSlot)
                    return
                }

                _progress = 0.0
                _transitioning = false
                _stagedSlot = otherSlot
                _setSlotPath(otherSlot, currentPath)
                bgVariants._log("Staged transition in slot " + otherSlot + " -> " + currentPath + " (keeping active slot " + _activeSlot + ")")

                var stagedItem = _slotItemFor(otherSlot)
                var stagedImg = stagedItem ? stagedItem.imageItem : null
                if (stagedItem && stagedItem.imageSource === currentPath && stagedImg && stagedImg.status === Image.Ready && stagedImg.source.toString() !== "") {
                    bgVariants._log("Staged slot already ready, starting transition immediately")
                    _onStagedImageReady(otherSlot)
                }
            }

            function startTransition() {
                if (!bgScope._transitioning || bgScope._stagedSlot === "") return
                if (WallpaperConfig.transitionFps === 0) {
                    transitionAnimation.duration = WallpaperConfig.transitionDuration
                    transitionAnimation.start()
                } else {
                    var fps = WallpaperConfig.transitionFps
                    var duration = Math.max(1, WallpaperConfig.transitionDuration)
                    var intervalMs = 1000.0 / fps
                    transitionTimer.interval = Math.max(4, Math.round(intervalMs))
                    transitionTimer.startTime = Date.now()
                    transitionTimer.durationMs = duration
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
                onFinished: {
                    if (bgScope._transitioning && bgScope._stagedSlot !== "") {
                        bgScope._commitTransition(bgScope._stagedSlot)
                    }
                }
            }

            Timer {
                id: transitionTimer
                property double startTime: 0
                property double durationMs: 250
                repeat: true
                onTriggered: {
                    if (!bgScope._transitioning || bgScope._stagedSlot === "") {
                        stop()
                        return
                    }
                    var t = Math.min(1.0, (Date.now() - startTime) / durationMs)
                    var eased = (t < 0.5) ? (2.0 * t * t) : (1.0 - Math.pow(-2.0 * t + 2.0, 2) / 2.0)
                    bgScope._progress = eased
                    if (t >= 1.0) {
                        stop()
                        bgScope._commitTransition(bgScope._stagedSlot)
                    }
                }
            }

            // Panel: capa WlrLayer.Bottom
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

                // CAPA 0: Fondo Duplicado con Blur Ambiental Bokeh
                Item {
                    id: ambientBlurLayer
                    anchors.fill: parent
                    visible: opacity > 0.01 && Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                        readonly property real blurScale: 2.5
                        width: Math.max(1, Math.ceil(parent.width / blurScale))
                        height: Math.max(1, Math.ceil(parent.height / blurScale))
                        scale: blurScale
                        transformOrigin: Item.TopLeft

                        Image {
                            id: ambientBlurImg
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            source: ambientBlurLayer.visible ? WallpaperConfig.getPosterUrl(bgScope.ambientWallpaperPath) : ""
                            asynchronous: true
                            smooth: true
                            mipmap: false
                            cache: false
                            sourceSize: Qt.size(Math.max(1, parent.width), Math.max(1, parent.height))
                            visible: status === Image.Ready

                            layer.enabled: (ambientBlurLayer.opacity > 0.01) && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                            layer.smooth: true
                            layer.effect: MultiEffect {
                                blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                                blur: 1.0
                                blurMax: HyprlandConfig.quickshellBlurMax
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, 0.45)
                    }
                }

                // CAPA 1: Contenedor 3D Interactivo y Lienzo Frontal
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

                    // Escenario doble-buffer (A/B ping-pong) para transiciones sin parpadeo
                    Item {
                        id: wpStage
                        width: bgScope._sw
                        height: bgScope._sh
                        anchors.centerIn: parent
                        scale: bgScope.hotplugScale
                        transformOrigin: Item.Center

                        Repeater {
                            id: slotRepeater
                            model: ["A", "B"]

                            delegate: Item {
                                id: slotItem
                                required property string modelData
                                readonly property string slotName: modelData
                                readonly property string imageSource: slotName === "A" ? bgScope._slotAPath : bgScope._slotBPath
                                readonly property alias imageItem: slotImg
                                readonly property bool isActiveSlot: bgScope._activeSlot === slotName
                                readonly property bool isPreviewSlot: bgScope.isPreviewingOtherVideo && (slotName === bgScope._inactiveSlot)
                                readonly property bool isPromotedSlot: (bgScope._promotedPreviewSlot !== "") && (slotName === bgScope._promotedPreviewSlot)
                                readonly property bool isIncoming: bgScope._transitioning && (bgScope._stagedSlot === slotName)
                                readonly property bool isOutgoing: bgScope._transitioning && isActiveSlot
                                readonly property bool isSettledActive: !bgScope._transitioning && isActiveSlot
                                readonly property string tType: bgScope._activeTransitionType
                                readonly property bool isCircleGrow: tType === "grow"
                                readonly property bool isCircleShrink: tType === "shrink"
                                readonly property bool isRectGrow: tType === "grow_rect"
                                readonly property bool isRectShrink: tType === "shrink_rect"
                                readonly property bool isReverseExpand: isCircleShrink || isRectShrink
                                readonly property bool isIncomingClipped: isIncoming && (isCircleGrow || isRectGrow || tType.startsWith("wipe_") || tType.startsWith("slide_"))
                                readonly property bool isOutgoingClipped: isOutgoing && (isReverseExpand || tType.startsWith("slide_"))

                                readonly property string incomingPath: bgScope._stagedSlot !== "" ? bgScope._slotPath(bgScope._stagedSlot) : ""
                                readonly property string outgoingPath: bgScope._slotPath(bgScope._activeSlot)
                                readonly property bool isIncomingTransparent: WallpaperConfig.isTransparentFormat(incomingPath)
                                readonly property bool isOutgoingTransparent: WallpaperConfig.isTransparentFormat(outgoingPath)
                                readonly property bool isFadeSwap: bgScope._transitioning && (tType === "fade") && isIncomingTransparent && !isOutgoingTransparent

                                anchors.fill: parent
                                visible: isSettledActive || isOutgoing || isIncoming || isPreviewSlot || isPromotedSlot
                                z: {
                                    if (!bgScope._transitioning) {
                                        if (isPreviewSlot || isPromotedSlot) return 3
                                        return isActiveSlot ? 1 : 0
                                    }
                                    if (isFadeSwap || isReverseExpand) return isOutgoing ? 2 : 1
                                    return isIncoming ? 2 : 1
                                }
                                scale: ((isPreviewSlot || isPromotedSlot || (isActiveSlot && bgScope._previewMatchesActive)) && bgScope.isOriginalAspectActive)
                                    ? Math.max(bgScope.clipperWidth / Math.max(1, bgScope._sw * bgScope.hotplugScale), bgScope.clipperHeight / Math.max(1, bgScope._sh * bgScope.hotplugScale))
                                    : 1.0
                                transformOrigin: Item.Center

                                x: {
                                    if (!isOutgoing) return 0
                                    if (tType === "slide_left")  return -bgScope._progress * parent.width
                                    if (tType === "slide_right") return  bgScope._progress * parent.width
                                    return 0
                                }

                                y: {
                                    if (!isOutgoing) return 0
                                    if (tType === "slide_up")    return -bgScope._progress * parent.height
                                    if (tType === "slide_down")  return  bgScope._progress * parent.height
                                    return 0
                                }

                                opacity: {
                                    if (!bgScope._transitioning || tType !== "fade") return 1.0
                                    if (isFadeSwap) return isOutgoing ? (1.0 - bgScope._progress) : 1.0
                                    if (isIncoming) return bgScope._progress
                                    if (isOutgoing && isOutgoingTransparent) return 1.0 - bgScope._progress
                                    return 1.0
                                }

                                ClippingRectangle {
                                    id: maskClip
                                    color: ((slotItem.isIncomingClipped && slotItem.isIncomingTransparent)
                                        || (slotItem.isOutgoing && slotItem.isReverseExpand && slotItem.isOutgoingTransparent)
                                        || (slotItem.isFadeSwap && slotItem.isIncoming))
                                        ? Theme.color0
                                        : "transparent"
                                    antialiasing: (slotItem.isIncoming && slotItem.isCircleGrow) || (slotItem.isOutgoing && slotItem.isCircleShrink)
                                    clip: slotItem.isIncomingClipped || slotItem.isOutgoingClipped

                                    readonly property real maxDiagonal: Math.ceil(Math.sqrt(parent.width * parent.width + parent.height * parent.height)) + 4

                                    x: {
                                        if (slotItem.isIncoming) {
                                            if (slotItem.isCircleGrow || slotItem.isRectGrow) return (parent.width - width) / 2
                                            if (slotItem.tType === "slide_left")  return (1.0 - bgScope._progress) * parent.width
                                            if (slotItem.tType === "slide_right") return -(1.0 - bgScope._progress) * parent.width
                                            if (slotItem.tType === "wipe_left")   return parent.width - width
                                            return 0
                                        }
                                        if (slotItem.isOutgoing && slotItem.isReverseExpand) {
                                            return (parent.width - width) / 2
                                        }
                                        return 0
                                    }

                                    y: {
                                        if (slotItem.isIncoming) {
                                            if (slotItem.isCircleGrow || slotItem.isRectGrow) return (parent.height - height) / 2
                                            if (slotItem.tType === "slide_up")   return (1.0 - bgScope._progress) * parent.height
                                            if (slotItem.tType === "slide_down") return -(1.0 - bgScope._progress) * parent.height
                                            if (slotItem.tType === "wipe_up")    return parent.height - height
                                            return 0
                                        }
                                        if (slotItem.isOutgoing && slotItem.isReverseExpand) {
                                            return (parent.height - height) / 2
                                        }
                                        return 0
                                    }

                                    width: {
                                        if (slotItem.isIncoming) {
                                            if (slotItem.isCircleGrow) return bgScope._progress * maxDiagonal
                                            if (slotItem.isRectGrow)   return bgScope._progress * parent.width
                                            if (slotItem.tType === "wipe_left" || slotItem.tType === "wipe_right") return bgScope._progress * parent.width
                                            return parent.width
                                        }
                                        if (slotItem.isOutgoing) {
                                            if (slotItem.isCircleShrink) return (1.0 - bgScope._progress) * maxDiagonal
                                            if (slotItem.isRectShrink)   return (1.0 - bgScope._progress) * parent.width
                                        }
                                        return parent.width
                                    }

                                    height: {
                                        if (slotItem.isIncoming) {
                                            if (slotItem.isCircleGrow) return bgScope._progress * maxDiagonal
                                            if (slotItem.isRectGrow)   return bgScope._progress * parent.height
                                            if (slotItem.tType === "wipe_up" || slotItem.tType === "wipe_down") return bgScope._progress * parent.height
                                            return parent.height
                                        }
                                        if (slotItem.isOutgoing) {
                                            if (slotItem.isCircleShrink) return (1.0 - bgScope._progress) * maxDiagonal
                                            if (slotItem.isRectShrink)   return (1.0 - bgScope._progress) * parent.height
                                        }
                                        return parent.height
                                    }

                                    radius: ((slotItem.isIncoming && slotItem.isCircleGrow) || (slotItem.isOutgoing && slotItem.isCircleShrink))
                                        ? (width / 2)
                                        : 0

                                    WallpaperMediaLayer {
                                        id: slotImg
                                        readonly property bool isSlide: slotItem.isIncoming && slotItem.tType.startsWith("slide_")

                                        source: slotItem.imageSource
                                        fallbackPath: slotItem.isActiveSlot ? bgScope.vaultFallbackPath : ""
                                        screenName: bgScope.screenName
                                        isHandoverSource: slotItem.isActiveSlot
                                        videoAllowed: slotItem.isActiveSlot || slotItem.isIncoming || slotItem.isPreviewSlot || slotItem.isPromotedSlot
                                        paused: (slotItem.isPreviewSlot || slotItem.isPromotedSlot)
                                            ? bgScope._previewPaused
                                            : (bgScope.isVideoPaused || slotItem.isOutgoing || bgScope.isPreviewingOtherVideo)
                                        unloadWhenPaused: WallpaperConfig.videoUnloadWhenPaused
                                        suppressUnload: !!OverlayManager.isLocked || slotItem.isPreviewSlot || slotItem.isPromotedSlot || (slotItem.isActiveSlot && bgScope._previewMatchesActive)
                                        playbackRate: WallpaperConfig.videoPlaybackRate
                                        asynchronous: true

                                        readonly property real _maxZoom: Math.max(1.0, (bgScope.zoomPercent / 100.0) * 1.1)
                                        sourceSize: Qt.size(Math.max(1, Math.ceil(_screenW * _maxZoom)), Math.max(1, Math.ceil(_screenH * _maxZoom)))

                                        _imgW: implicitWidth > 0 ? implicitWidth : _screenW
                                        _imgH: implicitHeight > 0 ? implicitHeight : _screenH
                                        readonly property real _screenW: bgScope.modelData ? bgScope.modelData.width : 1920
                                        readonly property real _screenH: bgScope.modelData ? bgScope.modelData.height : 1080

                                        _minScale: {
                                            if (_imgW <= 0 || _imgH <= 0) return 1
                                            return Math.max(_screenW / _imgW, _screenH / _imgH)
                                        }

                                        readonly property real _baseZoomMul: (bgScope.zoomPercent / 100.0)
                                        readonly property real _parallaxZoomFactor: 1.0 + (_baseZoomMul * 1.1 - 1.0) * bgScope.animParallaxProgress

                                        readonly property real _baseW: _imgW > 0 ? Math.ceil(_imgW * _minScale) : _screenW
                                        readonly property real _baseH: _imgH > 0 ? Math.ceil(_imgH * _minScale) : _screenH

                                        width:  _baseW
                                        height: _baseH

                                        scale: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? _parallaxZoomFactor : 1.0
                                        transformOrigin: Item.Center

                                        useVertical: {
                                            if (WallpaperConfig.autoVertical && _imgW > 0 && _imgH > _imgW) {
                                                return true
                                            }
                                            return WallpaperConfig.direction === "vertical"
                                        }

                                        readonly property real _renderedW: _baseW * _parallaxZoomFactor
                                        readonly property real _renderedH: _baseH * _parallaxZoomFactor

                                        readonly property real _totalPxX: Math.max(0, _renderedW - _screenW)
                                        readonly property real _totalPxY: Math.max(0, _renderedH - _screenH)

                                        _centerX: -(_baseW - _screenW) / 2
                                        _centerY: -(_baseH - _screenH) / 2

                                        readonly property real _effectiveFrac: {
                                            var sign = WallpaperConfig.reverseDirection ? 1 : -1
                                            return sign * bgScope.animWorkspaceFrac * bgScope.animParallaxProgress
                                        }

                                        readonly property real targetX: _centerX + (useVertical ? 0 : (_effectiveFrac * _totalPxX)) - (isSlide ? 0 : maskClip.x)
                                        readonly property real targetY: _centerY + (!useVertical ? 0 : (_effectiveFrac * _totalPxY)) - (isSlide ? 0 : maskClip.y)

                                        x: targetX
                                        y: targetY

                                        onUseVerticalChanged: {
                                            if (slotItem.isActiveSlot && status === Image.Ready && bgScope._isPrimary) {
                                                WallpaperConfig.effectiveAxis = useVertical ? "vertical" : "horizontal"
                                            }
                                        }

                                        onStatusChanged: {
                                            bgVariants._log("slot " + slotItem.slotName + " status=" + status + " source=" + source)
                                            if (status === Image.Ready) {
                                                if (slotItem.isActiveSlot) {
                                                    bgScope._handleActiveSlotReady()
                                                } else if (slotItem.slotName === bgScope._stagedSlot) {
                                                    bgScope._onStagedImageReady(slotItem.slotName)
                                                }
                                            } else if (status === Image.Error) {
                                                if (slotItem.slotName === bgScope._stagedSlot) {
                                                    bgScope._onStagedImageError(slotItem.slotName, source)
                                                } else {
                                                    console.warn("[Background] ERROR: failed to load active media:", source)
                                                    if (slotItem.isActiveSlot && bgScope._isFirstLoad && !bgScope._firstLoadAnimStarted) {
                                                        bgScope._handleActiveSlotReady()
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Preview en vivo exclusiva del monitor enfocado
                    Item {
                        id: livePreviewLayer
                        anchors.fill: parent
                        readonly property bool _shouldShow: bgScope.isSelectorFocusedScreen && WallpaperConfig.previewPath !== "" && !bgScope._hidePreviewPoster
                        opacity: _shouldShow ? 1.0 : 0.0
                        visible: opacity > 0.01
                        z: 20

                        Behavior on opacity {
                            enabled: !livePreviewLayer._shouldShow && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }

                        on_ShouldShowChanged: {
                            if (!_shouldShow) {
                                previewResetTimer.restart()
                            } else {
                                previewResetTimer.stop()
                            }
                        }

                        Connections {
                            target: bgScope
                            function onIsSelectorFocusedScreenChanged() {
                                if (!bgScope.isSelectorFocusedScreen) {
                                    previewResetTimer.restart()
                                }
                            }
                        }

                        Component.onDestruction: previewResetTimer.stop()

                        Timer {
                            id: previewResetTimer
                            interval: 220
                            repeat: false
                            onTriggered: {
                                if (!livePreviewLayer._shouldShow && !bgScope.isSelectorFocusedScreen) {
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
                        readonly property string _targetRawPath: (bgScope.isSelectorFocusedScreen && WallpaperConfig.previewPath !== "")
                            ? WallpaperConfig.previewPath
                            : ""
                        readonly property string _targetUrl: _targetRawPath !== ""
                            ? WallpaperConfig.getPosterUrl(_targetRawPath)
                            : ""

                        on_TargetUrlChanged: {
                            if (_targetUrl === "") {
                                previewImgA.opacity = 0.0
                                previewImgB.opacity = 0.0
                                previewResetTimer.restart()
                                return
                            }
                            previewResetTimer.stop()

                            var targetClean = _cleanFilePath(livePreviewLayer._targetRawPath)
                            var currentClean = _cleanFilePath(bgScope.currentPath)

                            if (!_slotAVisible && previewImgB.opacity === 0.0) {
                                // Carga inicial: si la ruta de preview coincide con el wallpaper actual,
                                // newWrapper ya lo renderiza directamente, evitando parpadeos en zoomout.
                                if (!bgScope.isOriginalAspectActive && targetClean !== "" && targetClean === currentClean && bgScope.activeWp && bgScope.activeWp.status === Image.Ready) {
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

                        function _retryErroredPreview() {
                            if (_targetRawPath === "") return
                            WallpaperConfig.retryPosterIfErrored(previewImgA, _targetRawPath)
                            WallpaperConfig.retryPosterIfErrored(previewImgB, _targetRawPath)
                        }

                        Connections {
                            target: WallpaperConfig
                            function onPosterCacheVersionChanged() {
                                livePreviewLayer._retryErroredPreview()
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
                            cache: false
                            smooth: true
                            mipmap: false
                            z: 1
                            sourceSize: Qt.size(bgScope._maxDisplayDim, bgScope._maxDisplayDim)
                            opacity: 0.0
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                            }
                            onStatusChanged: {
                                if (status === Image.Ready) {
                                    if (source.toString() === livePreviewLayer._targetUrl) {
                                        previewImgA.opacity = 1.0
                                        previewImgB.opacity = 0.0
                                        livePreviewLayer._slotAVisible = true
                                    }
                                } else if (status === Image.Error && source.toString() === livePreviewLayer._targetUrl && WallpaperConfig.isVideoFile(livePreviewLayer._targetRawPath)) {
                                    WallpaperConfig.ensureVideoPoster(livePreviewLayer._targetRawPath)
                                }
                            }
                        }

                        Image {
                            id: previewImgB
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            smooth: true
                            mipmap: false
                            z: 1
                            sourceSize: Qt.size(bgScope._maxDisplayDim, bgScope._maxDisplayDim)
                            opacity: 0.0
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                            }
                            onStatusChanged: {
                                if (status === Image.Ready) {
                                    if (source.toString() === livePreviewLayer._targetUrl) {
                                        previewImgB.opacity = 1.0
                                        previewImgA.opacity = 0.0
                                        livePreviewLayer._slotAVisible = false
                                    }
                                } else if (status === Image.Error && source.toString() === livePreviewLayer._targetUrl && WallpaperConfig.isVideoFile(livePreviewLayer._targetRawPath)) {
                                    WallpaperConfig.ensureVideoPoster(livePreviewLayer._targetRawPath)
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
                onFileChanged: reload()
            }

            FileView {
                id: cacheFile
                path: bgScope._cachePath
                preload: true
                watchChanges: true
                printErrors: false
                onLoaded: bgScope._checkPathUpdate()
                onFileChanged: reload()
            }

            FileView {
                id: fallbackVaultFile
                path: bgScope._vaultFallbackFile
                preload: true
                watchChanges: true
                printErrors: false
                onLoaded: {
                    var p = ""
                    try { p = (text() || "").trim() } catch (e) {}
                    bgScope.vaultFallbackPath = p
                }
                onLoadFailed: bgScope.vaultFallbackPath = ""
                onFileChanged: reload()
            }
        }
    }
}
