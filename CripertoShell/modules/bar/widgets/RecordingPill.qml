// RecordingPill.qml — Píldora de estado y cronómetro de grabación en barra

import QtQuick
import Quickshell.Widgets
import CripertoShell 1.0

ClippingRectangle {
    id: recordingPill

    property bool barVisibleToUser: true

    readonly property color pillColor: RecordingState.paused ? Theme.paused : Theme.recording
    readonly property color fgColor: Theme.textOn(pillColor)

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    height: Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
    radius: height / 2

    color: pillColor
    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 200 }
    }

    // dot + spacing + text + padding lateral
    readonly property int targetW: RecordingState.recording
        ? Math.ceil(recText.implicitWidth + recPillDot.width + 6 + (height * 0.9))
        : 0

    width: targetW
    Behavior on width {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
    }

    opacity: RecordingState.recording ? 1 : 0
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
    }

    Row {
        anchors.centerIn: parent
        spacing: 6

        Rectangle {
            id: recPillDot
            width: Math.max(4, Math.round(recordingPill.height * 0.4))
            height: width
            radius: width / 2
            color: recordingPill.fgColor
            anchors.verticalCenter: parent.verticalCenter

            SequentialAnimation on opacity {
                running: RecordingState.recording
                    && !RecordingState.paused
                    && recPillDot.visible
                    && (recPillDot.Window.window ? recPillDot.Window.window.visible : false)
                    && recordingPill.barVisibleToUser
                    && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                loops: Animation.Infinite
                NumberAnimation { to: 0.25; duration: 500 }
                NumberAnimation { to: 1.00; duration: 500 }
                onStopped: recPillDot.opacity = 1.0
            }
        }

        Text {
            id: recText
            anchors.verticalCenter: parent.verticalCenter
            text: RecordingState.elapsedFormatted
            color: recordingPill.fgColor
            font {
                family: Theme.fontFamily
                pixelSize: Math.max(Theme.fontSizeCaption, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0)))
                bold: true
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                ConfigAppState.select("recording")
            }
        }
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                SidePanelConfig.openWithSubmenu("recording")
            }
        }
    }
}
