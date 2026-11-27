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
    opacity: root.enabled ? 1.0 : Theme.disabledOpacity
    scale: btnTap.pressed && root.enabled ? 0.94 : 1.0

    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: Theme.animFast }
    }

    Behavior on scale {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
    }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: btnTap.pressed && root.enabled
            ? Theme.tint(Theme.text, Theme.ghostPress)
            : (btnHover.hovered && root.enabled
                ? Theme.tint(Theme.text, Theme.ghostHover)
                : "transparent")

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: Theme.animFast }
        }
    }

    Image {
        anchors.centerIn: parent
        source: root.iconSource
        width: root.iconSize
        height: root.iconSize
        sourceSize: root.sourceSize
        layer.enabled: root.effectEnabled && root.visible
        layer.effect: MultiEffect {
            colorization: 1
            colorizationColor: root.iconColor
            Behavior on colorizationColor {
                enabled: root.animateColor && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 200 }
            }
        }
    }

    HoverHandler {
        id: btnHover
        enabled: root.enabled
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    TapHandler {
        id: btnTap
        enabled: root.enabled
        onTapped: root.clicked()
    }
}
