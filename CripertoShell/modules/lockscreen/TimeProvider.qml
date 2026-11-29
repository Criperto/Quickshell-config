pragma Singleton
import QtQuick
import Quickshell
import CripertoShell 1.0

Singleton {
    id: root

    property var currentDate: new Date()
    readonly property bool active: (typeof LockEnv !== "undefined") ? LockEnv.lockActive : true
    readonly property bool _secondsMode: (typeof LockEnv !== "undefined") ? !!LockEnv.needsSecondsTick : false

    function _nextInterval() {
        var now = Date.now()
        if (_secondsMode) {
            return Math.max(10, 1000 - (now % 1000) + 10)
        }
        return Math.max(100, 60000 - (now % 60000) + 25)
    }

    onActiveChanged: {
        if (active) {
            root.currentDate = new Date()
            tick.interval = root._nextInterval()
            tick.restart()
        } else {
            tick.stop()
        }
    }

    on_SecondsModeChanged: {
        if (active) {
            root.currentDate = new Date()
            tick.interval = root._nextInterval()
            tick.restart()
        }
    }

    Timer {
        id: tick
        repeat: false
        running: root.active
        interval: root._nextInterval()
        onTriggered: {
            if (!root.active) return
            root.currentDate = new Date()
            tick.interval = root._nextInterval()
            tick.restart()
        }
    }
}
