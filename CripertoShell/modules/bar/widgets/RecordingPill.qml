// RecordingPill.qml — Píldora de estado y cronómetro de grabación en barra

import QtQuick
import CripertoShell 1.0

Rectangle {
    id: recordingPill

    property var widgetConfig: ({})
    property bool isVertical: false
    property bool barVisibleToUser: true
    property var mainBarRef: null

    readonly property int _effBarHeight: (mainBarRef && mainBarRef._effHeight > 0) ? mainBarRef._effHeight : BarStyleConfig.barHeight
    readonly property color pillColor: RecordingState.paused ? Theme.paused : Theme.recording
    readonly property color fgColor: Theme.textOn(pillColor)
    readonly property int pillThickness: Math.max(14, Math.round(recordingPill._effBarHeight * (20.0 / 30.0)))

    // dot + spacing + text + padding lateral
    readonly property int targetW: RecordingState.recording
        ? Math.ceil(recText.implicitWidth + recPillDot.width + 6 + (pillThickness * 0.9))
        : 0
    readonly property int targetH: RecordingState.recording
        ? Math.ceil(recText.implicitHeight + recPillDot.height + 4 + (pillThickness * 0.6))
        : 0

    visible: RecordingState.recording || opacity > 0.005 || (isVertical ? height > 0.5 : width > 0.5)
    width: isVertical
        ? Math.max(pillThickness, Math.min(recordingPill._effBarHeight - 2, Math.ceil(recText.implicitWidth + 6)))
        : targetW
    height: isVertical ? targetH : pillThickness
    implicitWidth: width
    implicitHeight: height
    clip: true
    antialiasing: true
    radius: Math.min(width, height) / 2

    color: pillColor
    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 200 }
    }

    Behavior on width {
        enabled: !recordingPill.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.5 }
    }
    Behavior on height {
        enabled: recordingPill.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.5 }
    }

    opacity: RecordingState.recording ? 1 : 0
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
    }

    Grid {
        anchors.centerIn: parent
        columns: recordingPill.isVertical ? 1 : 2
        spacing: recordingPill.isVertical ? 2 : 6
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        Rectangle {
            id: recPillDot
            width: Math.max(4, Math.round(recordingPill.pillThickness * 0.4))
            height: width
            radius: width / 2
            color: recordingPill.fgColor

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
            text: RecordingState.elapsedFormatted
            color: recordingPill.fgColor
            font {
                family: Theme.fontFamily
                pixelSize: recordingPill.isVertical
                    ? Math.max(8, Math.round(Theme.fontSizeBadge * (recordingPill._effBarHeight / 30.0)))
                    : Math.max(Theme.fontSizeCaption, Math.round(Theme.fontSizeBodySecondary * (recordingPill._effBarHeight / 30.0)))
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
