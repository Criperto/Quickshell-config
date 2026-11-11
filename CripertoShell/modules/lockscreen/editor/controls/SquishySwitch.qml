import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

Rectangle {
    id: swRoot
    property string label: ""
    property bool checked: false
    signal toggled(bool val)

    Layout.fillWidth: true
    height: 34
    radius: 8
    color: swHover.hovered
        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
    border.width: 1

    HoverHandler { id: swHover }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10

        Text {
            text: swRoot.label
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            Layout.fillWidth: true
        }

        Rectangle {
            width: 42; height: 22; radius: 11
            color: swRoot.checked
                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.70)
                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 220 }
            }

            Rectangle {
                id: swThumb
                width: swMa.pressed ? 20 : 16
                height: 16; radius: 8
                color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
                x: swRoot.checked ? parent.width - width - 3 : 3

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
                id: swMa
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: swRoot.toggled(!swRoot.checked)
            }
        }
    }
}
