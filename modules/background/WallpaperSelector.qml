import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import quickshell 1.0

PanelWindow {
    id: selectorWin

    function resolveFocusedScreen(): ShellScreen {
        if (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name && Quickshell.screens) {
            var found = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor.name)
            if (found) return found
        }
        return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null
    }

    property ShellScreen targetScreen: resolveFocusedScreen()
    screen: targetScreen ?? resolveFocusedScreen()

    Connections {
        target: HyprlandEvents
        function onFocusedMonChanged() {
            var res = selectorWin.resolveFocusedScreen()
            if (res && res !== selectorWin.targetScreen) {
                selectorWin.targetScreen = res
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
        Keys.onReturnPressed: WallpaperConfig.applyCurrent()
        Keys.onEnterPressed:  WallpaperConfig.applyCurrent()
        Keys.onEscapePressed: WallpaperConfig.closeSelector()

        // Clic fuera del carrusel cancela y cierra el selector
        MouseArea {
            anchors.fill: parent
            z: 0
            onClicked: WallpaperConfig.closeSelector()
        }
    }

    // Contenedor del Carrusel Flotante
    Item {
        id: carouselContainer
        z: 10
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(28, Math.round(parent.height * 0.055 + 20))

        readonly property real cardW: 218
        readonly property real cardSpacing: 16
        readonly property real totalRowWidth: 5 * cardW + 4 * cardSpacing // 1154px

        width: Math.min(parent.width - 48, totalRowWidth)
        height: 180

        opacity: WallpaperConfig.selectorActive ? 1.0 : 0.0
        transform: Translate {
            y: WallpaperConfig.selectorActive ? 0 : 36
            Behavior on y {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
            }
        }

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // Estado: cargando lista de wallpapers
        Item {
            anchors.centerIn: parent
            visible: WallpaperConfig.selectorItems.length === 0
            width: loadingRow.implicitWidth + 24
            height: 44

            Rectangle {
                anchors.fill: parent
                radius: 14
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.85)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                border.width: 1
            }

            RowLayout {
                id: loadingRow
                anchors.centerIn: parent
                spacing: 10

                Image {
                    width: 18; height: 18
                    sourceSize: Qt.size(18, 18)
                    source: Theme.iconsPath + "loading.svg"
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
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
            highlightMoveDuration:   240

            cacheBuffer: (carouselContainer.cardW + carouselContainer.cardSpacing) * 3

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
