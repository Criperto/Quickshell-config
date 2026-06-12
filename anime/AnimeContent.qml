// AnimeContent.qml — Contenido de la tarjeta del browser de anime.
//
// Reutilizable en modo ventana (FloatingWindow) y modo panel (PanelWindow).
// squareSide: "" | "left" | "right"  — aplana las esquinas del lado de pantalla.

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

    focus: true

    Keys.onEscapePressed: root.closeRequested()

    TapHandler {
        onTapped: if (paginator.editing) paginator.editing = false
    }

    // ── Fondo de tarjeta con shadow ───────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        topLeftRadius:     root._tl
        topRightRadius:    root._tr
        bottomLeftRadius:  root._bl
        bottomRightRadius: root._br
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.06), 0.92)
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor:   "#B0000000"
            shadowBlur:    0.7
            shadowVerticalOffset: 10
            shadowHorizontalOffset: 0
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

        ColumnLayout {
            anchors {
                fill: parent
                margins: 14
            }
            spacing: 10

            // Header: emoji + título + close
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "🌸"
                    font.pixelSize: 22
                }
                Text {
                    text: "Anime"
                    color: Theme.text
                    font {
                        pixelSize: 16
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }
                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: 32; implicitHeight: 32
                    radius: 8
                    color: closeHov.hovered
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        : "transparent"
                    Behavior on color { ColorAnimation { duration: 100 } }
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

            ClippingRectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.max(0, Theme.surface.hsvValue - 0.02), 0.55)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                BooruGrid {
                    anchors.fill: parent
                    anchors.margins: 4
                }
            }

            Paginator {
                id: paginator
                Layout.fillWidth: true
                Layout.bottomMargin: 4
            }
        }
    }
}
