// ─────────────────────────────────────────────────────────────────────────────
// LockSurface.qml — Superficie de bloqueo por monitor (Morfable con SpringAnimation)
// ─────────────────────────────────────────────────────────────────────────────
import "."
import quickshell 1.0
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Hyprland

Rectangle {
    id: root

    required property LockContext context
    property var screen: null

    readonly property var _monitor: HyprlandEvents.getMonitor(screen)
    readonly property var _focusedWs: Hyprland.focusedWorkspace
    readonly property var _activeWs: _monitor ? _monitor.activeWorkspace : null
    readonly property int _wsTrigger: ((_focusedWs ? _focusedWs.id : 0) | ((_activeWs ? _activeWs.id : 0) << 16))

    readonly property int _currentWs: {
        var _t = _wsTrigger
        return HyprlandEvents.getActiveWorkspaceId(screen, 1)
    }
    readonly property int _totalWs: {
        var _t = _wsTrigger
        return HyprlandEvents.getTotalWorkspaces(10)
    }

    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool isParallaxEnabled: Theme.animationsEnabled && WallpaperConfig.isParallaxEnabledFor(root.screenName)
    readonly property int zoomPercent: WallpaperConfig.getZoomForMonitor(root.screenName)
    readonly property string monitorWallpaperPath: root.context.getWallpaperPath(root.screenName)

    readonly property real workspaceFrac: {
        var _t = _wsTrigger
        if (!isParallaxEnabled) return 0
        return HyprlandEvents.getWorkspaceFraction(screen, 10)
    }

    // Determinación de rol: pantalla activa (interactiva) vs pantalla ambiente
    readonly property bool isPrimaryScreen: (screen === (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null))
    readonly property bool isActiveScreen: (context.activeScreen === screen) || (context.activeScreen === null && isPrimaryScreen)

    // Motor de escalado responsivo: 1.0 en resoluciones estándar y adaptación proporcional si h < 960
    readonly property real scaleFactor: {
        var h = root.height > 0 ? root.height : 1080
        var s = Math.min(1.0, h / 960.0)
        return Math.max(0.72, s) * (Theme.fontSizeScale || 1.0)
    }

    readonly property real sWidth: root.screen ? root.screen.width : (root.width > 0 ? root.width : 1920)
    readonly property real sHeight: root.screen ? root.screen.height : (root.height > 0 ? root.height : 1080)

    color: "transparent"
    opacity: 1

    // Cambio automático de pantalla activa al pasar el puntero del mouse
    HoverHandler {
        id: surfaceHover
        onHoveredChanged: {
            if (hovered && root.screen && root.context.activeScreen !== root.screen) {
                root.context.setActiveScreen(root.screen)
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // WALLPAPER BASE
    // ─────────────────────────────────────────────────────────────────────────
    Image {
        id: wallpaper
        source: root.monitorWallpaperPath
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.ceil(root.sWidth * 1.15), Math.ceil(root.sHeight * 1.15))
        smooth: true
        asynchronous: false

        readonly property real _imgW: sourceSize.width  > 0 ? sourceSize.width  : (implicitWidth  > 0 ? implicitWidth  : 0)
        readonly property real _imgH: sourceSize.height > 0 ? sourceSize.height : (implicitHeight > 0 ? implicitHeight : 0)

        readonly property real _minScale: {
            if (_imgW <= 0 || _imgH <= 0) return 1
            return Math.max(root.sWidth / _imgW, root.sHeight / _imgH)
        }
        readonly property real _zoomMul: root.isParallaxEnabled ? (root.zoomPercent / 100.0) : 1.0
        readonly property real _parallaxFactor: root.isParallaxEnabled ? 1.1 : 1.0
        readonly property real _finalScale: _minScale * _zoomMul * _parallaxFactor

        width:  _imgW > 0 ? _imgW * _finalScale : root.sWidth  * 1.1
        height: _imgH > 0 ? _imgH * _finalScale : root.sHeight * 1.1

        property bool useVertical: {
            if (!root.isParallaxEnabled) return false
            if (WallpaperConfig.autoVertical) {
                return _imgW > 0 && _imgH > _imgW
            }
            return WallpaperConfig.direction === "vertical"
        }

        readonly property real _totalPxX: Math.max(0, width  - root.sWidth)
        readonly property real _totalPxY: Math.max(0, height - root.sHeight)
        readonly property real _centerX: -(width - root.sWidth) / 2
        readonly property real _centerY: -(height - root.sHeight) / 2

        property real _parX: {
            if (!root.isParallaxEnabled || useVertical) return 0
            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            return sign * root.workspaceFrac
        }
        property real _parY: {
            if (!root.isParallaxEnabled || !useVertical) return 0
            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            return sign * root.workspaceFrac
        }

        x: _centerX + _parX * _totalPxX
        y: _centerY + _parY * _totalPxY

        property bool skipAnim: true
        Timer {
            id: animEnableTimer
            interval: 350
            running: true
            repeat: false
            onTriggered: wallpaper.skipAnim = false
        }

        Behavior on x {
            enabled: Theme.animationsEnabled && !wallpaper.skipAnim
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            enabled: Theme.animationsEnabled && !wallpaper.skipAnim
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TARJETA PRINCIPAL UNIFICADA (Morfable entre Activa y Ambiente)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: cardBox
        anchors.centerIn: parent
        width: Math.min(root.width * 0.95, Math.round(600 * root.scaleFactor))
        height: Math.min(root.height * 0.50, Math.round(370 * root.scaleFactor))

        // Se oculta con fade cuando el reproductor de música está expandido
        opacity: mediaPlayer.mediaExpanded ? 0 : 1
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
        }

        // Capa 1 — blur con recorte de esquinas (inmóvil, sin parpadeo)
        ClippingRectangle {
            anchors.fill: parent
            radius: 20
            color: "transparent"
            Image {
                source: root.monitorWallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize: wallpaper.sourceSize
                smooth: true
                x: wallpaper.x - cardBox.x
                y: wallpaper.y - cardBox.y
                width: wallpaper.width
                height: wallpaper.height
                layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                }
            }
        }

        // Capa 2 — color semitransparente constante
        Rectangle {
            anchors.fill: parent
            radius: 20
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Theme.surface.hsvValue + 0.1,
                           0.5)
        }

        // Reloj animado morfable (desliza con SpringAnimation entre centro y tope)
        LockClock {
            id: clockComponent
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            scaleFactor: root.scaleFactor

            y: root.isActiveScreen
                ? (parent.height * 0.08)
                : ((parent.height - clockComponent.height) / 2)

            Behavior on y {
                enabled: Theme.animationsEnabled
                SpringAnimation {
                    spring: 10.0
                    damping: 0.65
                    mass: 1.0
                    epsilon: 2.0
                }
            }
        }

        // Área de contraseña (fade in suave cuando la pantalla es activa)
        LockPasswordArea {
            id: passwordArea
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: parent.height * 0.05
            context: root.context
            scaleFactor: root.scaleFactor

            opacity: (root.isActiveScreen && !mediaPlayer.mediaExpanded) ? 1 : 0
            visible: opacity > 0
            enabled: root.isActiveScreen && !mediaPlayer.mediaExpanded

            Behavior on opacity {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
            }

            onTypingStarted: {
                if (mediaPlayer.mediaExpanded) {
                    mediaPlayer.mediaExpanded = false
                }
            }
        }

        // Click en la tarjeta cuando no está activa activa la pantalla
        MouseArea {
            anchors.fill: parent
            enabled: !root.isActiveScreen
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.screen) root.context.setActiveScreen(root.screen)
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // REPRODUCTOR MPRIS (Solo visible en pantalla activa)
    // ─────────────────────────────────────────────────────────────────────────
    LockMediaPlayer {
        id: mediaPlayer
        anchors.fill: parent
        boxRef: cardBox
        scaleFactor: root.scaleFactor
        wallpaperPath: root.context.wallpaperPath
        wallpaperRef: wallpaper
        visible: root.isActiveScreen && opacity > 0
        opacity: root.isActiveScreen ? 1 : 0

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // BOTONES DE ENERGÍA (Esquina inferior derecha)
    // ─────────────────────────────────────────────────────────────────────────
    LockPowerButtons {
        id: powerButtons
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 24
        anchors.bottomMargin: 24
        width: implicitWidth
        height: implicitHeight
        scaleFactor: root.scaleFactor
        wallpaperPath: root.context.wallpaperPath
        wallpaperRef: wallpaper

        opacity: (root.isActiveScreen && !mediaPlayer.mediaExpanded) ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA DE CAPTURA PRE-LOCK (Transición suave de entrada y salida)
    // ─────────────────────────────────────────────────────────────────────────
    Image {
        id: screenshotOverlay
        anchors.fill: parent
        source: root.context._shotDone ? root.context.getScreenshotPath(root.screen ? root.screen.name : "") : ""
        fillMode: Image.PreserveAspectCrop
        smooth: true
        z: 100
        opacity: (source !== "" && status === Image.Ready && !root.context.isSuspendLock) ? 1 : 0
        visible: opacity > 0

        Timer {
            id: snapFadeTimer
            interval: 15
            repeat: false
            running: screenshotOverlay.source !== "" && screenshotOverlay.status === Image.Ready && !root.context.isSuspendLock
            onTriggered: snapFadeOut.start()
        }

        NumberAnimation {
            id: snapFadeOut
            target: screenshotOverlay
            property: "opacity"
            from: 1; to: 0
            duration: 180
            easing.type: Easing.OutCubic
        }

        Connections {
            target: root.context
            function onUnlockReady() {
                if (screenshotOverlay.source === "") {
                    screenshotOverlay.source = root.context.getScreenshotPath(root.screen ? root.screen.name : "")
                }
                snapFadeIn.start()
            }
        }

        NumberAnimation {
            id: snapFadeIn
            target: screenshotOverlay
            property: "opacity"
            from: 0; to: 1
            duration: 200
            easing.type: Easing.OutCubic
            onStopped: root.context.completeUnlock()
        }
    }
}
