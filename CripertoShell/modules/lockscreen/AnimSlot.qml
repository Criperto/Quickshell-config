import QtQuick
import CripertoShell 1.0
import "."
import "widgets"

Item {
    id: slot

    property string key: ""
    property string cond: ""
    property var motion: ({ kind: "ease", duration: 150, type: Easing.InOutQuad, bezierCurve: [] })
    property int delayMs: 0
    property string scopeId: "@"
    property var extraCtx: null

    readonly property bool _condUsesTyping: Boolean(cond && (cond.indexOf("passwordLength") !== -1 || cond.indexOf("isTypingPassword") !== -1 || cond.indexOf("authState") !== -1))
    readonly property bool _condUsesSecond: Boolean(cond && (cond.indexOf("second") !== -1 || cond.indexOf("Second") !== -1 || cond.indexOf("dayProgress") !== -1))
    readonly property bool immediateCond: {
        var _ = (typeof LockStateStore !== "undefined") ? LockStateStore.values : null
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_condUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_condUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var evalCtx = extraCtx ? Object.assign({ scopeId: scopeId }, extraCtx) : { scopeId: scopeId }
        return LockExpressionEngine.evalCondition(cond, evalCtx)
    }

    property real activeTarget: 0.0

    Component.onCompleted: {
        activeTarget = immediateCond ? 1.0 : 0.0
    }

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
        motion: {
            var m = slot.motion || ({ kind: "ease", duration: 150, type: Easing.InOutQuad, bezierCurve: [] })
            if (m && m.kind === "spring") {
                return Object.assign({}, m, { epsilon: Math.min(0.0015, m.epsilon || 0.0015) })
            }
            return m
        }
        animated: LockEnv.animationsAllowed

        onRunningChanged: {
            if (typeof LockAnimSlots !== "undefined") {
                if (animVal.running) {
                    LockAnimSlots.runningCount++
                } else {
                    LockAnimSlots.runningCount = Math.max(0, LockAnimSlots.runningCount - 1)
                    LockAnimSlots.animTick++
                }
            }
            if (!animVal.running) {
                slot.slotTick++
            }
        }
        onValueChanged: {
            slot.slotTick++
            if (typeof LockAnimSlots !== "undefined" && animVal.running) {
                LockAnimSlots.animTick++
            }
        }
    }

    Component.onDestruction: {
        if (animVal.running && typeof LockAnimSlots !== "undefined") {
            LockAnimSlots.runningCount = Math.max(0, LockAnimSlots.runningCount - 1)
        }
    }

    readonly property alias value: animVal.value
    readonly property alias running: animVal.running
    readonly property bool isSpring: Boolean(motion && motion.kind === "spring")
    property int slotTick: 0
}
