import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

RowLayout {
    required property string label
    Layout.fillWidth: true
    Layout.topMargin: 8
    Layout.bottomMargin: 4
    spacing: 8

    Rectangle {
        Layout.fillWidth: true; height: 1
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
    }
    Text {
        text: label
        color: Theme.muted
        font { pixelSize: 9; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 1.8; bold: true }
        elide: Text.ElideRight
        Layout.maximumWidth: 200
    }
    Rectangle {
        Layout.fillWidth: true; height: 1
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
    }
}
