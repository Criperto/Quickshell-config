import QtQuick
import CripertoShell 1.0

Rectangle {
    id: sw

    property bool checked: false
    property bool enabled: true
    property bool elastic: false
    property int pillWidth: elastic ? 40 : 38
    property int pillHeight: elastic ? 22 : 20
    property int animDuration: elastic ? 220 : 200

    signal toggled()

    width: pillWidth
    height: pillHeight
    radius: pillHeight / 2
    opacity: sw.enabled ? 1.0 : 0.45
    color: sw.checked
        ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, elastic ? 0.7 : 0.75)
        : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, elastic ? 0.35 : 0.4)

    Rectangle {
        id: thumb
        readonly property int margin: sw.elastic ? 4 : 3
        readonly property int baseSize: sw.pillHeight - margin * 2
        width: (sw.elastic && swMouse.pressed) ? baseSize + 5 : baseSize
        height: baseSize
        radius: baseSize / 2
        color: Theme.text
        anchors.verticalCenter: parent.verticalCenter
        x: sw.checked ? parent.width - width - margin : margin

        Behavior on x {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: sw.elastic ? 250 : sw.animDuration
                easing.type: sw.elastic ? Easing.OutBack : Easing.OutCubic
            }
        }
        Behavior on width {
            enabled: sw.elastic && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        id: swMouse
        anchors.fill: parent
        cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: sw.enabled
        onClicked: sw.toggled()
    }

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: sw.animDuration }
    }
}
