import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
Text {
    id: clockBtn

    required property var modelData

    anchors.verticalCenter: parent.verticalCenter
    leftPadding: 7
    text:  Qt.formatDateTime(clock.date, "hh:mm")
    color: Theme.text
    font { family: Theme.fontFamily; pixelSize: 16; bold: true }

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    Component.onCompleted: AppletManager.registerAnchor("calendar", clockBtn, modelData)
    Component.onDestruction: AppletManager.unregisterAnchor("calendar", clockBtn)

    MouseArea {
        anchors.fill: parent
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                ConfigAppState.select("datetime")
            }
        }
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                var p = parent.mapToItem(null, parent.width/2, 0)
                AppletManager.toggle("calendar", p.x, modelData)
            }
        }
    }
}
