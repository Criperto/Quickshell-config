import QtQuick
import QtQuick.Effects
import CripertoShell 1.0

Item {
    id: root

    property string iconSource: ""
    property int iconSize: 16
    property size sourceSize: Qt.size(32, 32)
    property color iconColor: Theme.text
    property bool animateColor: false
    property bool effectEnabled: true

    signal clicked()

    implicitWidth: 28
    implicitHeight: 28

    Image {
        anchors.centerIn: parent
        source: root.iconSource
        width: root.iconSize
        height: root.iconSize
        sourceSize: root.sourceSize
        layer.enabled: root.effectEnabled && root.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            colorization: 1
            colorizationColor: root.iconColor
            Behavior on colorizationColor {
                enabled: root.animateColor && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 200 }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: root.clicked()
    }
}
