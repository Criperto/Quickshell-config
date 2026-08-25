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

    // Motor de escalado dinámico responsivo por monitor
    readonly property real baseWidth: 1920.0
    readonly property real baseHeight: 1080.0
    readonly property real scaleFactor: Math.min(
        Math.max(0.65, Math.min(root.width / baseWidth, root.height / baseHeight)),
        1.35
    ) * (Theme.fontSizeScale || 1.0)

    color: "transparent"
    opacity: 1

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

    // Blur de fondo uniforme
    MultiEffect {
        id: blurOverlay
        anchors.fill: parent
        source: wallpaper
        blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
        blur: 1.0
        blurMax: HyprlandConfig.quickshellBlurMax
        opacity: 0.15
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

        // Reloj centrado elegante
        Item {
            anchors.centerIn: parent
            width: ambientClock.implicitWidth + Math.round(64 * root.scaleFactor)
            height: ambientClock.implicitHeight + Math.round(48 * root.scaleFactor)

            ClippingRectangle {
                anchors.fill: parent
                radius: Math.round(20 * root.scaleFactor)
                color: "transparent"
                Image {
                    source: root.context.wallpaperPath
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    x: wallpaper.x - parent.mapToItem(root, 0, 0).x
                    y: wallpaper.y - parent.mapToItem(root, 0, 0).y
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
                radius: Math.round(20 * root.scaleFactor)
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Theme.surface.hsvValue + 0.1,
                               0.45)
            }

            LockClock {
                id: ambientClock
                anchors.centerIn: parent
                scaleFactor: root.scaleFactor
            }
        }

        // Al hacer clic en una pantalla secundaria → se convierte en la pantalla activa
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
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
            anchors.verticalCenterOffset: Math.round(-30 * root.scaleFactor)
            width: Math.min(root.width * 0.85, Math.round(560 * root.scaleFactor))
            height: Math.min(root.height * 0.44, Math.round(340 * root.scaleFactor))

            opacity: mediaPlayer.mediaExpanded ? 0 : 1
            Behavior on opacity {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
            }

            // Capa blur recortada
            ClippingRectangle {
                anchors.fill: parent
                radius: Math.round(20 * root.scaleFactor)
                color: "transparent"
                Image {
                    source: root.context.wallpaperPath
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    x: wallpaper.x - mainCard.mapToItem(root, 0, 0).x
                    y: wallpaper.y - mainCard.mapToItem(root, 0, 0).y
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

            // Capa superficie translúcida
            Rectangle {
                anchors.fill: parent
                radius: Math.round(20 * root.scaleFactor)
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Theme.surface.hsvValue + 0.1,
                               0.52)
            }

            ColumnLayout {
                anchors {
                    fill: parent
                    topMargin: Math.round(20 * root.scaleFactor)
                    bottomMargin: Math.round(18 * root.scaleFactor)
                    leftMargin: Math.round(20 * root.scaleFactor)
                    rightMargin: Math.round(20 * root.scaleFactor)
                }
                spacing: Math.round(12 * root.scaleFactor)

                LockClock {
                    Layout.alignment: Qt.AlignHCenter
                    scaleFactor: root.scaleFactor
                }

                Item { Layout.fillHeight: true }

                LockPasswordArea {
                    id: passwordArea
                    Layout.alignment: Qt.AlignHCenter
                    context: root.context
                    scaleFactor: root.scaleFactor
                    onTypingStarted: {
                        if (mediaPlayer.mediaExpanded) {
                            mediaPlayer.mediaExpanded = false
                        }
                    }
                }
            }
        }

        // ── REPRODUCTOR MPRIS (Compacto / Expandido) ──
        LockMediaPlayer {
            id: mediaPlayer
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: mainCard.bottom
            anchors.topMargin: Math.round(24 * root.scaleFactor)
            scaleFactor: root.scaleFactor
            wallpaperPath: root.context.wallpaperPath
            wallpaperRef: wallpaper
        }

        // ── BOTONES DE ENERGÍA ──
        LockPowerButtons {
            id: powerButtons
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: Math.round(24 * root.scaleFactor)
            anchors.bottomMargin: Math.round(24 * root.scaleFactor)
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
