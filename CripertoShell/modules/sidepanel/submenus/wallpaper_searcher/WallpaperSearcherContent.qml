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

    signal closeRequested

    property bool isResizing: false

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

    // ── Capa de contenido (bajo las píldoras flotantes) ──────────────────
    Item {
        id: underLayer
        anchors.fill: parent
        clip: true

        BooruGrid {
            id: booruGrid
            anchors.fill: parent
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

        // 1. Capa de Blur recortada a las esquinas redondeadas
        ClippingRectangle {
            id: topBlurBackdrop
            anchors.fill: parent
            radius: 16
            clip: true
            color: "transparent"
            visible: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

            ShaderEffectSource {
                id: topBlurSrc
                anchors.fill: parent
                sourceItem: underLayer
                sourceRect: {
                    if (!underLayer || underLayer.width <= 0 || underLayer.height <= 0 || topFloatingPill.width <= 0 || topFloatingPill.height <= 0) {
                        return Qt.rect(0, 0, 1, 1)
                    }
                    const p = topFloatingPill.mapToItem(underLayer, 0, 0)
                    const sx = Math.max(0, Math.round(p.x))
                    const sy = Math.max(0, Math.round(p.y))
                    const sw = Math.max(1, Math.min(Math.round(underLayer.width - sx), Math.round(topFloatingPill.width)))
                    const sh = Math.max(1, Math.min(Math.round(underLayer.height - sy), Math.round(topFloatingPill.height)))
                    return Qt.rect(sx, sy, sw, sh)
                }
                live: !root.isResizing && Theme.animationsEnabled && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                hideSource: false
                layer.enabled: topBlurBackdrop.visible
                layer.smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                    saturation: 0.2
                }
            }
        }

        // 2. Fondo de color, bordes y sombras
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled)
                ? Qt.hsva(Theme.surface.hsvHue,
                          Math.min(1, Theme.surface.hsvSaturation),
                          Math.min(1, Theme.surface.hsvValue + 0.05), 1.0)
                : Qt.hsva(Theme.surface.hsvHue,
                          Math.min(1, Theme.surface.hsvSaturation),
                          Math.min(1, Theme.surface.hsvValue + 0.05), 0.72)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            layer.enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 0.6
                shadowVerticalOffset: 8
            }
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
                        layer.enabled: true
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
                    layer.enabled: true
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

        // 1. Capa de Blur recortada a las esquinas redondeadas
        ClippingRectangle {
            id: bottomBlurBackdrop
            anchors.fill: parent
            radius: 20
            clip: true
            color: "transparent"
            visible: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

            ShaderEffectSource {
                id: bottomBlurSrc
                anchors.fill: parent
                sourceItem: underLayer
                sourceRect: {
                    if (!underLayer || underLayer.width <= 0 || underLayer.height <= 0 || bottomFloatingPill.width <= 0 || bottomFloatingPill.height <= 0) {
                        return Qt.rect(0, 0, 1, 1)
                    }
                    const p = bottomFloatingPill.mapToItem(underLayer, 0, 0)
                    const sx = Math.max(0, Math.round(p.x))
                    const sy = Math.max(0, Math.round(p.y))
                    const sw = Math.max(1, Math.min(Math.round(underLayer.width - sx), Math.round(bottomFloatingPill.width)))
                    const sh = Math.max(1, Math.min(Math.round(underLayer.height - sy), Math.round(bottomFloatingPill.height)))
                    return Qt.rect(sx, sy, sw, sh)
                }
                live: !root.isResizing && Theme.animationsEnabled && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                hideSource: false
                layer.enabled: bottomBlurBackdrop.visible
                layer.smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                    saturation: 0.2
                }
            }
        }

        // 2. Fondo de color, bordes y sombras
        Rectangle {
            anchors.fill: parent
            radius: 20
            color: (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled)
                ? Qt.hsva(Theme.surface.hsvHue,
                          Math.min(1, Theme.surface.hsvSaturation),
                          Math.min(1, Theme.surface.hsvValue + 0.05), 1.0)
                : Qt.hsva(Theme.surface.hsvHue,
                          Math.min(1, Theme.surface.hsvSaturation),
                          Math.min(1, Theme.surface.hsvValue + 0.05), 0.72)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            layer.enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 0.6
                shadowVerticalOffset: 8
            }
        }

        Paginator {
            id: bottomPillLayout
            anchors.centerIn: parent
        }
    }
}
