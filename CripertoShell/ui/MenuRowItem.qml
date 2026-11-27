import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

Item {
    id: rowRoot

    required property var menuWindow
    required property var menuLayout
    required property string actionId
    required property string iconSource
    required property string labelText
    property string shortcutText: ""
    property color iconBaseColor: Theme.text

    signal triggered()

    readonly property bool isItemActive: (rowMA.containsMouse || menuWindow.isItemHighlighted("standard", actionId)) && rowRoot.enabled

    opacity: enabled ? 1.0 : 0.4
    Layout.fillWidth: true
    Layout.preferredHeight: 34

    Rectangle {
        readonly property real baseRadius: rowRoot.menuWindow.highlightRadius
        readonly property bool isAtTop: parent.y <= 2 && rowRoot.menuLayout.height > 0
        readonly property bool isAtBottom: rowRoot.menuLayout.height > 0 && (parent.y + parent.height) >= (rowRoot.menuLayout.height - 2)

        topLeftRadius: isAtTop ? rowRoot.menuWindow.windowRadius : baseRadius
        topRightRadius: isAtTop ? rowRoot.menuWindow.windowRadius : baseRadius
        bottomLeftRadius: isAtBottom ? rowRoot.menuWindow.windowRadius : baseRadius
        bottomRightRadius: isAtBottom ? rowRoot.menuWindow.windowRadius : baseRadius

        color: rowRoot.isItemActive
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
            : "transparent"

        anchors {
            fill: parent
            leftMargin: 4
            rightMargin: 4
            topMargin: 2
            bottomMargin: 2
        }

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 80 }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 12

        Image {
            source: rowRoot.iconSource
            sourceSize: Qt.size(16, 16)
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            fillMode: Image.PreserveAspectFit
            layer.enabled: rowRoot.menuWindow.visible
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: rowRoot.isItemActive ? Theme.accent : rowRoot.iconBaseColor
            }
        }

        Item {
            id: textClip
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            readonly property bool overflows: primaryLabel.implicitWidth > textClip.width
            readonly property real gap: 24
            readonly property real stride: primaryLabel.implicitWidth + gap
            property real offset: 0

            SequentialAnimation on offset {
                running: textClip.overflows && rowRoot.isItemActive && rowRoot.visible && rowRoot.menuWindow.visible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                loops: Animation.Infinite
                PauseAnimation { duration: 1000 }
                NumberAnimation {
                    from: 0
                    to: -textClip.stride
                    duration: textClip.stride * 18
                    easing.type: Easing.Linear
                }
            }

            Connections {
                target: rowMA
                function onContainsMouseChanged() {
                    if (!rowMA.containsMouse)
                        textClip.offset = 0
                }
            }

            Text {
                id: primaryLabel
                x: textClip.offset
                anchors.verticalCenter: parent.verticalCenter
                text: rowRoot.labelText
                color: rowRoot.isItemActive ? Theme.accent : Theme.text
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
            }

            Text {
                x: textClip.offset + textClip.stride
                anchors.verticalCenter: parent.verticalCenter
                visible: textClip.overflows
                text: primaryLabel.text
                color: primaryLabel.color
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
            }
        }

        Text {
            text: rowRoot.shortcutText
            color: rowRoot.isItemActive ? Theme.accent : Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
        }
    }

    MouseArea {
        id: rowMA
        anchors.fill: parent
        hoverEnabled: parent.enabled
        cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            rowRoot.triggered()
            rowRoot.menuWindow.close()
        }
    }
}
