import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: hf

    property var entry
    property string moduleId: ""
    property bool isSubheader: false

    width: parent ? parent.width : implicitWidth
    spacing: 0

    Item {
        Layout.fillWidth: true
        height: 8
    }

    Text {
        visible: !hf.isSubheader
        text: hf.entry ? (hf.entry.header || "") : ""
        color: Theme.accent
        font {
            pixelSize: Theme.fontSizeBodySecondary
            bold: true
            family: Theme.fontFamily
            capitalization: Font.AllUppercase
            letterSpacing: 1.2
        }
    }

    Rectangle {
        visible: !hf.isSubheader
        Layout.fillWidth: true
        height: 1
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
    }

    RowLayout {
        visible: hf.isSubheader
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            width: 3
            height: 12
            radius: 1.5
            color: Theme.accent
        }

        Text {
            text: hf.entry ? (hf.entry.subheader || "") : ""
            color: Theme.text
            Layout.fillWidth: true
            font {
                pixelSize: Theme.fontSizeSmall
                bold: true
                family: Theme.fontFamily
                letterSpacing: 0.5
            }
        }
    }

    Item {
        Layout.fillWidth: true
        height: hf.isSubheader ? 2 : 4
    }
}
