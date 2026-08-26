// ─────────────────────────────────────────────────────────────────────────────
// LockSurface.qml — Superficie de bloqueo por monitor (Activo / Ambiente responsivo)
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
    readonly property int _currentWs: HyprlandEvents.getActiveWorkspaceId(screen, 1)
    readonly property int _totalWs: HyprlandEvents.getTotalWorkspaces(10)

    readonly property bool isParallaxEnabled: Theme.animationsEnabled && WallpaperConfig.enableParallax
    readonly property real workspaceFrac: isParallaxEnabled ? HyprlandEvents.getWorkspaceFraction(screen, 10) : 0

    // Determinación de rol: pantalla activa (interactiva) vs pantalla ambiente
    readonly property bool isPrimaryScreen: (screen === (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null))
    readonly property bool isActiveScreen: (context.activeScreen === screen) || (context.activeScreen === null && isPrimaryScreen)

    // Motor de escalado responsivo: 1.0 en resoluciones estándar y adaptación proporcional si h < 960
    readonly property real scaleFactor: {
        var h = root.height > 0 ? root.height : 1080
        var s = Math.min(1.0, h / 960.0)
        return Math.max(0.72, s) * (Theme.fontSizeScale || 1.0)
    }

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
        anchors.centerIn: parent
        source: root.context.wallpaperPath
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: false

        readonly property real _imgW: sourceSize.width  > 0 ? sourceSize.width  : (implicitWidth  > 0 ? implicitWidth  : 0)
        readonly property real _imgH: sourceSize.height > 0 ? sourceSize.height : (implicitHeight > 0 ? implicitHeight : 0)

        readonly property real _minScale: {
            if (_imgW <= 0 || _imgH <= 0) return 1
            return Math.max(root.width / _imgW, root.height / _imgH)
        }
        readonly property real _zoomMul: root.isParallaxEnabled ? (WallpaperConfig.zoomPercent / 100.0) : 1.0
        readonly property real _parallaxFactor: root.isParallaxEnabled ? 1.1 : 1.0
        readonly property real _finalScale: _minScale * _zoomMul * _parallaxFactor

        width:  _imgW > 0 ? _imgW * _finalScale : root.width  * 1.1
        height: _imgH > 0 ? _imgH * _finalScale : root.height * 1.1

        property bool useVertical: {
            if (!root.isParallaxEnabled) return false
            if (WallpaperConfig.autoVertical) {
                return _imgW > 0 && _imgH > _imgW
            }
            return WallpaperConfig.direction === "vertical"
        }

        readonly property real _totalPxX: Math.max(0, width  - root.width)
        readonly property real _totalPxY: Math.max(0, height - root.height)
        readonly property real _centerX: -(width - root.width) / 2
        readonly property real _centerY: -(height - root.height) / 2

        property real _parX: {
            if (!root.isParallaxEnabled || useVertical) return 0
            var factor = WallpaperConfig.reverseDirection ? (1.0 - root.workspaceFrac) : root.workspaceFrac
            return -(factor - 0.5) * _totalPxX
        }
        property real _parY: {
            if (!root.isParallaxEnabled || !useVertical) return 0
            var factor = WallpaperConfig.reverseDirection ? (1.0 - root.workspaceFrac) : root.workspaceFrac
            return -(factor - 0.5) * _totalPxY
        }

        x: _centerX + _parX
        y: _centerY + _parY

        Behavior on _parX {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }
        Behavior on _parY {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // VISTA AMBIENTE (Pantallas Secundarias)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: ambientView
        anchors.fill: parent
        visible: !root.isActiveScreen && opacity > 0
        opacity: !root.isActiveScreen ? 1 : 0

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }

        Item {
            id: ambientCard
            anchors.centerIn: parent
            width: Math.min(root.width * 0.95, Math.round(600 * root.scaleFactor))
            height: Math.min(root.height * 0.50, Math.round(370 * root.scaleFactor))

            ClippingRectangle {
                anchors.fill: parent
                radius: 20
                color: "transparent"
                Image {
                    source: root.context.wallpaperPath
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    x: wallpaper.x - ambientCard.x
                    y: wallpaper.y - ambientCard.y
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

            Rectangle {
                anchors.fill: parent
                radius: 20
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Theme.surface.hsvValue + 0.1,
                               0.5)
            }

            LockClock {
                anchors.centerIn: parent
                width: parent.width
                scaleFactor: root.scaleFactor
            }
        }

        HoverHandler {
            onHoveredChanged: {
                if (hovered && root.screen && root.context.activeScreen !== root.screen) {
                    root.context.setActiveScreen(root.screen)
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onEntered: {
                if (root.screen && root.context.activeScreen !== root.screen) {
                    root.context.setActiveScreen(root.screen)
                }
            }
            onClicked: {
                root.context.setActiveScreen(root.screen)
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // VISTA ACTIVA (Pantalla Principal / Enfocada)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: activeView
        anchors.fill: parent
        visible: root.isActiveScreen && opacity > 0
        opacity: root.isActiveScreen ? 1 : 0

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }

        // ── CUADRO PRINCIPAL (Reloj + Contraseña) ──
        Item {
            id: mainCard
            anchors.centerIn: parent
            width: Math.min(root.width * 0.95, Math.round(600 * root.scaleFactor))
            height: Math.min(root.height * 0.50, Math.round(370 * root.scaleFactor))

            opacity: mediaPlayer.mediaExpanded ? 0 : 1
            Behavior on opacity {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
            }

            // Capa 1 — blur con recorte de esquinas
            ClippingRectangle {
                anchors.fill: parent
                radius: 20
                color: "transparent"
                Image {
                    source: root.context.wallpaperPath
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    x: wallpaper.x - mainCard.x
                    y: wallpaper.y - mainCard.y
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

            // Capa 2 — color semitransparente
            Rectangle {
                anchors.fill: parent
                radius: 20
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Theme.surface.hsvValue + 0.1,
                               0.5)
            }

            // Reloj en el tercio superior
            LockClock {
                id: clockComponent
                anchors.top: parent.top
                anchors.topMargin: parent.height * 0.08
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                scaleFactor: root.scaleFactor
            }

            // Área de contraseña anclada abajo
            LockPasswordArea {
                id: passwordArea
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: parent.height * 0.05
                context: root.context
                scaleFactor: root.scaleFactor
                onTypingStarted: {
                    if (mediaPlayer.mediaExpanded) {
                        mediaPlayer.mediaExpanded = false
                    }
                }
            }
        }

        // ── REPRODUCTOR MPRIS (Compacto / Expandido) ──
        LockMediaPlayer {
            id: mediaPlayer
            anchors.fill: parent
            boxRef: mainCard
            scaleFactor: root.scaleFactor
            wallpaperPath: root.context.wallpaperPath
            wallpaperRef: wallpaper
        }

        // ── BOTONES DE ENERGÍA (Esquina inferior derecha) ──
        LockPowerButtons {
            id: powerButtons
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 24
            anchors.bottomMargin: 24
            scaleFactor: root.scaleFactor
            wallpaperPath: root.context.wallpaperPath
            wallpaperRef: wallpaper
            opacity: mediaPlayer.mediaExpanded ? 0 : 1
            visible: opacity > 0
            Behavior on opacity {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA DE CAPTURA PRE-LOCK (Transición suave de entrada y salida)
    // ─────────────────────────────────────────────────────────────────────────
    Image {
        id: screenshotOverlay
        anchors.fill: parent
        source: root.context.screenshotPath
        fillMode: Image.PreserveAspectCrop
        smooth: true
        z: 100
        opacity: (source !== "" && !root.context.isSuspendLock) ? 1 : 0

        Timer {
            id: snapFadeTimer
            interval: 50
            repeat: false
            running: screenshotOverlay.source !== "" && !root.context.isSuspendLock
            onTriggered: snapFadeOut.start()
        }

        NumberAnimation {
            id: snapFadeOut
            target: screenshotOverlay
            property: "opacity"
            from: 1; to: 0
            duration: 250
            easing.type: Easing.InOutCubic
        }

        Connections {
            target: root.context
            function onUnlockReady() {
                if (screenshotOverlay.source === "") {
                    screenshotOverlay.source = root.context.screenshotPath
                }
                snapFadeIn.start()
            }
        }

        NumberAnimation {
            id: snapFadeIn
            target: screenshotOverlay
            property: "opacity"
            from: 0; to: 1
            duration: 350
            easing.type: Easing.OutCubic
            onStopped: root.context.completeUnlock()
        }
    }
}
