import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: cf

    property var entry
    property string moduleId: ""
    property string labelText: ""
    property var colorPickerPopup: null

    readonly property string val: {
        if (!cf.entry) return "#ffffff";
        var v = ConfigRegistry.getValue(cf.moduleId, cf.entry.key);
        return v === undefined ? (cf.entry.default ?? "#ffffff") : v;
    }

    width: parent ? parent.width : 0
    spacing: 4

    Text {
        text: cf.labelText
        color: Theme.text
        font {
            pixelSize: Theme.fontSizeBodySecondary
            family: Theme.fontFamily
            capitalization: Font.AllUppercase
            letterSpacing: 0.8
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 40
        radius: 8
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.06, 0.35)
        border.color: mouseArea.containsMouse ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            Item {
                width: 22
                height: 22
                Rectangle {
                    anchors.fill: parent
                    radius: 11
                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.25)
                }
                Rectangle {
                    anchors.fill: parent
                    radius: 11
                    color: cf.val
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.25)
                    border.width: 1
                }
            }

            Text {
                text: cf.val
                color: Theme.text
                Layout.fillWidth: true
                font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamilyMonospace }
            }
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (cf.colorPickerPopup && cf.entry)
                    cf.colorPickerPopup.open(cf.moduleId, cf.entry.key, cf.entry.label || cf.entry.key, cf.entry.alpha === true);
            }
        }

        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 100 }
        }
    }

    Text {
        visible: text !== ""
        text: cf.entry ? (cf.entry.help || cf.entry.comment || "") : ""
        color: Theme.muted
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
