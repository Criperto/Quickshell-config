import QtQuick
import CripertoShell 1.0

Rectangle {
    id: sw

    property bool checked: false
    property bool enabled: true
    signal toggled()

    width: 38
    height: 20
    radius: 10
    opacity: sw.enabled ? 1.0 : 0.45
    color: sw.checked
        ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
        : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)

    Rectangle {
        width: 14
        height: 14
        radius: 7
        color: Theme.text
        anchors.verticalCenter: parent.verticalCenter
        x: sw.checked ? parent.width - width - 3 : 3

        Behavior on x {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: sw.enabled
        onClicked: sw.toggled()
    }

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 180 }
    }
}
