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
    implicitHeight: visible ? (col.implicitHeight + 8) : 0
    color: "transparent"
    border.color: "transparent"
    border.width: 0

    ColumnLayout {
        id: col

        spacing: 8

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 4
        }

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Image {
                width: 15
                height: 15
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
                    family: Theme.fontFamilyDisplay
                }

            }

        }

        // Filas label/value (layout suelto)
        Item {
            Layout.fillWidth: true
            implicitHeight: rowsCol.implicitHeight + 4

            ColumnLayout {
                id: rowsCol

                spacing: 5

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    leftMargin: 23
                    rightMargin: 4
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
