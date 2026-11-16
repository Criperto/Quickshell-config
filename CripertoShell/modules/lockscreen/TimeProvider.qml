pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    property var currentDate: new Date()
    readonly property bool active: (typeof LockEnv !== "undefined") ? LockEnv.lockActive : true

    onActiveChanged: {
        if (active) {
            root.currentDate = new Date()
            tick.interval = Math.max(10, 1000 - (Date.now() % 1000) + 5)
            tick.restart()
        } else {
            tick.stop()
        }
    }

    Timer {
        id: tick
        repeat: false
        running: root.active
        interval: Math.max(10, 1000 - (Date.now() % 1000) + 5)
        onTriggered: {
            if (!root.active) return
            root.currentDate = new Date()
            tick.interval = Math.max(10, 1000 - (Date.now() % 1000) + 5)
            tick.restart()
        }
    }
}
