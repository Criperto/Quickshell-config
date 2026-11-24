import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    SectionDivider { label: "Sensor del Sistema" }

    Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: [
                { id: "wifi",      label: "Red / Wi-Fi" },
                { id: "bluetooth", label: "Bluetooth" },
                { id: "battery",   label: "Batería" },
                { id: "recording", label: "Grabación" },
                { id: "mic",       label: "Micrófono" },
                { id: "dnd",       label: "No Molestar" }
            ]
            delegate: Rectangle {
                id: kindChip
                required property var modelData
                readonly property bool isCur: (root.stateRef ? root.stateRef.statusKind : "wifi") === modelData.id
                height: 26
                implicitWidth: kindTxt.implicitWidth + 14
                radius: 6
                color: isCur ? Theme.accent : (kHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1

                HoverHandler { id: kHov }
                Text {
                    id: kindTxt
                    anchors.centerIn: parent
                    text: kindChip.modelData.label
                    color: kindChip.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 10; bold: kindChip.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.statusKind = kindChip.modelData.id
                    }
                }
            }
        }
    }
}
