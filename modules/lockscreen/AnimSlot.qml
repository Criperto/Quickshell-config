import QtQuick
import "."
import "widgets"

Item {
    id: slot

    property string key: ""
    property string cond: ""
    property var motion: ({ kind: "ease", duration: 150, type: Easing.InOutQuad, bezierCurve: [] })
    property int delayMs: 0
    property string scopeId: "@"

    readonly property bool immediateCond: {
        var _ = (typeof LockStateStore !== "undefined") ? LockStateStore.values : null
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        return LockExpressionEngine.evalCondition(cond, { scopeId: scopeId })
    }

    property real activeTarget: immediateCond ? 1.0 : 0.0

    Timer {
        id: delayTimer
        interval: Math.max(0, slot.delayMs)
        repeat: false
        onTriggered: {
            slot.activeTarget = slot.immediateCond ? 1.0 : 0.0
        }
    }

    onImmediateCondChanged: {
        if (slot.delayMs > 0 && LockEnv.animationsAllowed) {
            delayTimer.restart()
        } else {
            slot.activeTarget = slot.immediateCond ? 1.0 : 0.0
        }
    }

    AnimatedValue {
        id: animVal
        target: slot.activeTarget
        motion: slot.motion || ({ kind: "ease", duration: 150, type: Easing.InOutQuad, bezierCurve: [] })
        animated: LockEnv.animationsAllowed
    }

    readonly property alias value: animVal.value
}
