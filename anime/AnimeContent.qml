// AnimeContent.qml — Contenido de la tarjeta del browser de anime con diseño premium.
//
// Reutilizable en modo ventana (FloatingWindow) y modo panel (PanelWindow).
// Rediseñado con:
//   • Fondo de tarjeta con brillo de seguimiento del cursor en tiempo real (Mouse Tracker Glow).
//   • Header premium con ícono vectorizado, títulos limpios y botón cerrar interactivo (Easing.OutBack).
//   • Diseño alineado con los componentes del kitchen-sink-v2.qml.

import "."
import quickshell 1.0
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
                           GamemodeService.gamemodeActive ? 1.0 : 0.90)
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
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 300 } }
                layer.enabled: true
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

        // Mask shape for rounded corners
        Rectangle {
            id: topBlurMask
            anchors.fill: parent
            topLeftRadius:     root._tl
            topRightRadius:    root._tr
            bottomLeftRadius:  16
            bottomRightRadius: 16
            color: "white"
            visible: false
            layer.enabled: true
            layer.smooth: true
        }

        // 1. Capa de Blur recortada a las esquinas redondeadas
        Item {
            anchors.fill: parent
            layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: topBlurMask
            }

            Item {
                anchors.fill: parent
                clip: true

                // Backdrop blur
                ShaderEffectSource {
                    id: topBlurSrc
                    x: -64
                    y: -64
                    width: parent.width + 128
                    height: parent.height + 128
                    sourceItem: underLayer
                    sourceRect: Qt.rect(
                        Math.round(topFloatingPill.x - 64),
                        Math.round(topFloatingPill.y - 64),
                        Math.round(topFloatingPill.width + 128),
                        Math.round(topFloatingPill.height + 128)
                    )
                    live: !root.isResizing && !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                    visible: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                    hideSource: false
                    layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                    layer.smooth: true
                    layer.effect: MultiEffect {
                        blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                        blur: 1.0
                        blurMax: HyprlandConfig.quickshellBlurMax
                        saturation: 0.2
                    }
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

            layer.enabled: !GamemodeService.gamemodeActive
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
                        text: I18n.t("anime.header.title", "ANIME BROWSER")
                        color: Theme.text
                        font { pixelSize: 14; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 0.5 }
                    }
                    Text {
                        text: I18n.t("anime.header.subtitle", "Interactive Booru Artwork Explorer")
                        color: Theme.muted
                        font { pixelSize: 9; family: Theme.fontFamily }
                    }
                }

                Item { Layout.fillWidth: true }

                // Botón Cerrar con Rebote de Escala
                Rectangle {
                    id: closeBtn
                    implicitWidth: 32; implicitHeight: 32
                    radius: 9
                    color: closeMa.pressed
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                        : closeHov.hovered
                          ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                          : "transparent"
                    
                    scale: closeMa.pressed ? 0.90 : (closeHov.hovered ? 1.10 : 1.0)
                    
                    Behavior on color {
                        enabled: !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 } }
                    Behavior on scale {
                        enabled: !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

                    HoverHandler { id: closeHov }
                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "close.svg"
                        sourceSize.width: 18; sourceSize.height: 18
                        width: 18; height: 18
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: closeHov.hovered ? Theme.text : Theme.muted
                        }
                    }
                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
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

        // Mask shape for rounded corners
        Rectangle {
            id: bottomBlurMask
            anchors.fill: parent
            radius: 20
            color: "white"
            visible: false
            layer.enabled: true
            layer.smooth: true
        }

        // 1. Capa de Blur recortada a las esquinas redondeadas
        Item {
            anchors.fill: parent
            layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: bottomBlurMask
            }

            Item {
                anchors.fill: parent
                clip: true

                // Backdrop blur
                ShaderEffectSource {
                    id: bottomBlurSrc
                    x: -64
                    y: -64
                    width: parent.width + 128
                    height: parent.height + 128
                    sourceItem: underLayer
                    sourceRect: Qt.rect(
                        Math.round(bottomFloatingPill.x - 64),
                        Math.round(bottomFloatingPill.y - 64),
                        Math.round(bottomFloatingPill.width + 128),
                        Math.round(bottomFloatingPill.height + 128)
                    )
                    live: !root.isResizing && !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                    visible: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                    hideSource: false
                    layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                    layer.smooth: true
                    layer.effect: MultiEffect {
                        blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                        blur: 1.0
                        blurMax: HyprlandConfig.quickshellBlurMax
                        saturation: 0.2
                    }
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

            layer.enabled: !GamemodeService.gamemodeActive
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
