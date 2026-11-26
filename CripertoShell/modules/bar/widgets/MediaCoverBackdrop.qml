import QtQuick
import CripertoShell 1.0

Item {
    id: root

    property bool showDim: true
    property bool animateDim: false

    readonly property color _vignetteBase: Qt.rgba(
        MediaColors.accentColor.r * 0.60,
        MediaColors.accentColor.g * 0.60,
        MediaColors.accentColor.b * 0.60,
        0.90
    )
    readonly property color _vignetteSide: Qt.rgba(
        MediaColors.accentColor.r * 0.60,
        MediaColors.accentColor.g * 0.60,
        MediaColors.accentColor.b * 0.60,
        0.72
    )

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        visible: root.showDim
        opacity: (MediaColors.adaptiveOnAccent.r
                + MediaColors.adaptiveOnAccent.g
                + MediaColors.adaptiveOnAccent.b) < 1.5 ? 0.35 : 0
        Behavior on opacity {
            enabled: root.animateDim && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 200 }
        }
    }

    Rectangle {
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: parent.height * 0.65
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: root._vignetteBase }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
    Rectangle {
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
        height: parent.height * 0.605
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: root._vignetteBase }
        }
    }
    Rectangle {
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
        width: parent.width * 0.30
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: root._vignetteSide }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
    Rectangle {
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
        width: parent.width * 0.30
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: root._vignetteSide }
        }
    }
}
