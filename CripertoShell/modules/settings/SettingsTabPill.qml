import QtQuick
import CripertoShell 1.0

Rectangle {
    id: tab

    property string label: ""
    property bool active: false
    property int labelPixelSize: Theme.fontSizeBody
    property bool scaleOnHover: true

    signal clicked()

    implicitHeight: 36
    radius: 10
    color: active
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.32)
        : tabMA.containsMouse
            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
    border.color: active
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
    border.width: 1
    scale: scaleOnHover ? (tabMA.pressed ? 0.96 : (tabMA.containsMouse ? 1.02 : 1.0)) : 1.0

    Behavior on scale {
        enabled: tab.scaleOnHover && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
    }
    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 100 }
    }

    Text {
        anchors.centerIn: parent
        text: tab.label
        color: tab.active ? Theme.text : Theme.muted
        font.pixelSize: tab.labelPixelSize
        font.family: Theme.fontFamily
        font.bold: tab.active
    }

    MouseArea {
        id: tabMA
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tab.clicked()
    }
}
