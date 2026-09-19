pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    property var currentDate: new Date()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.currentDate = new Date()
    }
}
