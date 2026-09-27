// SpecCard.qml — card reusable para mostrar specs en pares label/value.
// Usado por AboutThisPC. Estética: Nested Card L1 de kitchen-sink.

import "."

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import quickshell 1.0

Rectangle {
    id: card

    property string title: ""
    property string icon: "settings.svg"
    property var rows: [] // [{ label, value }]

    Layout.fillWidth: true
    implicitHeight: visible ? (col.implicitHeight + 20) : 0
    radius: 12
    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
    border.width: 1

    ColumnLayout {
        id: col

        spacing: 8

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 10
        }

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Image {
                width: 14
                height: 14
                source: Theme.iconsPath + card.icon
                sourceSize: Qt.size(24, 24)
                layer.enabled: true

                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: Theme.accent
                }

            }

            Text {
                Layout.fillWidth: true
                text: card.title
                color: Theme.text

                font {
                    pixelSize: 13
                    bold: true
                    family: Theme.fontFamily
                }

            }

        }

        // Filas label/value (Card L2 nested)
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: rowsCol.implicitHeight + 16
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.09), 0.25)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
            border.width: 1

            ColumnLayout {
                id: rowsCol

                spacing: 6

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 8
                }

                Repeater {
                    model: card.rows

                    delegate: RowLayout {
                        required property var modelData

                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            Layout.preferredWidth: 180
                            text: modelData.label || ""
                            color: Theme.muted
                            elide: Text.ElideRight

                            font {
                                pixelSize: 12
                                family: Theme.fontFamily
                            }

                        }

                        TextEdit {
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        sharedContextMenu.open(parent)
                                    }
                                }
                            }
                            Layout.fillWidth: true
                            text: modelData.value || "—"
                            color: Theme.text
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            selectedTextColor: Theme.text

                            font {
                                pixelSize: 12
                                family: Theme.fontFamilyMonospace
                            }

                            cursorDelegate: Component {
                                Rectangle {
                                    width: 3
                                    radius: 1.5
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                }

                            }

                        }

                    }

                }

            }

        }

    }

    ContextMenu {
        id: sharedContextMenu
    }
}
