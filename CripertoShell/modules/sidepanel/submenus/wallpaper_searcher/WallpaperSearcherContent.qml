// WallpaperSearcherContent.qml — Submenú secreto del buscador de wallpapers para SidePanel.
//
// Gestionado íntegramente por SidePanel (posición, tamaño, animaciones y cierre).

import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets

Item {
    id: root
    clip: true

    signal closeRequested

    property bool isResizing: false
    readonly property real topBarHeight: topFloatingPill.height

    function focusInput() {
        if (searchInput) searchInput.focusInput()
    }

    onWidthChanged: {
        isResizing = true
        resizeDebounce.restart()
    }

    onHeightChanged: {
        isResizing = true
        resizeDebounce.restart()
    }

    Timer {
        id: resizeDebounce
        interval: 150
        repeat: false
        onTriggered: root.isResizing = false
    }

    focus: true

    Keys.onEscapePressed: root.closeRequested()

    Component.onCompleted: BooruService.ensureInitialFetch()

    TapHandler {
        onTapped: if (bottomPillLayout.editing) bottomPillLayout.editing = false
    }

    // Capa de contenido (bajo las píldoras flotantes)
    ClippingRectangle {
        id: underLayer
        anchors.fill: parent
        clip: true
        color: "transparent"

        BooruGrid {
            id: booruGrid
            anchors.fill: parent
            clip: true
            topPadding: topFloatingPill.height + 24
            bottomPadding: bottomFloatingPill.height + 28
            leftPadding: 12
            rightPadding: 12
            isResizing: root.isResizing
        }
    }

    // Panel superior flotante (píldora con header, fuentes y buscador)
    Item {
        id: topFloatingPill
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 12
        height: topPillLayout.implicitHeight + 20
        z: 100

        BlurPillBackdrop {
            targetPill: topFloatingPill
            sourceLayer: underLayer
            pillRadius: 16
            isResizing: root.isResizing
        }

        ColumnLayout {
            id: topPillLayout
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 10
            spacing: 8

            // Header con botón Volver, título y toggle NSFW
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 32
                    height: 32
                    radius: 10
                    color: backMa.containsPress
                        ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
                        : (backMa.containsMouse
                            ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08))

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: Theme.iconsPath + "chevron-left.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.text
                        }
                    }

                    MouseArea {
                        id: backMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }

                Image {
                    width: 20
                    height: 20
                    source: Theme.iconsPath + "image.svg"
                    sourceSize: Qt.size(20, 20)
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: I18n.t("wallpaper_searcher.header.title", "WALLPAPER SEARCHER")
                        color: Theme.text
                        font { pixelSize: 13; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 0.4 }
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: I18n.t("wallpaper_searcher.header.subtitle", "Interactive Online Wallpaper Explorer")
                        color: Theme.muted
                        font { pixelSize: 9; family: Theme.fontFamily }
                    }
                }

                // Toggle NSFW compacto
                RowLayout {
                    spacing: 6

                    Text {
                        text: I18n.t("wallpaper_searcher.toggle.nsfw", "NSFW")
                        color: BooruService.allowNsfw ? Theme.warning : Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            family: Theme.fontFamily
                            letterSpacing: 0.6
                            capitalization: Font.AllUppercase
                        }
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 150 }
                        }
                    }

                    Rectangle {
                        id: nsfwTrack
                        width: 38
                        height: 20
                        radius: 10
                        color: BooruService.allowNsfw
                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.70)
                            : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 220 }
                        }

                        Rectangle {
                            id: nsfwThumb
                            width: nsfwMouse.pressed ? 18 : 14
                            height: 14
                            radius: 7
                            color: Theme.text
                            anchors.verticalCenter: parent.verticalCenter
                            x: BooruService.allowNsfw ? parent.width - width - 3 : 3

                            Behavior on x {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                            }
                            Behavior on width {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                            }
                        }

                        MouseArea {
                            id: nsfwMouse
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                BooruService.allowNsfw = !BooruService.allowNsfw
                                BooruService.makeRequest(BooruService.currentTags, 1)
                            }
                        }
                    }
                }
            }

            // Chips de fuente (ancho completo)
            SourceChips {
                Layout.fillWidth: true
                onProviderChanged: BooruService.makeRequest(BooruService.currentTags, 1)
            }

            SearchInput {
                id: searchInput
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                z: 50
            }
        }
    }

    // Panel inferior flotante (píldora paginador)
    Item {
        id: bottomFloatingPill
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: 14
        width: bottomPillLayout.implicitWidth + 32
        height: bottomPillLayout.implicitHeight + 16
        z: 100

        BlurPillBackdrop {
            targetPill: bottomFloatingPill
            sourceLayer: underLayer
            pillRadius: 20
            isResizing: root.isResizing
        }

        Paginator {
            id: bottomPillLayout
            anchors.centerIn: parent
        }
    }
}
