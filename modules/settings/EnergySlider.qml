// EnergySlider.qml — Slider interactivo reutilizable para la Config App.

import QtQuick
import quickshell 1.0

Item {
    id: root

    property real value: 0
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property string suffix: ""
    signal moved(real val)

    implicitWidth: 160
    implicitHeight: 24

    Rectangle {
        id: trackBg
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 4
        radius: 2
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(0, Math.min(parent.width, parent.width * ((root.value - root.from) / Math.max(1, (root.to - root.from)))))
            radius: 2
            color: Theme.accent
        }
    }

    Rectangle {
        id: thumb
        x: Math.max(0, Math.min(root.width - width, (root.width - width) * ((root.value - root.from) / Math.max(1, (root.to - root.from)))))
        anchors.verticalCenter: parent.verticalCenter
        width: 14; height: 14; radius: 7
        color: Theme.text
        border.color: Theme.accent
        border.width: 2
        scale: sliderArea.pressed ? 1.2 : (sliderArea.containsMouse ? 1.1 : 1.0)
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120 }
        }
    }

    MouseArea {
        id: sliderArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function updatePos(mouseX) {
            var ratio = Math.max(0, Math.min(1, mouseX / root.width))
            var rawVal = root.from + ratio * (root.to - root.from)
            if (root.stepSize > 0) {
                rawVal = Math.round(rawVal / root.stepSize) * root.stepSize
            }
            var clamped = Math.max(root.from, Math.min(root.to, rawVal))
            root.moved(clamped)
        }

        onPressed: updatePos(mouse.x)
        onPositionChanged: {
            if (pressed) updatePos(mouse.x)
        }
    }
}
