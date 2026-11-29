pragma Singleton
import QtQuick
import CripertoShell 1.0

Item {
    id: clock

    property real t: 0.0
    property int fpsCap: 30
    property bool active: (typeof LockEnv !== "undefined") ? LockEnv.lockActive : true
    property real _lastT: 0.0

    readonly property bool running: active && LockEnv.animationsAllowed && LockEnv.needsContinuousClock

    onRunningChanged: {
        if (running) reset()
    }

    FrameAnimation {
        id: frameAnim
        running: clock.running
        onTriggered: {
            var elapsed = frameAnim.elapsedTime
            if (clock.fpsCap > 0) {
                var minDelta = 1.0 / clock.fpsCap
                if (elapsed - clock._lastT < minDelta) return
            }
            clock._lastT = elapsed
            clock.t = elapsed
        }
    }

    function reset() {
        t = 0.0
        _lastT = 0.0
        if (typeof frameAnim.reset === "function") {
            frameAnim.reset()
        } else {
            frameAnim.running = false
            frameAnim.running = Qt.binding(function() { return clock.running })
        }
    }
}
