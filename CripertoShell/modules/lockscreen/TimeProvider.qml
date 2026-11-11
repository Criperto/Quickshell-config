pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    property var currentDate: new Date()

    Timer {
        id: tick
        repeat: false
        running: true
        interval: Math.max(10, 1000 - (Date.now() % 1000) + 5)
        onTriggered: {
            root.currentDate = new Date()
            tick.interval = Math.max(10, 1000 - (Date.now() % 1000) + 5)
            tick.restart()
        }
    }
}
