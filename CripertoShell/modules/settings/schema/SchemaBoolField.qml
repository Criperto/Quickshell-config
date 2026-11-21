import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

Rectangle {
    id: bf

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property bool val: bf.entry ? ConfigRegistry.getValue(bf.moduleId, bf.entry.key) === true : false
    readonly property bool isDisabled: {
        if (!bf.entry || !bf.entry.disabledWhen) return false;
        var dw = bf.entry.disabledWhen;
        return ConfigRegistry.getValue(bf.moduleId, dw.key) === dw.equals;
    }

    opacity: isDisabled ? 0.45 : 1.0
    Behavior on opacity { enabled: Theme.animationsEnabled; NumberAnimation { duration: 150 } }

    width: parent ? parent.width : 0
    implicitHeight: 48
    radius: 8
    color: "transparent"
    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
    border.width: 1

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        cursorShape: bf.isDisabled ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: {
            if (bf.entry && !bf.isDisabled)
                ConfigRegistry.setValue(bf.moduleId, bf.entry.key, !bf.val);
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                text: bf.labelText
                color: Theme.text
                font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily }
            }

            Text {
                visible: text !== ""
                text: bf.entry ? (bf.entry.help || bf.entry.comment || "") : ""
                color: Theme.muted
                elide: Text.ElideRight
                Layout.fillWidth: true
                font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
            }
        }

        Rectangle {
            width: 40
            height: 22
            radius: 11
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            color: bf.val ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.7) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)

            Rectangle {
                width: (rowMouse.pressed || swMouse.pressed) ? 19 : 14
                height: 14
                radius: 7
                color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
                x: bf.val ? parent.width - width - 4 : 4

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
                id: swMouse
                anchors.fill: parent
                cursorShape: bf.isDisabled ? Qt.ArrowCursor : Qt.PointingHandCursor
                onClicked: {
                    if (bf.entry && !bf.isDisabled)
                        ConfigRegistry.setValue(bf.moduleId, bf.entry.key, !bf.val);
                }
            }

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 220 }
            }
        }
    }
}
