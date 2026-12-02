import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    SectionDivider { label: I18n.t("lockscreen.editor.wsec.sys_sensor", "System Sensor") }

    Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: [
                { id: "wifi",      label: I18n.t("lockscreen.editor.wsec.sen_wifi", "Network / Wi-Fi") },
                { id: "bluetooth", label: I18n.t("lockscreen.editor.wsec.sen_bt", "Bluetooth") },
                { id: "battery",   label: I18n.t("lockscreen.editor.wsec.sen_bat", "Battery") },
                { id: "recording", label: I18n.t("lockscreen.editor.wsec.sen_rec", "Recording") },
                { id: "mic",       label: I18n.t("lockscreen.editor.wsec.sen_mic", "Microphone") },
                { id: "dnd",       label: I18n.t("lockscreen.editor.wsec.sen_dnd", "Do Not Disturb") },
                { id: "kbd",       label: I18n.t("lockscreen.editor.wsec.sen_kbd", "Keyboard Layout") }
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
