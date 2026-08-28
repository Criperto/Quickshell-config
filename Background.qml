// ─────────────────────────────────────────────────────────────────────────────
// Background.qml  —  Capa de wallpaper del shell con parallax opcional.
//
// Capa en WlrLayer.Bottom que pinta el wallpaper actual
// escalado y desplazado según el workspace activo.
//
// Comportamiento:
//   • enableParallax = true  → la imagen se zoomea y desplaza; opacity = 1
//   • enableParallax = false → la imagen queda neutra (factor 1.0) y centrada;
//                               sin desplazamiento ni zoom extra.
//
// Imagen actual: leída de ~/.cache/qs-wallpaper/current (watchChanges).
// Si la ruta está vacía o el archivo no existe → imagen vacía, no rompe.
// ─────────────────────────────────────────────────────────────────────────────

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects

Scope {
    id: bgRoot

    property bool _ready: false

    // Timer de estabilización inicial (permite a Hyprland, Quickshell y WallpaperConfig asentar todos los monitores)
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

    // ── Flag de debug para logs de transición de wallpaper ──────────────────
    // En producción: false (silencio). Setear a true solo para depurar
    // transiciones:  `qs ipc call shell ...` no aplica; exportar
    // `QS_BG_DEBUG=1` antes de lanzar quickshell.
    readonly property bool _dbg: Quickshell.env("QS_BG_DEBUG") === "1"
    function _log(msg) { if (bgVariants._dbg) console.log("[Background]", msg) }

    Scope {
        id: bgScope
        required property ShellScreen modelData

        readonly property string screenName: modelData ? modelData.name : ""

        readonly property bool isParallaxEnabled: Theme.animationsEnabled && WallpaperConfig.isParallaxEnabledFor(screenName)
        readonly property int zoomPercent: WallpaperConfig.getZoomForMonitor(screenName)

        readonly property string _cachePath:
            Quickshell.env("HOME") + "/.cache/qs-wallpaper/current"

        readonly property string _monitorCachePath:
            (screenName !== "") ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + screenName) : _cachePath

        readonly property string _typePath:
            Quickshell.env("HOME") + "/.cache/qs-wallpaper/type"

        property string _currentPath: ""

        // ¿Es esta la instancia del monitor primario?
        // Solo el monitor con screens[0] publica _useVertical al singleton,
        // para evitar race conditions multi-monitor al escribir theme.lua.
        readonly property bool _isPrimary: {
            var screens = Quickshell.screens ?? []
            return screens.length > 0 && screens[0] === modelData
        }

        // Resolver la ruta actual: si es video, usar el frame en /dev/shm.
        // Si no existe archivo → vacío.
        function _resolvePath() {
            var sName = screenName
            if (!sName && modelData) {
                sName = modelData.name || ""
            }
            var monCache = (sName !== "") ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + sName) : _cachePath
            var t = ""
            try {
                t = typeFile.text().trim()
            } catch (e) {}
            if (!t) {
                try {
                    var tSync = Quickshell.readFile(_typePath)
                    if (tSync && tSync.trim() !== "") t = tSync.trim()
                } catch(e) {}
            }
            if (t === "video") {
                var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
                var monFrame = runtimeDir + "/qs_video_frame_" + sName + ".png"
                var f = runtimeDir + "/qs_video_frame.png"
                var cur = ""
                try { cur = monitorCacheFile.text().trim() } catch(e) {}
                if (!cur && sName !== "") {
                    try {
                        var pMonSync = Quickshell.readFile(monCache)
                        if (pMonSync && pMonSync.trim() !== "") cur = pMonSync.trim()
                    } catch(e) {}
                }
                if (!cur) {
                    try { cur = cacheFile.text().trim() } catch(e) {}
                }
                if (!cur) {
                    try {
                        var pDefSync = Quickshell.readFile(_cachePath)
                        if (pDefSync && pDefSync.trim() !== "") cur = pDefSync.trim()
                    } catch(e) {}
                }
                return "file://" + (cur !== "" ? cur : (sName !== "" ? monFrame : f))
            }
            var p = ""
            try { p = monitorCacheFile.text().trim() } catch (e) {}
            if (!p && sName !== "") {
                try {
                    var pSync = Quickshell.readFile(monCache)
                    if (pSync && pSync.trim() !== "") p = pSync.trim()
                } catch(e) {}
            }
            if (!p && sName !== "") {
                p = WallpaperConfig.getWallpaperForMonitor(sName)
            }
            if (!p) {
                try { p = cacheFile.text().trim() } catch (e) {}
            }
            if (!p) {
                try {
                    var pFallback = Quickshell.readFile(_cachePath)
                    if (pFallback && pFallback.trim() !== "") p = pFallback.trim()
                } catch(e) {}
            }
            return p !== "" ? "file://" + p : ""
        }

    // ── Monitor y workspace del scope (este monitor) ───────────────────────
    readonly property var _monitor: HyprlandEvents.getMonitor(modelData)

    // Trigger reactivo: QML re-evalúa los bindings que dependen de _wsTrigger
    // cuando cambia el workspace activo (focusedWorkspace o monitor.activeWorkspace)
    // o cuando cambian las asignaciones en OverviewState.workspaceMonitors.
    readonly property var _wsRulesTrigger: (typeof OverviewState !== "undefined") ? OverviewState.workspaceMonitors : ({})
    readonly property int _wsTrigger: (Hyprland.focusedWorkspace?.id ?? 0) | ((_monitor?.activeWorkspace?.id ?? 0) << 16)

    readonly property int _currentWs: {
        var _t = _wsTrigger
        var _r = _wsRulesTrigger
        return HyprlandEvents.getActiveWorkspaceId(modelData, 1)
    }
    readonly property int _totalWs: {
        var _t = _wsTrigger
        var _r = _wsRulesTrigger
        return HyprlandEvents.getTotalWorkspaces(10)
    }

    property string currentPath: _resolvePath()
    property string _oldPath: ""
    property string _newPath: ""
    property real _progress: 1.0
    property bool _isFirstLoad: true
    property real _firstLoadOpacity: 0.0
    property real hotplugScale: 1.0
    readonly property bool isHotplugAnimating: hotplugPulseAnim.running || (hotplugScale < 0.999)

    // Radio de esquinas sincronizado con HyprlandConfig.rounding
    readonly property real maxRounding: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding > 0) ? HyprlandConfig.rounding : 12
    readonly property real currentRounding: (Theme.animationsEnabled && !GamemodeService.gamemodeActive && hotplugScale < 0.999)
        ? Math.round(Math.min(1.0, (1.0 - hotplugScale) / 0.08) * maxRounding)
        : 0.0

    readonly property real workspaceFrac: {
        var _t = _wsTrigger
        var _r = _wsRulesTrigger
        if (!isParallaxEnabled) return 0
        return HyprlandEvents.getWorkspaceFraction(modelData, 10)
    }

    // Cuando la transición termina, sincronizar _oldPath con _newPath
    // para que ambas capas muestren el wallpaper actual.
    on_ProgressChanged: {
        if (_progress === 1.0 && _oldPath !== _newPath) {
            _oldPath = _newPath
        }
    }

    onScreenNameChanged: {
        if (screenName !== "") {
            var p = _resolvePath()
            if (p !== "" && p !== currentPath) {
                currentPath = p
            }
        }
    }

    on_MonitorCachePathChanged: {
        monitorCacheFile.reload()
        var p = _resolvePath()
        if (p !== "" && p !== currentPath) {
            currentPath = p
        }
    }

    Component.onCompleted: {
        var p = _resolvePath()
        if (p !== "" && p !== currentPath) {
            currentPath = p
        }
    }

    Connections {
        target: WallpaperConfig
        function onMonitorWallpapersChanged() {
            var p = bgScope._resolvePath()
            if (p !== "" && p !== bgScope.currentPath) {
                bgScope.currentPath = p
            }
        }
    }

    // ── Detección de cambios de pantalla para efecto Zoom Hotplug ──────────
    // Solo se ejecuta en pantallas existentes (!bgScope._isFirstLoad)
    readonly property int _screenCount: Quickshell.screens?.length ?? 1
    on_ScreenCountChanged: {
        if (!bgScope._isFirstLoad && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            hotplugDebounce.restart()
        }
    }

    Connections {
        target: HyprlandEvents
        function onMonitorChanged() {
            if (!bgScope._isFirstLoad && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                hotplugDebounce.restart()
            }
        }
    }

    Timer {
        id: hotplugDebounce
        interval: 100
        repeat: false
        onTriggered: {
            if (!bgScope._isFirstLoad && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                hotplugPulseAnim.restart()
            }
        }
    }

    // Animación de Zoom-Out y Zoom-In estilo Windows para pantalla existente
    SequentialAnimation {
        id: hotplugPulseAnim
        NumberAnimation {
            target: bgScope
            property: "hotplugScale"
            to: 0.92
            duration: 240
            easing.type: Easing.OutCubic
        }
        PauseAnimation {
            duration: 160
        }
        NumberAnimation {
            target: bgScope
            property: "hotplugScale"
            to: 1.0
            duration: 340
            easing.type: Easing.OutCubic
        }
        onFinished: bgScope.hotplugScale = 1.0
    }

    // Animación de entrada para pantalla recién agregada (fade-in puro sin escala)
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
            bgScope.hotplugScale = 1.0
        }
    }

    onCurrentPathChanged: {
        bgVariants._log("currentPath changed to: " + currentPath)
        if (currentPath === "") return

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

        _oldPath = _newPath
        _newPath = currentPath
        _progress = 0.0
        bgVariants._log("Transition prepared. _oldPath: " + _oldPath + " _newPath: " + _newPath)

        // Snap del parallax del oldWp para que no tenga posición residual
        if (typeof oldWp !== "undefined") {
            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            var v = sign * workspaceFrac
            if (oldWp.useVertical) {
                oldWp._parYTarget = v
                oldWp._parYCurrent = v
                oldWp._parXTarget = 0
                oldWp._parXCurrent = 0
            } else {
                oldWp._parXTarget = v
                oldWp._parXCurrent = v
                oldWp._parYTarget = 0
                oldWp._parYCurrent = 0
            }
        }

        if (newWp.status === Image.Ready) {
            bgVariants._log("newWp already ready, starting transition immediately")
            startTransition()
        } else {
            bgVariants._log("newWp not ready yet (status: " + newWp.status + "), waiting for Image.Ready")
        }
    }

    function startTransition() {
        if (WallpaperConfig.transitionType === "simple" || WallpaperConfig.transitionDuration <= 0) {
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
        sourceSize: Qt.size(Math.ceil((bgScope.modelData ? bgScope.modelData.width : 1920) * 1.15),
                            Math.ceil((bgScope.modelData ? bgScope.modelData.height : 1080) * 1.15))
        asynchronous: true
        smooth: true
        cache: true
        mipmap: false

        opacity: 1
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            
            NumberAnimation { duration: 200; easing.type: Easing.InOutQuad }
        }

        readonly property real _imgW: sourceSize.width  > 0
            ? sourceSize.width  : (implicitWidth  > 0 ? implicitWidth  : 0)
        readonly property real _imgH: sourceSize.height > 0
            ? sourceSize.height : (implicitHeight > 0 ? implicitHeight : 0)

        readonly property real _minScale: {
            if (_imgW <= 0 || _imgH <= 0) return 1
            return Math.max(parent.parent.width / _imgW, parent.parent.height / _imgH)
        }
        readonly property real _zoomMul: bgScope.isParallaxEnabled
            ? (bgScope.zoomPercent / 100.0) : 1.0
        readonly property real _parallaxFactor: bgScope.isParallaxEnabled ? 1.1 : 1.0
        readonly property real _finalScale: _minScale * _zoomMul * _parallaxFactor

        width:  _imgW > 0 ? _imgW * _finalScale : parent.parent.width  * 1.1
        height: _imgH > 0 ? _imgH * _finalScale : parent.parent.height * 1.1

        Behavior on width {
            enabled: Theme.animationsEnabled && (bgScope._progress === 1.0)
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }
        Behavior on height {
            enabled: Theme.animationsEnabled && (bgScope._progress === 1.0)
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }

        property bool useVertical: {
            if (!bgScope.isParallaxEnabled) return false
            if (WallpaperConfig.autoVertical) {
                return _imgW > 0 && _imgH > _imgW
            }
            return WallpaperConfig.direction === "vertical"
        }

        readonly property real _totalPxX: Math.max(0, width  - parent.parent.width)
        readonly property real _totalPxY: Math.max(0, height - parent.parent.height)

        readonly property real _centerX: -(width - parent.parent.width) / 2
        readonly property real _centerY: -(height - parent.parent.height) / 2

        property real _parX: {
            if (!bgScope.isParallaxEnabled || useVertical) return 0
            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            return sign * workspaceFrac
        }
        property real _parY: {
            if (!bgScope.isParallaxEnabled || !useVertical) return 0
            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            return sign * workspaceFrac
        }

        property real _parTau: 0.25
        property real _lastFrac: 0

        property real _parXCurrent: 0
        property real _parXTarget:  0
        property real _parYCurrent: 0
        property real _parYTarget:  0

        onWorkspaceFracChanged: {
            var delta = Math.abs(workspaceFrac - _lastFrac)
            _lastFrac = workspaceFrac

            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            var v = sign * workspaceFrac
            if (useVertical) {
                _parYTarget = v
                _parXTarget = 0
            } else {
                _parXTarget = v
                _parYTarget = 0
            }

            if (delta > 0.10)      _parTau = 0.08
            else if (delta > 0.05) _parTau = 0.15
            else                   _parTau = 0.25
        }

        Timer {
            interval: 16
            running: bgScope.isParallaxEnabled && (bgScope._progress < 1.0 || (img.useVertical ? Math.abs(img._parYTarget - img._parYCurrent) > 0.0001 : Math.abs(img._parXTarget - img._parXCurrent) > 0.0001))
            repeat: true
            onTriggered: {
                if (bgScope._progress < 1.0) {
                    img._parXCurrent = img._parXTarget
                    img._parYCurrent = img._parYTarget
                    return
                }
                var dt = 0.016
                var alpha = dt / (img._parTau + dt)
                if (img.useVertical) {
                    var diffY = img._parYTarget - img._parYCurrent
                    if (Math.abs(diffY) < 0.0001) {
                        img._parYCurrent = img._parYTarget
                    } else {
                        img._parYCurrent += diffY * alpha
                    }
                    img._parXCurrent = 0
                } else {
                    var diffX = img._parXTarget - img._parXCurrent
                    if (Math.abs(diffX) < 0.0001) {
                        img._parXCurrent = img._parXTarget
                    } else {
                        img._parXCurrent += diffX * alpha
                    }
                    img._parYCurrent = 0
                }
            }
        }

        x: _centerX + _parXCurrent * _totalPxX - (isSlide ? 0 : parent.x)
        y: _centerY + _parYCurrent * _totalPxY - (isSlide ? 0 : parent.y)
    }

    // ── Panel: capa WlrLayer.Bottom, transparente ──────────────────────────
    PanelWindow {
        id: bgWindow
        screen: bgScope.modelData
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "qs-wallpaper-bg"
        WlrLayershell.exclusiveZone: -1
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        visible: Theme.animationsEnabled
        anchors { top: true; bottom: true; left: true; right: true }

        // ── CAPA 0: Fondo Duplicado con Blur Ambiental ─────────────────────
        Item {
            id: ambientBlurLayer
            anchors.fill: parent
            visible: bgScope.isHotplugAnimating && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            opacity: visible ? 1.0 : 0.0

            Image {
                id: blurWallpaperImg
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                source: bgScope._newPath !== "" ? bgScope._newPath : (bgScope.currentPath !== "" ? bgScope.currentPath : bgScope._resolvePath())
                asynchronous: false
                cache: true
                smooth: true

                layer.enabled: ambientBlurLayer.visible && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                }
            }

            // Tinte oscuro de superficie para dar contraste al lienzo frontal
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.40)
            }
        }

        // ── Máscara de recorte con radio dinámico (HyprlandConfig.rounding) ─
        Rectangle {
            id: bgClipperMask
            width: bgClipper.width
            height: bgClipper.height
            radius: bgScope.currentRounding
            color: "white"
            visible: false
            layer.enabled: true
            layer.smooth: true
        }

        // ── CAPA 1: Lienzo Frontal con Zoom y Redondeo ─────────────────────
        Item {
            id: bgClipper
            anchors.fill: parent
            clip: bgScope.currentRounding <= 0.5
            opacity: bgScope._isFirstLoad ? bgScope._firstLoadOpacity : 1.0
            scale: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? bgScope.hotplugScale : 1.0
            transformOrigin: Item.Center

            layer.enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (bgScope.currentRounding > 0.5)
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: bgClipperMask
            }

            // ── Borde sutil del lienzo con radio de Hyprland ────────────────
            Rectangle {
                id: cardBorder
                anchors.fill: parent
                color: "transparent"
                radius: bgScope.currentRounding
                border.width: 1.5
                border.color: Qt.rgba(Theme.color9.r, Theme.color9.g, Theme.color9.b, 0.45)
                opacity: bgScope.currentRounding > 1.0 ? 1.0 : 0.0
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
                    source: bgScope._progress < 1.0 ? bgScope._oldPath : ""
                    workspaceFrac: bgScope.workspaceFrac
                    isSlide: WallpaperConfig.transitionType.startsWith("slide_")
                }
            }

            // ── NEW WALLPAPER LAYER ────────────────────────────────────────
            Item {
                id: newWrapper
                anchors.fill: parent

                clip: {
                    var type = WallpaperConfig.transitionType
                    return type.startsWith("wipe_") || type === "grow" || type.startsWith("slide_")
                }

                opacity: {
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
                }

                Rectangle {
                    id: newContainer
                    color: "transparent"
                    clip: WallpaperConfig.transitionType !== "grow"

                    layer.enabled: WallpaperConfig.transitionType === "grow"
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: newContainerMask
                    }

                    anchors.fill: {
                        var type = WallpaperConfig.transitionType
                        if (type === "grow" || type.startsWith("slide_") || type.startsWith("wipe_")) {
                            return undefined
                        }
                        return parent
                    }

                    anchors.centerIn: {
                        return WallpaperConfig.transitionType === "grow" ? parent : undefined
                    }

                    readonly property real maxDiagonal: Math.sqrt(parent.width * parent.width + parent.height * parent.height)

                    x: {
                        var type = WallpaperConfig.transitionType
                        if (type === "slide_left")  return (1.0 - bgScope._progress) * parent.width
                        if (type === "slide_right") return -(1.0 - bgScope._progress) * parent.width
                        if (type === "wipe_left")   return parent.width - width
                        return 0
                    }

                    y: {
                        var type = WallpaperConfig.transitionType
                        if (type === "slide_up")    return (1.0 - bgScope._progress) * parent.height
                        if (type === "slide_down")  return -(1.0 - bgScope._progress) * parent.height
                        if (type === "wipe_up")     return parent.height - height
                        return 0
                    }

                    width: {
                        var type = WallpaperConfig.transitionType
                        if (type === "grow") return bgScope._progress * maxDiagonal
                        if (type === "wipe_left")  return bgScope._progress * parent.width
                        if (type === "wipe_right") return bgScope._progress * parent.width
                        return parent.width
                    }

                    height: {
                        var type = WallpaperConfig.transitionType
                        if (type === "grow") return bgScope._progress * maxDiagonal
                        if (type === "wipe_up")   return bgScope._progress * parent.height
                        if (type === "wipe_down") return bgScope._progress * parent.height
                        return parent.height
                    }

                    radius: WallpaperConfig.transitionType === "grow" ? width / 2 : 0

                    WallpaperImage {
                        id: newWp
                        source: GamemodeService.gamemodeActive ? "" : bgScope._newPath
                        workspaceFrac: bgScope.workspaceFrac
                        isSlide: WallpaperConfig.transitionType.startsWith("slide_")
                        visible: status === Image.Ready

                        onUseVerticalChanged: {
                            if (status === Image.Ready && bgScope._isPrimary) {
                                WallpaperConfig.effectiveAxis = useVertical ? "vertical" : "horizontal"
                            }
                        }

                        onStatusChanged: {
                            bgVariants._log("newWp status changed to: " + status + " for source: " + source)
                            if (status === Image.Ready) {
                                // Snap parallax positions immediately to avoid sliding during transition
                                var sign = WallpaperConfig.reverseDirection ? 1 : -1
                                var v = sign * workspaceFrac
                                if (useVertical) {
                                    _parYTarget = v
                                    _parYCurrent = v
                                    _parXTarget = 0
                                    _parXCurrent = 0
                                } else {
                                    _parXTarget = v
                                    _parXCurrent = v
                                    _parYTarget = 0
                                    _parYCurrent = 0
                                }

                                if (bgScope._isFirstLoad) {
                                    bgVariants._log("First load: starting entry animation (fade-in & zoom)")
                                    firstLoadEntryAnim.start()
                                } else if (bgScope._progress === 0.0) {
                                    bgVariants._log("Image ready. Starting transition animation.")
                                    bgScope.startTransition()
                                } else {
                                    bgVariants._log("Image ready, but progress is already: " + bgScope._progress)
                                }
                                if (bgScope._isPrimary) {
                                    WallpaperConfig.effectiveAxis = useVertical ? "vertical" : "horizontal"
                                }
                            } else if (status === Image.Error) {
                                console.warn("[Background] ERROR: failed to load image:", source)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── FileView: wallpaper específico de este monitor (watch) ─────────────
    FileView {
        id: monitorCacheFile
        path: bgScope._monitorCachePath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            var p = bgScope._resolvePath()
            if (p !== "" && p !== bgScope.currentPath) {
                bgScope.currentPath = p
            }
        }
        onFileChanged: reload()
    }

    // ── FileView: wallpaper actual (watch) ─────────────────────────────────
    FileView {
        id: cacheFile
        path: bgScope._cachePath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            var p = bgScope._resolvePath()
            if (p !== "" && p !== bgScope.currentPath) {
                bgScope.currentPath = p
            }
        }
        onFileChanged: reload()
    }

    // ── FileView: tipo (image|video), solo para resolver path en videos ────
    FileView {
        id: typeFile
        path: bgScope._typePath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            var p = bgScope._resolvePath()
            if (p !== "" && p !== bgScope.currentPath) {
                bgScope.currentPath = p
            }
        }
        onFileChanged: reload()
    }
}
}
}
