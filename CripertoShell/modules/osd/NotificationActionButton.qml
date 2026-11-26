import QtQuick
import CripertoShell 1.0

Rectangle {
    id: root

    property string text: ""
    property int buttonHeight: 24
    property int horizontalPadding: 18
    property int buttonRadius: 8
    property color textColor: Theme.accent
    property int fontPixelSize: Theme.fontSizeBodySecondary
    property bool animatePressScale: true
    property bool flashOnClick: true

    signal clicked()

    height: root.buttonHeight
    width: label.implicitWidth + root.horizontalPadding
    radius: root.buttonRadius
    scale: (root.animatePressScale && ma.pressed) ? 0.94 : 1.0

    Behavior on scale {
        enabled: root.animatePressScale && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 250; easing.type: Easing.OutBack }
    }

    color: ma.pressed
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
        : (hov.containsMouse
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24))

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 100 }
    }

    Rectangle {
        id: flashRect
        anchors.fill: parent
        radius: root.buttonRadius
        color: Theme.accent
        opacity: 0
    }

    SequentialAnimation {
        id: flashAnim
        NumberAnimation { target: flashRect; property: "opacity"; to: 0.35; duration: 60 }
        NumberAnimation { target: flashRect; property: "opacity"; to: 0; duration: 200 }
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.textColor
        font {
            family: Theme.fontFamily
            pixelSize: root.fontPixelSize
            bold: true
        }
    }

    HoverHandler { id: hov }

    MouseArea {
        id: ma
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.flashOnClick && Theme.animationsEnabled && !GamemodeService.gamemodeActive)
                flashAnim.restart()
            root.clicked()
        }
    }
}
