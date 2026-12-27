import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import CripertoShell 1.0

PanelWindow {
    id: selectorWin

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen()
    }

    property ShellScreen targetScreen: resolveFocusedScreen()
    screen: targetScreen ?? resolveFocusedScreen()

    Connections {
        target: HyprlandEvents
        function onFocusedMonChanged() {
            var res = selectorWin.resolveFocusedScreen()
            if (res && res !== selectorWin.targetScreen) {
                selectorWin.targetScreen = res
                if (res && res.name) WallpaperConfig.activeSelectorMonitor = res.name
            }
        }
    }

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    color: "transparent"
    visible: WallpaperConfig.selectorActive || WallpaperConfig.selectorExiting
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-wallpaper-selector"
    WlrLayershell.exclusiveZone: 0
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WallpaperConfig.selectorActive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: {
        if (visible) {
            keyHandler.forceActiveFocus()
        }
    }

    Item {
        id: keyHandler
        anchors.fill: parent
        focus: true

        Component.onCompleted: forceActiveFocus()

        Keys.onLeftPressed:  WallpaperConfig.prevItem()
        Keys.onRightPressed: WallpaperConfig.nextItem()
        Keys.onUpPressed:    WallpaperConfig.setOriginalAspectMode(true)
        Keys.onDownPressed:  WallpaperConfig.setOriginalAspectMode(false)
        Keys.onSpacePressed: WallpaperConfig.toggleOriginalAspectMode()
        Keys.onReturnPressed: {
            WallpaperConfig.setOriginalAspectMode(false)
            WallpaperConfig.applyCurrent()
        }
        Keys.onEnterPressed: {
            WallpaperConfig.setOriginalAspectMode(false)
            WallpaperConfig.applyCurrent()
        }
        Keys.onEscapePressed: WallpaperConfig.closeSelector()

        // Clic fuera del carrusel cancela y cierra el selector
        MouseArea {
            anchors.fill: parent
            z: 0
            onClicked: WallpaperConfig.closeSelector()
        }
    }

    // Sensor de movimiento interactivo 3D sobre la preview (exclusivo del modo originalAspectMode)
    MouseArea {
        id: previewTiltSensor
        z: 5
        x: WallpaperConfig.activePreviewRect.x
        y: WallpaperConfig.activePreviewRect.y
        width: WallpaperConfig.activePreviewRect.width
        height: WallpaperConfig.activePreviewRect.height
        visible: WallpaperConfig.originalAspectMode && width > 0 && height > 0
        hoverEnabled: visible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        acceptedButtons: Qt.NoButton

        onPositionChanged: mouse => {
            if (!WallpaperConfig.originalAspectMode) return
            var halfW = Math.max(1, width / 2)
            var halfH = Math.max(1, height / 2)
            var nx = Math.max(-1.0, Math.min(1.0, (mouse.x - halfW) / halfW))
            var ny = Math.max(-1.0, Math.min(1.0, (mouse.y - halfH) / halfH))
            if (WallpaperConfig.previewTiltX !== nx) WallpaperConfig.previewTiltX = nx
            if (WallpaperConfig.previewTiltY !== ny) WallpaperConfig.previewTiltY = ny
            if (!WallpaperConfig.previewTiltActive) WallpaperConfig.previewTiltActive = true
        }

        onExited: {
            WallpaperConfig.resetPreviewTilt()
        }
    }

    // Contenedor del Carrusel Flotante (abarca todo el ancho y recorta en los bordes)
    Item {
        id: carouselContainer
        z: 10
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            bottomMargin: WallpaperConfig.originalAspectMode
                ? 0
                : Math.max(28, Math.round(parent.height * 0.055 + 20))
        }
        clip: true

        readonly property real cardW: 218
        readonly property real cardSpacing: 16

        height: WallpaperConfig.originalAspectMode ? 146 : 180

        Behavior on anchors.bottomMargin {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 2.00
            }
        }

        Behavior on height {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 2.00
            }
        }

        opacity: WallpaperConfig.selectorActive ? 1.0 : 0.0
        transform: Translate {
            y: WallpaperConfig.selectorActive ? 0 : 36
            Behavior on y {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring:  10.00
                    damping: 0.65
                    mass:    1.00
                    epsilon: 2.00
                }
            }
        }

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        // Estado: cargando lista de wallpapers
        Item {
            anchors.centerIn: parent
            visible: WallpaperConfig.selectorItems.length === 0
            width: loadingRow.implicitWidth + 24
            height: 44

            Rectangle {
                anchors.fill: parent
                radius: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0) ? HyprlandConfig.rounding : 14
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.85)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                border.width: 1
            }

            RowLayout {
                id: loadingRow
                anchors.centerIn: parent
                spacing: 10

                Image {
                    id: selectorLoadingIcon
                    width: 18; height: 18
                    sourceSize: Qt.size(18, 18)
                    source: Theme.iconsPath + "loading.svg"
                    transformOrigin: Item.Center
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }

                    SequentialAnimation {
                        running: WallpaperConfig.selectorItems.length === 0 && selectorWin.visible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        loops: Animation.Infinite
                        NumberAnimation {
                            target: selectorLoadingIcon
                            property: "rotation"
                            from: 0
                            to: 180
                            duration: 550
                            easing.type: Easing.InOutCubic
                        }
                        PauseAnimation {
                            duration: 700
                        }
                        NumberAnimation {
                            target: selectorLoadingIcon
                            property: "rotation"
                            from: 180
                            to: 360
                            duration: 550
                            easing.type: Easing.InOutCubic
                        }
                        PauseAnimation {
                            duration: 700
                        }
                        onStopped: {
                            if (selectorLoadingIcon.rotation !== 0) selectorLoadingIcon.rotation = 0
                        }
                    }
                }

                Text {
                    text: I18n.t("wallpaper.loading", "Cargando wallpapers...")
                    color: Theme.text
                    font {
                        family: Theme.fontFamily
                        pixelSize: 13
                        bold: true
                    }
                }
            }
        }

        // ListView horizontal centrado (carrusel de 5 tarjetas visibles)
        ListView {
            id: cardList
            anchors.fill: parent
            visible: WallpaperConfig.selectorItems.length > 0
            orientation: ListView.Horizontal
            spacing: carouselContainer.cardSpacing
            clip: false
            interactive: false
            focus: true

            model: WallpaperConfig.selectorItems
            currentIndex: WallpaperConfig.globalIndex

            preferredHighlightBegin: (width - carouselContainer.cardW) / 2
            preferredHighlightEnd:   (width + carouselContainer.cardW) / 2
            highlightRangeMode:      ListView.StrictlyEnforceRange
            highlightFollowsCurrentItem: true
            highlightMoveDuration:   (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 90 : 0

            cacheBuffer: (carouselContainer.cardW + carouselContainer.cardSpacing) * 3

            property bool isMoving: false
            onContentXChanged: {
                isMoving = true
                scrollStopTimer.restart()
            }

            Timer {
                id: scrollStopTimer
                interval: 160
                repeat: false
                onTriggered: cardList.isMoving = false
            }

            delegate: WallpaperCard {
                id: cardDelegate
            }
        }

        // Desplazamiento mediante rueda del mouse sobre todo el carrusel
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                var dx = wheel.angleDelta.x
                var dy = wheel.angleDelta.y
                if (dx === 0 && dy === 0) {
                    wheel.accepted = false
                    return
                }
                var goNext = Math.abs(dx) > Math.abs(dy) ? dx < 0 : dy < 0
                if (goNext) {
                    WallpaperConfig.nextItem()
                } else {
                    WallpaperConfig.prevItem()
                }
                wheel.accepted = true
            }
        }
    }
}
