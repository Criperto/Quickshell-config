// WallpaperSearcherContent.qml — Contenido de la tarjeta del buscador de wallpapers con diseño premium.
//
// Reutilizable en modo ventana (FloatingWindow) y modo panel (PanelWindow).
// Rediseñado con:
//   • Fondo de tarjeta con brillo de seguimiento del cursor en tiempo real (Mouse Tracker Glow).
//   • Header premium con ícono vectorizado, títulos limpios y botón cerrar interactivo (Easing.OutBack).
//   • Diseño alineado con los componentes del kitchen-sink-v2.qml.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets

Item {
    id: root

    signal closeRequested

    // "" = ventana (todas redondeadas), "left" / "right" = panel lateral
    property string squareSide: ""

    readonly property real _r: squareSide === "" ? 0 : 20
    readonly property real _tl: squareSide === "left"  ? 0 : _r
    readonly property real _bl: squareSide === "left"  ? 0 : _r
    readonly property real _tr: squareSide === "right" ? 0 : _r
    readonly property real _br: squareSide === "right" ? 0 : _r

    property bool isResizing: false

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

    TapHandler {
        onTapped: if (bottomPillLayout.editing) bottomPillLayout.editing = false
    }

    // ── Capa de fondo y contenido (bajo los paneles flotantes) ───────────
    Item {
        id: underLayer
        anchors.fill: parent

        // ── Fondo de Card con Glow Dinámico y Efecto Vidrio (kitchen-sink-v2 style) ──
        Rectangle {
            id: bgCard
            anchors.fill: parent
            topLeftRadius:     root._tl
            topRightRadius:    root._tr
            bottomLeftRadius:  root._bl
            bottomRightRadius: root._br
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Math.min(1, Theme.surface.hsvValue + 0.05),
                           GamemodeService.gamemodeActive ? 1.0 : Theme.panelOpacity)
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor:   "#D0000000"
                shadowBlur:    0.8
                shadowVerticalOffset: 12
                shadowHorizontalOffset: 0
            }

            // Rastreador de Mouse para el brillo de fondo dinámico
            MouseArea {
                id: globalMouseTracker
                anchors.fill: parent
                hoverEnabled: true
                propagateComposedEvents: true
                acceptedButtons: Qt.NoButton // No bloquea los clicks
            }

            // Círculo de glow suave que sigue al cursor
            Rectangle {
                z: -1
                width: 320; height: 320; radius: 160
                x: globalMouseTracker.mouseX - 160
                y: globalMouseTracker.mouseY - 160
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.04)
                opacity: globalMouseTracker.containsMouse ? 1 : 0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 300 }
                }
                visible: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                layer.enabled: visible && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blurMax: HyprlandConfig.quickshellBlurMax
                    blur: 0.9
                }
            }
        }

        // ── Contenido (clip con radios por esquina) ───────────────────────────
        Rectangle {
            anchors.fill: parent
            topLeftRadius:     root._tl
            topRightRadius:    root._tr
            bottomLeftRadius:  root._bl
            bottomRightRadius: root._br
            color: "transparent"
            clip: true

            BooruGrid {
                id: booruGrid
                anchors.fill: parent
                topPadding: topFloatingPill.height + 12
                bottomPadding: bottomFloatingPill.height + 32
                leftPadding: 16
                rightPadding: 16
                isResizing: root.isResizing
            }
        }
    }

    // Panel superior flotante (píldora pegada arriba)
    Item {
        id: topFloatingPill
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 0
        anchors.leftMargin: 0
        anchors.rightMargin: 0
        height: topPillLayout.implicitHeight + 24
        z: 100

        // 1. Capa de Blur recortada a las esquinas (ClippingRectangle nativo, estilo ConfigApp)
        ClippingRectangle {
            id: topBlurBackdrop
            anchors.fill: parent
            topLeftRadius:     root._tl
            topRightRadius:    root._tr
            bottomLeftRadius:  16
            bottomRightRadius: 16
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
            topLeftRadius:     root._tl
            topRightRadius:    root._tr
            bottomLeftRadius:  16
            bottomRightRadius: 16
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
                shadowColor:   "#80000000"
                shadowBlur:    0.6
                shadowVerticalOffset: 8
            }
        }

        ColumnLayout {
            id: topPillLayout
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 12
            spacing: 8

            // Header Premium (Estilo kitchen-sink-v2.qml)
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 10

                Image {
                    width: 24; height: 24
                    source: Theme.iconsPath + "image.svg"
                    sourceSize: Qt.size(24, 24)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }

                ColumnLayout {
                    spacing: 0
                    Text {
                        text: I18n.t("wallpaper_searcher.header.title", "WALLPAPER SEARCHER")
                        color: Theme.text
                        font { pixelSize: 14; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 0.5 }
                    }
                    Text {
                        text: I18n.t("wallpaper_searcher.header.subtitle", "Interactive Online Wallpaper Explorer")
                        color: Theme.muted
                        font { pixelSize: 9; family: Theme.fontFamily }
                    }
                }
            }

            // Chips de fuente + toggle NSFW
            SourceChips {
                Layout.fillWidth: true
                onProviderChanged: BooruService.makeRequest(BooruService.currentTags, 1)
                onNsfwChanged:     BooruService.makeRequest(BooruService.currentTags, 1)
            }

            SearchInput {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                z: 50
            }
        }
    }

    // Panel inferior flotante (píldora)
    Item {
        id: bottomFloatingPill
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: 16
        width: bottomPillLayout.implicitWidth + 32
        height: bottomPillLayout.implicitHeight + 16
        z: 100

        // 1. Capa de Blur recortada a las esquinas redondeadas (ClippingRectangle nativo, estilo ConfigApp)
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
                shadowColor:   "#80000000"
                shadowBlur:    0.6
                shadowVerticalOffset: 8
            }
        }

        Paginator {
            id: bottomPillLayout
            anchors.centerIn: parent
        }
    }
}
