// SourceChips.qml — Row de chips para elegir proveedor + toggle NSFW.
//
// Estilo de pills tomado del kitchen-sink (radius = height/2; 22% alpha si
// activo / outline 45% si inactivo). Toggle switch idem.

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts

RowLayout {
    id: root
    spacing: 8

    signal providerChanged(string name)
    signal nsfwChanged(bool value)

    Repeater {
        model: BooruService.providerKeys
        delegate: Rectangle {
            required property string modelData
            readonly property bool active: BooruService.currentProvider === modelData

            implicitWidth:  chipText.implicitWidth + 24
            implicitHeight: 28
            radius: 14
            color: active
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                : chipHov.hovered
                  ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                  : "transparent"
            border.width: active ? 0 : 1
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)

            Behavior on color { ColorAnimation { duration: 120 } }

            HoverHandler { id: chipHov }

            Text {
                id: chipText
                anchors.centerIn: parent
                text: modelData
                color: parent.active ? Theme.accent : Theme.text
                font {
                    pixelSize: 12
                    bold: parent.active
                    family: Theme.fontFamily
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (!parent.active) {
                        BooruService.currentProvider = parent.modelData
                        root.providerChanged(parent.modelData)
                    }
                }
            }
        }
    }

    Item { Layout.fillWidth: true }

    // ── Toggle NSFW ───────────────────────────────────────────────────────────
    RowLayout {
        spacing: 8

        Text {
            text: "NSFW"
            color: BooruService.allowNsfw ? Theme.warning : Theme.muted
            font {
                pixelSize: 11
                bold: true
                family: Theme.fontFamily
                letterSpacing: 0.8
                capitalization: Font.AllUppercase
            }
            Behavior on color { ColorAnimation { duration: 150 } }
        }

        Rectangle {
            id: track
            width: 38; height: 20; radius: 10
            color: BooruService.allowNsfw
                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.75)
                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
            Behavior on color { ColorAnimation { duration: 200 } }

            Rectangle {
                width: 14; height: 14; radius: 7
                color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
                x: BooruService.allowNsfw ? parent.width - width - 3 : 3
                Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    BooruService.allowNsfw = !BooruService.allowNsfw
                    root.nsfwChanged(BooruService.allowNsfw)
                }
            }
        }
    }
}
