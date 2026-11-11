import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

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
        precision: SystemClock.Minutes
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
                Quickshell.execDetached(["qs", "ipc", "call", "panel", "sidepanelCalendar"])
            }
        }
    }
}
