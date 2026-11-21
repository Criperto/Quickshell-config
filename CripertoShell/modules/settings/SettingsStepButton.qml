import QtQuick
import CripertoShell 1.0

Rectangle {
    id: stp

    property string label: ""
    property bool enabled: true
    property int repeatInterval: 80

    signal clicked()

    implicitWidth: 30
    implicitHeight: 30
    radius: 8
    opacity: enabled ? 1.0 : 0.45
    color: stpMA.pressed
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
        : stpHov.hovered
            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
    border.width: 1
    scale: stpMA.pressed ? 0.92 : (stpHov.hovered ? 1.08 : 1.0)

    Behavior on scale {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
    }
    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 80 }
    }

    HoverHandler { id: stpHov }

    Timer {
        id: holdDelayTimer
        interval: 400
        repeat: false
        onTriggered: holdRepeatTimer.start()
    }
    Timer {
        id: holdRepeatTimer
        interval: stp.repeatInterval
        repeat: true
        onTriggered: stp.clicked()
    }

    Text {
        anchors.centerIn: parent
        text: stp.label
        color: Theme.text
        font.pixelSize: 16
        font.bold: true
        font.family: Theme.fontFamily
    }

    MouseArea {
        id: stpMA
        anchors.fill: parent
        enabled: stp.enabled
        cursorShape: stp.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: {
            stp.clicked();
            holdDelayTimer.restart();
        }
        onReleased: {
            holdDelayTimer.stop();
            holdRepeatTimer.stop();
        }
        onCanceled: {
            holdDelayTimer.stop();
            holdRepeatTimer.stop();
        }
    }
}
