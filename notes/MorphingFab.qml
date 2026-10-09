// MorphingFab.qml — Botón "+" que crea una nota directamente
import "."
import quickshell 1.0
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

ClippingRectangle {
    id: root
    signal newNoteRequested()

    width: 56
    height: 56
    radius: 16
    color: Theme.primary
    opacity: ma.containsMouse ? 0.92 : 1.0
    readonly property color contentColor: Theme.textOn(Theme.primary)

    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 120 }
    }

    Image {
        anchors.centerIn: parent
        width: 24
        height: 24
        source: Theme.iconsPath + "add.svg"
        sourceSize: Qt.size(24, 24)
        smooth: true
        mipmap: true
        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.contentColor
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.newNoteRequested()
    }
}
