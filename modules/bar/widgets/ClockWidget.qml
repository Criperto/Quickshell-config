import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Text {
    id: clockBtn

    required property var modelData

    anchors.verticalCenter: parent.verticalCenter
    leftPadding: 7
    text: Qt.formatDateTime(clock.date, "hh:mm")
    color: Theme.text
    font { family: Theme.fontFamily; pixelSize: Math.max(10, Math.round(Theme.fontSizeTitleLarge * (BarStyleConfig.barHeight / 30.0))); bold: true }

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    Process {
        id: openCalendarProc
        command: ["qs", "ipc", "call", "panel", "sidepanelCalendar"]
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                ConfigAppState.select("datetime")
            }
        }
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                openCalendarProc.running = false
                openCalendarProc.running = true
            }
        }
    }
}
