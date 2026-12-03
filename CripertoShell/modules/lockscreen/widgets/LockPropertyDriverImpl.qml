import QtQuick
import CripertoShell 1.0
import "../LockFunctions.js" as LockFunctions

Item {
    id: driver

    property string propName: ""
    property real baseValue: 0.0
    property string expression: ""
    property bool isHovered: false
    property bool isPressed: false
    property var player: undefined
    property string scopeId: "@"
    property string objId: ""
    property string screenName: ""
    property real screenW: 0
    property real screenH: 0
    property bool isFocusedScreen: true
    property real monitorScale: 1.0
    property real displayScale: 1.0

    readonly property string tgKey: "__tg|" + (objId || "anon") + "|" + propName
    readonly property string cyKey: "__cy|" + (objId || "anon") + "|" + propName
    readonly property string stKey: "__st|" + (objId || "anon") + "|" + propName

    property var hostItem: null
    property var motionConfig: null
    readonly property var effectiveMotion: {
        if (motionConfig) return motionConfig
        var host = hostItem || parent
        if (host && typeof host.getMotion === "function") {
            var m = host.getMotion(propName)
            if (m) return m
        }
        var st = (typeof LockEnv !== "undefined") ? LockEnv.activeStateRef : null
        var meta = st ? (st.presetMeta || (st.currentPreset && st.currentPreset.meta)) : null
        if (meta && meta.motionDefaults) {
            var def = meta.motionDefaults[propName] || meta.motionDefaults["default"]
            if (def) return def
        }
        return null
    }

    // Parsing Reactivo & Compilación Memoizada de Expresiones
    readonly property var rawTokens: (expression && expression.trim() !== "") ? LockExpressionEngine.splitChained(expression) : []
    readonly property bool hasTokens: rawTokens.length > 0

    // Compila los tokens una sola vez en un objeto plano para evitar regex y allocaciones por frame
    readonly property var compiled: {
        if (!hasTokens) return null
        var once = null
        var hover = null
        var press = null
        var whenToken = null
        var toggle = null
        var cycle = null
        var stepToggle = null
        var random = null
        var wiggle = null
        var mathFunc = null
        var spin = null
        var add = null
        var pulse = null
        var osc = null
        var battery = null
        var audiovol = null
        var timeSecond = false
        var timeSecondSmooth = false
        var timeMinute = false
        var timeMinuteSmooth = false
        var timeHour = false
        var timeHourSmooth = false
        var timeHour24 = false
        var timeHour24Smooth = false
        var isAudioPlaying = null
        var follow = null
        var parsedTokens = []

        for (var i = 0; i < rawTokens.length; i++) {
            var tok = rawTokens[i]
            var p = LockExpressionEngine.parse(tok.expr)
            if (!p) {
                if (!mathFunc) {
                    mathFunc = { fn: "mathFunc", args: [], op: tok.op }
                    parsedTokens.push(mathFunc)
                }
                continue
            }
            var item = { fn: p.fn, args: p.args, op: tok.op }
            parsedTokens.push(item)

            if (p.fn === "follow" && !follow) follow = item
            else if ((p.fn === "once" || p.fn === "intro") && !once) once = item
            else if (p.fn === "hover" && !hover) hover = item
            else if (p.fn === "press" && !press) press = item
            else if ((p.fn === "when" || p.fn === "if") && !whenToken) whenToken = item
            else if (p.fn === "toggle" && !toggle) toggle = item
            else if (p.fn === "cycle" && !cycle) cycle = item
            else if (p.fn === "steptoggle" && !stepToggle) stepToggle = item
            else if (p.fn === "random" && !random) random = item
            else if (p.fn === "wiggle" && !wiggle) wiggle = item
            else if (p.fn === "spin" && !spin) spin = item
            else if (p.fn === "add" && !add) add = item
            else if (p.fn === "pulse" && !pulse) pulse = item
            else if (p.fn === "osc" && !osc) osc = item
            else if (p.fn === "battery" && !battery) battery = item
            else if (p.fn === "audiovol" && !audiovol) audiovol = item
            else if (p.fn === "timesecond") {
                timeSecond = true
                if (p.args && p.args.length > 0 && (p.args[0] === "true" || p.args[0] === "1")) timeSecondSmooth = true
            }
            else if (p.fn === "timeminute") {
                timeMinute = true
                if (p.args && p.args.length > 0 && (p.args[0] === "true" || p.args[0] === "1")) timeMinuteSmooth = true
            }
            else if (p.fn === "timehour") {
                timeHour = true
                if (p.args && p.args.length > 0 && (p.args[0] === "true" || p.args[0] === "1")) timeHourSmooth = true
            }
            else if (p.fn === "timehour24") {
                timeHour24 = true
                if (p.args && p.args.length > 0 && (p.args[0] === "true" || p.args[0] === "1")) timeHour24Smooth = true
            }
            else if (p.fn === "isaudioplaying") {
                isAudioPlaying = item
                if (tok.expr.indexOf("spin") !== -1 && !spin) {
                    var sDeg = parseFloat(p.args[0].replace(/[^0-9.-]/g, "") || "45")
                    spin = { fn: "spin", args: [String(sDeg)], op: tok.op }
                }
            }
            else if (!mathFunc) {
                mathFunc = item
            }
        }

        return {
            tokens: parsedTokens,
            isSingle: (parsedTokens.length === 1 && !hover && !press),
            follow: follow,
            once: once,
            hover: hover,
            press: press,
            whenToken: whenToken,
            toggle: toggle,
            cycle: cycle,
            stepToggle: stepToggle,
            random: random,
            wiggle: wiggle,
            mathFunc: mathFunc,
            spin: spin,
            add: add,
            pulse: pulse,
            osc: osc,
            battery: battery,
            audiovol: audiovol,
            timeSecond: timeSecond,
            timeSecondSmooth: timeSecondSmooth,
            timeMinute: timeMinute,
            timeMinuteSmooth: timeMinuteSmooth,
            timeHour: timeHour,
            timeHourSmooth: timeHourSmooth,
            timeHour24: timeHour24,
            timeHour24Smooth: timeHour24Smooth,
            isAudioPlaying: isAudioPlaying
        }
    }

    readonly property var evalContext: ({
        scopeId: driver.scopeId || "@",
        objId: driver.objId || "",
        isHovered: driver.isHovered,
        isPressed: driver.isPressed,
        baseValue: driver.baseValue,
        screenName: driver.screenName || "",
        screenW: driver.screenW > 0 ? driver.screenW : LockEnv.screenW,
        screenH: driver.screenH > 0 ? driver.screenH : LockEnv.screenH,
        surfaceW: driver.screenW > 0 ? driver.screenW : LockEnv.screenW,
        surfaceH: driver.screenH > 0 ? driver.screenH : LockEnv.screenH,
        aspectRatio: (driver.screenW > 0 && driver.screenH > 0) ? (driver.screenW / driver.screenH) : (LockEnv.screenH > 0 ? LockEnv.screenW / LockEnv.screenH : 1.7778),
        isPortrait: (driver.screenW > 0 && driver.screenH > 0) ? (driver.screenH > driver.screenW) : (LockEnv.screenH > LockEnv.screenW),
        isFocusedScreen: driver.isFocusedScreen,
        monitorScale: driver.monitorScale > 0 ? driver.monitorScale : 1.0,
        displayScale: driver.displayScale > 0 ? driver.displayScale : 1.0
    })

    function num(arg, fallback) {
        if (arg === undefined || arg === null || arg === "") return fallback
        var val = LockExpressionEngine.evalNode(arg, driver.evalContext)
        return (typeof val === "number" && isFinite(val)) ? val : fallback
    }

    readonly property bool _exprUsesTyping: Boolean(expression && (expression.indexOf("passwordLength") !== -1 || expression.indexOf("isTypingPassword") !== -1 || expression.indexOf("authState") !== -1))
    readonly property bool _exprUsesSecond: Boolean(expression && (expression.indexOf("second") !== -1 || expression.indexOf("Second") !== -1 || expression.indexOf("dayProgress") !== -1))
    readonly property bool _exprUsesAudio: Boolean(expression && /\b(?:audioPeak|audioBand|audioBands)\b/i.test(expression))
    readonly property bool _exprUsesAnimSlot: Boolean(expression && /\b(?:anim|morph)\s*\(/i.test(expression))
    readonly property var _animSlotDescs: (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined")
        ? LockAnimSlots.extractSlotDescriptors(driver.expression)
        : []
    readonly property bool _exprUsesContTime: Boolean(expression && /(?:\b(?:t|millisecond|millis|time)\b|\b(?:wave|pingpong|saw|triangle|stagger)\s*\(|\btime(?:Second|Minute|Hour|Hour24)\s*\(\s*(?:true|1)\s*\))/i.test(expression))
    readonly property bool _exprUsesProp: Boolean(expression && /\bprop\s*\(/i.test(expression))

    // Token Raíz: follow(expr, [motion])
    readonly property bool hasFollowToken: compiled !== null && compiled.follow !== null
    readonly property real followTargetVal: {
        if (!hasFollowToken || compiled.follow.args.length === 0) return baseValue
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        return num(compiled.follow.args[0], baseValue)
    }
    readonly property var followResolvedEasing: {
        if (!hasFollowToken) return LockExpressionEngine.resolveEasing(driver.effectiveMotion || "spring", driver.propName)
        if (compiled.follow.args.length > 1) {
            return LockExpressionEngine.resolveEasing(compiled.follow.args[1], driver.propName)
        }
        return LockExpressionEngine.resolveEasing(driver.effectiveMotion || "spring", driver.propName)
    }

    Loader {
        id: followAnimLoader
        active: LockEnv.animationsAllowed && driver.hasFollowToken
        sourceComponent: Component {
            AnimatedValue {
                target: driver.followTargetVal
                motion: driver.followResolvedEasing
                animated: LockEnv.animationsAllowed && driver.hasFollowToken
            }
        }
    }

    readonly property real followAnimatedVal: (driver.hasFollowToken && followAnimLoader.item) ? followAnimLoader.item.value : driver.followTargetVal

    // Token de Transición Única / Intro (Once)
    readonly property bool hasOnceToken: compiled !== null && compiled.once !== null
    property real onceFrom: hasOnceToken && compiled.once.args.length > 0 ? num(compiled.once.args[0], baseValue) : baseValue
    property real onceTo: hasOnceToken && compiled.once.args.length > 1 ? num(compiled.once.args[1], baseValue) : baseValue
    property int onceDuration: hasOnceToken && compiled.once.args.length > 2 ? Math.round(num(compiled.once.args[2], 400)) : 400
    property int onceDelay: hasOnceToken && compiled.once.args.length > 3 ? Math.round(num(compiled.once.args[3], 0)) : 0
    readonly property var onceResolvedEasing: hasOnceToken && compiled.once.args.length > 4 ? LockExpressionEngine.resolveEasing(compiled.once.args[4], driver.propName) : LockExpressionEngine.resolveEasing("OutCubic", driver.propName)
    readonly property bool isOnceSpring: onceResolvedEasing && onceResolvedEasing.kind === "spring"

    property real onceEaseVal: onceFrom
    property real onceSpringTarget: onceFrom
    property bool _onceSpringBypass: false
    property bool _completed: false

    Loader {
        id: onceSpringLoader
        active: LockEnv.animationsAllowed && driver.hasOnceToken && driver.isOnceSpring
        sourceComponent: Component {
            AnimatedValue {
                target: driver.onceSpringTarget
                motion: driver.onceResolvedEasing
                animated: LockEnv.animationsAllowed && driver.hasOnceToken && driver.isOnceSpring && !driver._onceSpringBypass
            }
        }
    }

    Timer {
        id: onceSpringDelayTimer
        interval: Math.max(1, driver.onceDelay)
        repeat: false
        onTriggered: {
            driver._onceSpringBypass = false
            driver.onceSpringTarget = driver.onceTo
        }
    }

    SequentialAnimation {
        id: onceAnim
        running: false
        PauseAnimation { duration: Math.max(0, driver.onceDelay) }
        NumberAnimation {
            target: driver
            property: "onceEaseVal"
            from: driver.onceFrom
            to: driver.onceTo
            duration: Math.max(10, driver.onceDuration)
            easing.type: driver.onceResolvedEasing.type
            easing.bezierCurve: driver.onceResolvedEasing.bezierCurve
        }
    }

    readonly property real onceVal: hasOnceToken ? (isOnceSpring ? (onceSpringLoader.item ? onceSpringLoader.item.value : onceSpringTarget) : onceEaseVal) : baseValue

    function replayOnce() {
        if (hasOnceToken && LockEnv.animationsAllowed) {
            if (isOnceSpring) {
                onceSpringDelayTimer.stop()
                _onceSpringBypass = true
                onceSpringTarget = onceFrom
                onceSpringDelayTimer.restart()
            } else {
                onceEaseVal = onceFrom
                onceAnim.restart()
            }
        } else if (hasOnceToken) {
            _onceSpringBypass = false
            onceSpringTarget = onceTo
            onceEaseVal = onceTo
        }
        if (hasToggleToken) {
            if (toggleState !== false) toggleState = false
            LockStateStore.setDriverVar(tgKey, 0)
        }
        if (hasCycleToken) {
            if (cycleIndex !== 0) cycleIndex = 0
            LockStateStore.setDriverVar(cyKey, 0)
        }
        if (hasStepToggleToken) {
            if (stepAccumulator !== 0) stepAccumulator = 0
            LockStateStore.setDriverVar(stKey, 0)
        }
    }

    Component.onCompleted: {
        _completed = true
        replayOnce()
    }

    onExpressionChanged: {
        if (_completed) replayOnce()
    }

    // Token interactivo Hover
    readonly property bool hasHoverToken: compiled !== null && compiled.hover !== null
    property real hoverNormal: hasHoverToken && compiled.hover.args.length > 0 ? num(compiled.hover.args[0], (hasOnceToken ? onceTo : baseValue)) : (hasOnceToken ? onceTo : baseValue)
    property real hoverTarget: hasHoverToken && compiled.hover.args.length > 1 ? num(compiled.hover.args[1], ((hasOnceToken ? onceTo : baseValue) * 1.15)) : ((hasOnceToken ? onceTo : baseValue) * 1.15)
    property int hoverDuration: hasHoverToken && compiled.hover.args.length > 2 ? Math.round(num(compiled.hover.args[2], 200)) : 200
    readonly property var hoverResolvedEasing: hasHoverToken && compiled.hover.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.hover.args[3], driver.propName) : LockExpressionEngine.resolveEasing(driver.effectiveMotion || "OutCubic", driver.propName)

    // Token interactivo Press
    readonly property bool hasPressToken: compiled !== null && compiled.press !== null
    property real pressNormal: {
        if (!hasPressToken) return hasOnceToken ? onceTo : baseValue
        var args = compiled.press.args
        if (args.length > 1) return num(args[0], (hasOnceToken ? onceTo : baseValue))
        return hasHoverToken ? hoverNormal : (hasOnceToken ? onceTo : baseValue)
    }
    property real pressTarget: {
        if (!hasPressToken) return (hasOnceToken ? onceTo : baseValue) * 0.88
        var args = compiled.press.args
        if (args.length > 1) return num(args[1], ((hasOnceToken ? onceTo : baseValue) * 0.88))
        return num(args[0], ((hasOnceToken ? onceTo : baseValue) * 0.88))
    }
    property int pressDuration: hasPressToken && compiled.press.args.length > 2 ? Math.round(num(compiled.press.args[2], 80)) : 80
    readonly property var pressResolvedEasing: hasPressToken && compiled.press.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.press.args[3], driver.propName) : LockExpressionEngine.resolveEasing(driver.effectiveMotion || "OutQuad", driver.propName)

    // Cascada de Estados Interactivos (Press tiene prioridad sobre Hover)
    readonly property real interactiveTarget: {
        if (hasPressToken && driver.isPressed) return pressTarget
        if (hasHoverToken && driver.isHovered) return hoverTarget
        if (hasHoverToken) return hoverNormal
        if (hasPressToken) return pressNormal
        return hasOnceToken ? onceVal : baseValue
    }

    readonly property var interactiveMotion: {
        var isP = driver.hasPressToken && driver.isPressed
        var res = isP
            ? driver.pressResolvedEasing
            : (driver.hasHoverToken ? driver.hoverResolvedEasing : (driver.hasPressToken ? driver.pressResolvedEasing : ({ kind: "ease", duration: 200, type: Easing.OutCubic, bezierCurve: [] })))
        var dur = isP
            ? driver.pressDuration
            : (driver.hasHoverToken ? driver.hoverDuration : (driver.hasPressToken ? driver.pressDuration : 200))
        return Object.assign({}, res, { duration: dur })
    }

    Loader {
        id: interactiveAnimLoader
        active: LockEnv.animationsAllowed && (driver.hasHoverToken || driver.hasPressToken)
        sourceComponent: Component {
            AnimatedValue {
                target: driver.interactiveTarget
                motion: driver.interactiveMotion
                animated: LockEnv.animationsAllowed && (driver.hasHoverToken || driver.hasPressToken)
            }
        }
    }
    readonly property real interactiveAnimatedVal: ((driver.hasHoverToken || driver.hasPressToken) && interactiveAnimLoader.item) ? interactiveAnimLoader.item.value : driver.interactiveTarget

    // Tokens Condicionales, Interactivos y Generativos

    // Token Condicional Dinámico: when(cond, valTrue, valFalse, [duration], [easing]) / if(...)
    readonly property bool hasWhenToken: compiled !== null && compiled.whenToken !== null
    readonly property bool whenConditionSatisfied: {
        if (!hasWhenToken) return false
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        return LockExpressionEngine.evalCondition(compiled.whenToken.args[0], driver.evalContext)
    }
    property int whenDuration: hasWhenToken && compiled.whenToken.args.length > 3 ? Math.round(num(compiled.whenToken.args[3], 150)) : 150
    readonly property var whenResolvedEasing: hasWhenToken && compiled.whenToken.args.length > 4 ? LockExpressionEngine.resolveEasing(compiled.whenToken.args[4], driver.propName) : LockExpressionEngine.resolveEasing(driver.effectiveMotion || "InOutQuad", driver.propName)
    readonly property real whenTargetVal: {
        if (!hasWhenToken) return baseValue
        if (whenConditionSatisfied) {
            if (compiled.whenToken.args.length <= 1) return 1.0
        } else {
            if (compiled.whenToken.args.length <= 2) return baseValue
        }
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        var argStr = whenConditionSatisfied ? compiled.whenToken.args[1] : compiled.whenToken.args[2]
        return num(argStr, baseValue)
    }

    Loader {
        id: whenAnimLoader
        active: LockEnv.animationsAllowed && driver.hasWhenToken
        sourceComponent: Component {
            AnimatedValue {
                target: driver.whenTargetVal
                motion: Object.assign({}, driver.whenResolvedEasing, { duration: driver.whenDuration })
                animated: LockEnv.animationsAllowed && driver.hasWhenToken
            }
        }
    }
    readonly property real whenAnimatedVal: (driver.hasWhenToken && whenAnimLoader.item) ? whenAnimLoader.item.value : driver.whenTargetVal

    // Token interactivo Toggle: toggle(valA, valB, [duration], [easing])
    readonly property bool hasToggleToken: compiled !== null && compiled.toggle !== null
    property bool toggleState: hasToggleToken ? Boolean(LockStateStore.getDriverVar(tgKey)) : false
    property real toggleValA: hasToggleToken && compiled.toggle.args.length > 0 ? num(compiled.toggle.args[0], baseValue) : baseValue
    property real toggleValB: hasToggleToken && compiled.toggle.args.length > 1 ? num(compiled.toggle.args[1], baseValue * 1.2) : (baseValue * 1.2)
    property int toggleDuration: hasToggleToken && compiled.toggle.args.length > 2 ? Math.round(num(compiled.toggle.args[2], 150)) : 150
    readonly property var toggleResolvedEasing: hasToggleToken && compiled.toggle.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.toggle.args[3], driver.propName) : LockExpressionEngine.resolveEasing(driver.effectiveMotion || "InOutQuad", driver.propName)
    readonly property real toggleTargetVal: toggleState ? toggleValB : toggleValA

    Loader {
        id: toggleAnimLoader
        active: LockEnv.animationsAllowed && driver.hasToggleToken
        sourceComponent: Component {
            AnimatedValue {
                target: driver.toggleTargetVal
                motion: Object.assign({}, driver.toggleResolvedEasing, { duration: driver.toggleDuration })
                animated: LockEnv.animationsAllowed && driver.hasToggleToken
            }
        }
    }
    readonly property real toggleAnimatedVal: (driver.hasToggleToken && toggleAnimLoader.item) ? toggleAnimLoader.item.value : driver.toggleTargetVal

    // Token interactivo Cycle: cycle(v1, v2, v3, ...)
    readonly property bool hasCycleToken: compiled !== null && compiled.cycle !== null
    property int cycleIndex: hasCycleToken ? Math.round(LockStateStore.getDriverVar(cyKey)) : 0

    readonly property var cycleEasingInfo: {
        if (!hasCycleToken || compiled.cycle.args.length === 0) {
            return { count: 1, duration: 150, easing: LockExpressionEngine.resolveEasing(driver.effectiveMotion || "InOutQuad", driver.propName) }
        }
        var args = compiled.cycle.args
        var last = args[args.length - 1].trim()
        var isLastEasing = false
        if (last !== "" && isNaN(Number(last))) {
            var lower = last.toLowerCase().replace(/^["']|["']$/g, "")
            if (lower.startsWith("spring") || lower.startsWith("bezier") || lower.startsWith("cubic-bezier")
                || lower === "material" || lower === "standard" || lower === "decelerate" || lower === "accelerate" || lower === "emphasized"
                || lower === "linear" || lower === "sine" || lower === "easein" || lower === "easeout" || lower === "easeinout" || lower === "inout"
                || /^(?:in|out|inout)(?:quad|cubic|quart|quint|sine|expo|circ|back|bounce|elastic)$/.test(lower)) {
                isLastEasing = true
            }
        }
        var cnt = isLastEasing ? Math.max(1, args.length - 1) : args.length
        var easStr = isLastEasing ? last : (driver.effectiveMotion || "InOutQuad")
        return {
            count: cnt,
            duration: 150,
            easing: LockExpressionEngine.resolveEasing(easStr, driver.propName)
        }
    }

    readonly property int cycleCount: cycleEasingInfo.count
    readonly property real cycleTargetVal: {
        if (!hasCycleToken || compiled.cycle.args.length === 0) return baseValue
        var safeIdx = ((cycleIndex % cycleCount) + cycleCount) % cycleCount
        var parsedVal = num(compiled.cycle.args[safeIdx], baseValue)
        return (!isNaN(parsedVal) && isFinite(parsedVal)) ? parsedVal : baseValue
    }

    Loader {
        id: cycleAnimLoader
        active: LockEnv.animationsAllowed && driver.hasCycleToken
        sourceComponent: Component {
            AnimatedValue {
                target: driver.cycleTargetVal
                motion: Object.assign({}, driver.cycleEasingInfo.easing, { duration: driver.cycleEasingInfo.duration })
                animated: LockEnv.animationsAllowed && driver.hasCycleToken
            }
        }
    }
    readonly property real cycleAnimatedVal: (driver.hasCycleToken && cycleAnimLoader.item) ? cycleAnimLoader.item.value : driver.cycleTargetVal

    // Token interactivo StepToggle: steptoggle(step, max, [duration], [easing])
    readonly property bool hasStepToggleToken: compiled !== null && compiled.stepToggle !== null
    property real stepAccumulator: hasStepToggleToken ? LockStateStore.getDriverVar(stKey) : 0.0
    property real stepAmount: hasStepToggleToken && compiled.stepToggle.args.length > 0 ? num(compiled.stepToggle.args[0], 15.0) : 15.0
    property real stepMax: hasStepToggleToken && compiled.stepToggle.args.length > 1 ? num(compiled.stepToggle.args[1], 360.0) : 360.0

    property int stepDuration: {
        if (!hasStepToggleToken) return 150
        if (compiled.stepToggle.args.length > 2) {
            var a2 = compiled.stepToggle.args[2]
            var n = num(a2, -1)
            if (n >= 0) return Math.round(n)
        }
        return 150
    }
    readonly property var stepResolvedEasing: {
        if (!hasStepToggleToken) return LockExpressionEngine.resolveEasing(driver.effectiveMotion || "InOutQuad", driver.propName)
        var args = compiled.stepToggle.args
        if (args.length > 3) {
            return LockExpressionEngine.resolveEasing(args[3], driver.propName)
        }
        if (args.length > 2) {
            var a2 = args[2].trim()
            if (isNaN(Number(a2))) {
                return LockExpressionEngine.resolveEasing(a2, driver.propName)
            }
        }
        return LockExpressionEngine.resolveEasing(driver.effectiveMotion || "InOutQuad", driver.propName)
    }

    readonly property real stepTargetVal: baseValue + stepAccumulator

    Loader {
        id: stepAnimLoader
        active: LockEnv.animationsAllowed && driver.hasStepToggleToken
        sourceComponent: Component {
            AnimatedValue {
                target: driver.stepTargetVal
                motion: Object.assign({}, driver.stepResolvedEasing, { duration: driver.stepDuration })
                animated: LockEnv.animationsAllowed && driver.hasStepToggleToken
            }
        }
    }
    readonly property real stepAnimatedVal: (driver.hasStepToggleToken && stepAnimLoader.item) ? stepAnimLoader.item.value : driver.stepTargetVal

    // Alternar estados interactivos exclusivamente con tap confirmado (B7)
    property var tapSource: hostItem || parent

    function triggerTap() {
        if (hasToggleToken) {
            LockStateStore.flipDriverVar(tgKey)
        }
        if (hasCycleToken && cycleCount > 0) {
            LockStateStore.setDriverVar(cyKey, (cycleIndex + 1) % cycleCount)
        }
        if (hasStepToggleToken) {
            var nextStep = stepAccumulator + stepAmount
            if (stepMax > 0 && nextStep >= stepMax) {
                nextStep = 0
            }
            LockStateStore.setDriverVar(stKey, nextStep)
        }
    }

    Connections {
        target: LockStateStore
        enabled: driver.hasToggleToken || driver.hasCycleToken || driver.hasStepToggleToken
        function onDriverKeyChanged(key) {
            if (driver.hasToggleToken && key === driver.tgKey) {
                var nv = Boolean(LockStateStore.getDriverVar(driver.tgKey))
                if (driver.toggleState !== nv) driver.toggleState = nv
            } else if (driver.hasCycleToken && key === driver.cyKey) {
                var nc = Math.round(LockStateStore.getDriverVar(driver.cyKey))
                if (driver.cycleIndex !== nc) driver.cycleIndex = nc
            } else if (driver.hasStepToggleToken && key === driver.stKey) {
                var ns = LockStateStore.getDriverVar(driver.stKey)
                if (driver.stepAccumulator !== ns) driver.stepAccumulator = ns
            }
        }
        function onDriverResetEpochChanged() {
            if (driver.hasToggleToken) {
                var rv = Boolean(LockStateStore.getDriverVar(driver.tgKey))
                if (driver.toggleState !== rv) driver.toggleState = rv
            }
            if (driver.hasCycleToken) {
                var rc = Math.round(LockStateStore.getDriverVar(driver.cyKey))
                if (driver.cycleIndex !== rc) driver.cycleIndex = rc
            }
            if (driver.hasStepToggleToken) {
                var rs = LockStateStore.getDriverVar(driver.stKey)
                if (driver.stepAccumulator !== rs) driver.stepAccumulator = rs
            }
        }
    }

    Connections {
        target: driver.tapSource
        ignoreUnknownSignals: true
        function onDriverTapRequested() {
            driver.triggerTap()
        }
    }

    // Token Generativo: random(min, max, [intervalSec], [easing])
    readonly property bool hasRandomToken: compiled !== null && compiled.random !== null
    property real randomMin: hasRandomToken && compiled.random.args.length > 0 ? num(compiled.random.args[0], 0.0) : 0.0
    property real randomMax: hasRandomToken && compiled.random.args.length > 1 ? num(compiled.random.args[1], 1.0) : 1.0
    property real randomIntervalSec: {
        if (!hasRandomToken) return 1.0
        if (compiled.random.args.length > 2) {
            var a2 = compiled.random.args[2]
            var n = num(a2, -1)
            if (n >= 0) return n
        }
        return 1.0
    }
    readonly property var randomResolvedEasing: {
        if (!hasRandomToken) return null
        var args = compiled.random.args
        if (args.length > 3) {
            return LockExpressionEngine.resolveEasing(args[3], driver.propName)
        }
        if (args.length > 2) {
            var a2 = String(args[2]).trim()
            if (isNaN(Number(a2))) {
                return LockExpressionEngine.resolveEasing(a2, driver.propName)
            }
        }
        return null
    }

    property real randomTargetVal: (randomMin + randomMax) / 2.0

    Loader {
        id: randomAnimLoader
        active: LockEnv.animationsAllowed && driver.hasRandomToken && (driver.randomResolvedEasing !== null)
        sourceComponent: Component {
            AnimatedValue {
                target: driver.randomTargetVal
                motion: driver.randomResolvedEasing || ({ kind: "ease", duration: 150, type: Easing.InOutQuad, bezierCurve: [] })
                animated: LockEnv.animationsAllowed && driver.hasRandomToken && (driver.randomResolvedEasing !== null)
            }
        }
    }

    readonly property real randomVal: (driver.hasRandomToken && driver.randomResolvedEasing !== null && randomAnimLoader.item) ? randomAnimLoader.item.value : driver.randomTargetVal

    Timer {
        id: randomTimer
        interval: Math.max(50, Math.round(driver.randomIntervalSec * 1000))
        repeat: true
        running: driver.hasRandomToken && LockEnv.lockActive && !LockEnv.gamemodeActive && (driver.parent ? driver.parent.visible : true)
        onTriggered: {
            driver.randomTargetVal = LockExpressionEngine.randomRange(driver.randomMin, driver.randomMax)
        }
    }

    // Token Cinemático Orgánico: wiggle(freq, amp)
    readonly property bool hasWiggleToken: compiled !== null && compiled.wiggle !== null
    property real wiggleFreq: hasWiggleToken && compiled.wiggle.args.length > 0 ? num(compiled.wiggle.args[0], 2.0) : 2.0
    property real wiggleAmp: hasWiggleToken && compiled.wiggle.args.length > 1 ? num(compiled.wiggle.args[1], 10.0) : 10.0
    readonly property real wiggleVal: {
        if (!hasWiggleToken) return 0.0
        var rad = LockEnv.t * Math.max(0.001, wiggleFreq) * 2.0 * Math.PI
        var s = Math.sin(rad) * 0.53 + Math.sin(rad * 1.414 + 1.2) * 0.31 + Math.cos(rad * 0.618 + 2.4) * 0.16
        return s * wiggleAmp
    }

    // Token Matemático Anidable: clamp, lerp, map, sin, cos, min, max, etc.
    readonly property bool hasMathFuncToken: compiled !== null && compiled.mathFunc !== null
    readonly property real mathFuncVal: {
        if (!hasMathFuncToken) return baseValue
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        var r = LockExpressionEngine.evalNode(expression, driver.evalContext)
        return (typeof r === "number" && isFinite(r)) ? r : baseValue
    }

    // Tokens Cinemáticos y Sensores de Hardware

    // Spin
    readonly property bool hasSpinToken: compiled !== null && compiled.spin !== null
    property real spinDegPerSec: hasSpinToken && compiled.spin.args.length > 0 ? num(compiled.spin.args[0], 45.0) : 45.0
    readonly property real spinAngle: hasSpinToken ? ((LockEnv.t * spinDegPerSec) % 360) : 0.0

    // Add (Interval Stepper): add(step, [intervalSec], [easing])
    readonly property bool hasAddToken: compiled !== null && compiled.add !== null
    property real addStep: hasAddToken && compiled.add.args.length > 0 ? num(compiled.add.args[0], 1.0) : 1.0
    property real addIntervalSec: {
        if (!hasAddToken) return 1.0
        if (compiled.add.args.length > 1) {
            var a1 = compiled.add.args[1]
            var n = num(a1, -1)
            if (n >= 0) return n
        }
        return 1.0
    }
    readonly property var addResolvedEasing: {
        if (!hasAddToken) return null
        var args = compiled.add.args
        if (args.length > 2) {
            return LockExpressionEngine.resolveEasing(args[2], driver.propName)
        }
        if (args.length > 1) {
            var a1 = String(args[1]).trim()
            if (isNaN(Number(a1))) {
                return LockExpressionEngine.resolveEasing(a1, driver.propName)
            }
        }
        return null
    }

    property real addAccumulator: 0

    Loader {
        id: addAnimLoader
        active: LockEnv.animationsAllowed && driver.hasAddToken && (driver.addResolvedEasing !== null)
        sourceComponent: Component {
            AnimatedValue {
                target: driver.addAccumulator
                motion: driver.addResolvedEasing || ({ kind: "ease", duration: 150, type: Easing.InOutQuad, bezierCurve: [] })
                animated: LockEnv.animationsAllowed && driver.hasAddToken && (driver.addResolvedEasing !== null)
            }
        }
    }

    readonly property real addAnimatedVal: (driver.hasAddToken && driver.addResolvedEasing !== null && addAnimLoader.item) ? addAnimLoader.item.value : addAccumulator

    Timer {
        id: addTimer
        interval: Math.max(50, Math.round(driver.addIntervalSec * 1000))
        repeat: true
        running: driver.hasAddToken && LockEnv.lockActive && !LockEnv.gamemodeActive && (driver.parent ? driver.parent.visible : true)
        onTriggered: {
            driver.addAccumulator += driver.addStep
            if (driver.addAccumulator > 360000 || driver.addAccumulator < -360000) {
                driver.addAccumulator = driver.addAccumulator % 360
            }
        }
    }

    function calculatePingPong(t, minVal, maxVal, periodSec, easingStr, fallbackEase) {
        var p = periodSec > 0 ? periodSec : 2.0
        var u = (t % p) / p
        if (u < 0) u += 1.0
        var isReturn = (u >= 0.5)
        var progress = isReturn ? (u - 0.5) * 2.0 : u * 2.0
        var easeName = easingStr ? String(easingStr).trim().replace(/^["']|["']$/g, "") : fallbackEase
        var eased = LockFunctions.evaluateEase(easeName, progress)
        return isReturn ? (maxVal + eased * (minVal - maxVal)) : (minVal + eased * (maxVal - minVal))
    }

    // Pulse (Ping-Pong)
    readonly property bool hasPulseToken: compiled !== null && compiled.pulse !== null
    property real pulseMin: hasPulseToken && compiled.pulse.args.length > 0 ? num(compiled.pulse.args[0], 0.9) : 0.9
    property real pulseMax: hasPulseToken && compiled.pulse.args.length > 1 ? num(compiled.pulse.args[1], 1.1) : 1.1
    property real pulsePeriodSec: hasPulseToken && compiled.pulse.args.length > 2 ? num(compiled.pulse.args[2], 2.0) : 2.0
    readonly property string pulseEasingName: hasPulseToken && compiled.pulse.args.length > 3 ? String(compiled.pulse.args[3]).trim().replace(/^["']|["']$/g, "") : "InOutSine"
    readonly property real pulseVal: hasPulseToken ? calculatePingPong(LockEnv.t, pulseMin, pulseMax, pulsePeriodSec, pulseEasingName, "InOutSine") : pulseMin

    // Osc (Pendulum Swing)
    readonly property bool hasOscToken: compiled !== null && compiled.osc !== null
    property real oscMin: hasOscToken && compiled.osc.args.length > 0 ? num(compiled.osc.args[0], -15.0) : -15.0
    property real oscMax: hasOscToken && compiled.osc.args.length > 1 ? num(compiled.osc.args[1], 15.0) : 15.0
    property real oscPeriodSec: hasOscToken && compiled.osc.args.length > 2 ? num(compiled.osc.args[2], 3.0) : 3.0
    readonly property string oscEasingName: hasOscToken && compiled.osc.args.length > 3 ? String(compiled.osc.args[3]).trim().replace(/^["']|["']$/g, "") : "InOutQuad"
    readonly property real oscVal: hasOscToken ? calculatePingPong(LockEnv.t, oscMin, oscMax, oscPeriodSec, oscEasingName, "InOutQuad") : oscMin

    // Battery
    readonly property bool hasBatteryToken: compiled !== null && compiled.battery !== null
    property real batteryMin: hasBatteryToken && compiled.battery.args.length > 0 ? num(compiled.battery.args[0], 0.0) : 0.0
    property real batteryMax: hasBatteryToken && compiled.battery.args.length > 1 ? num(compiled.battery.args[1], 100.0) : 100.0
    readonly property real batteryPct: hasBatteryToken ? LockEnv.batteryPercentage : 0.0
    readonly property real batteryVal: hasBatteryToken ? (batteryMin + (Math.max(0, Math.min(100, batteryPct)) / 100.0) * (batteryMax - batteryMin)) : 0.0

    // Audio Volume
    readonly property bool hasAudioVolToken: compiled !== null && compiled.audiovol !== null
    property real audioVolMin: hasAudioVolToken && compiled.audiovol.args.length > 0 ? num(compiled.audiovol.args[0], 0.0) : 0.0
    property real audioVolMax: hasAudioVolToken && compiled.audiovol.args.length > 1 ? num(compiled.audiovol.args[1], 1.0) : 1.0
    readonly property real curAudioVol: hasAudioVolToken ? LockEnv.masterVolume : 0.0
    readonly property real audioVolVal: hasAudioVolToken ? (audioVolMin + curAudioVol * (audioVolMax - audioVolMin)) : 0.0

    // Time Hands
    readonly property bool hasTimeToken: compiled !== null && (compiled.timeSecond || compiled.timeMinute || compiled.timeHour || compiled.timeHour24)
    readonly property real timeSecondVal: {
        if (!hasTimeToken) return 0.0
        if (compiled.timeSecondSmooth) {
            var _t = LockEnv.t
            var d = new Date()
            return (d.getSeconds() + d.getMilliseconds() / 1000.0) * 6.0
        }
        return LockEnv.second * 6.0
    }
    readonly property real timeMinuteVal: {
        if (!hasTimeToken) return 0.0
        var m = LockEnv.minute
        var s = compiled.timeMinuteSmooth ? LockEnv.second : 0
        return (m + s / 60.0) * 6.0
    }
    readonly property real timeHourVal: {
        if (!hasTimeToken) return 0.0
        var h = LockEnv.hour
        var m = compiled.timeHourSmooth ? LockEnv.minute : 0
        var s = compiled.timeHourSmooth ? LockEnv.second : 0
        return ((h % 12) + m / 60.0 + s / 3600.0) * 30.0
    }
    readonly property real timeHour24Val: {
        if (!hasTimeToken) return 0.0
        var h = LockEnv.hour
        var m = compiled.timeHour24Smooth ? LockEnv.minute : 0
        var s = compiled.timeHour24Smooth ? LockEnv.second : 0
        return (h + m / 60.0 + s / 3600.0) * 15.0
    }

    // Resolución Final de Valor (Composición Dual: Estado + Cinemática)
    readonly property real calculatedValue: {
        if (!compiled || compiled.tokens.length === 0) return baseValue
        if (hasFollowToken) return followAnimatedVal

        var base = (hasHoverToken || hasPressToken) ? interactiveAnimatedVal : (hasToggleToken ? toggleAnimatedVal : (hasOnceToken ? onceVal : baseValue))

        // Caso 1: Única función declarada y es un generador absoluto directo
        if (compiled.isSingle) {
            var tok0 = compiled.tokens[0]
            var fn0 = tok0.fn
            if (fn0 === "once" || fn0 === "intro") return onceVal
            if (fn0 === "when" || fn0 === "if") return whenAnimatedVal
            if (fn0 === "toggle") return toggleAnimatedVal
            if (fn0 === "cycle") return cycleAnimatedVal
            if (fn0 === "steptoggle") return stepAnimatedVal
            if (fn0 === "random") return randomVal
            if (fn0 === "wiggle") return LockExpressionEngine.isAdditiveProperty(propName) ? (baseValue + wiggleVal) : wiggleVal
            if (compiled.mathFunc) return mathFuncVal
            if (fn0 === "pulse") return pulseVal
            if (fn0 === "osc") return LockExpressionEngine.isAdditiveProperty(propName) ? (baseValue + oscVal) : oscVal
            if (fn0 === "battery") return batteryVal
            if (fn0 === "audiovol") return audioVolVal
            if (fn0 === "spin") return (propName === "rotation") ? (baseValue + spinAngle) : spinAngle
            if (fn0 === "add") return LockExpressionEngine.isAdditiveProperty(propName) ? (baseValue + addAnimatedVal) : addAnimatedVal
            if (fn0 === "timesecond") return timeSecondVal
            if (fn0 === "timeminute") return timeMinuteVal
            if (fn0 === "timehour") return timeHourVal
            if (fn0 === "timehour24") return timeHour24Val
            if (fn0 === "isaudioplaying") {
                var isPlaying = LockEnv.isAudioPlaying
                var sub = isPlaying ? (tok0.args[0] || "1") : (tok0.args.length > 1 ? tok0.args[1] : "0")
                if (sub.indexOf("spin") !== -1) return (propName === "rotation") ? (baseValue + spinAngle) : spinAngle
                var n = num(sub, baseValue)
                return isNaN(n) ? baseValue : n
            }
        }

        // Caso 2: Composición multi-función (+, - o estados interactivos combinados)
        if (compiled.mathFunc && !hasWiggleToken && !hasSpinToken && !hasPulseToken && !hasOscToken && !hasAddToken && !hasWhenToken && !hasCycleToken && !hasStepToggleToken && !hasRandomToken && !hasHoverToken && !hasPressToken && !hasOnceToken && !hasToggleToken && !hasTimeToken && !hasBatteryToken && !hasAudioVolToken) {
            return mathFuncVal
        }

        var result = base
        var toks = compiled.tokens
        for (var i = 0; i < toks.length; i++) {
            var tok = toks[i]
            var fn = tok.fn
            // hover, press, once y toggle ya están fusionados en base si corresponde
            if (fn === "hover" || fn === "press" || fn === "once" || fn === "intro" || fn === "toggle") continue

            var delta = 0
            if (fn === "when" || fn === "if") {
                delta = whenAnimatedVal
            } else if (fn === "cycle") {
                delta = cycleAnimatedVal
            } else if (fn === "steptoggle") {
                delta = stepAnimatedVal
            } else if (fn === "random") {
                delta = randomVal
            } else if (fn === "wiggle") {
                delta = wiggleVal
            } else if (fn === "spin") {
                delta = spinAngle
            } else if (fn === "add") {
                delta = addAnimatedVal
            } else if (fn === "osc") {
                delta = oscVal
            } else if (fn === "pulse") {
                delta = pulseVal - ((pulseMin + pulseMax) / 2.0)
            } else if (fn === "battery") {
                delta = batteryVal
            } else if (fn === "audiovol") {
                delta = audioVolVal
            }

            if (tok.op === "-") {
                result -= delta
            } else {
                result += delta
            }
        }
        return result
    }

    readonly property bool isAnimating: {
        if (!hasTokens) return false
        if (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined" && LockAnimSlots.areDescsAnimating(driver._animSlotDescs, driver.scopeId || "@", driver.objId, driver.screenName)) return true
        if (hasFollowToken && followAnimLoader.item && followAnimLoader.item.running) return true
        if (hasOnceToken && (isOnceSpring ? (onceSpringLoader.item && onceSpringLoader.item.running) : onceAnim.running)) return true
        if ((hasHoverToken || hasPressToken) && interactiveAnimLoader.item && interactiveAnimLoader.item.running) return true
        if (hasWhenToken && whenAnimLoader.item && whenAnimLoader.item.running) return true
        if (hasToggleToken && toggleAnimLoader.item && toggleAnimLoader.item.running) return true
        if (hasCycleToken && cycleAnimLoader.item && cycleAnimLoader.item.running) return true
        if (hasStepToggleToken && stepAnimLoader.item && stepAnimLoader.item.running) return true
        if (hasRandomToken && randomResolvedEasing && randomAnimLoader.item && randomAnimLoader.item.running) return true
        if (hasAddToken && addResolvedEasing && addAnimLoader.item && addAnimLoader.item.running) return true
        if (hasWiggleToken && LockEnv.animationsAllowed) return true
        if (hasSpinToken && LockEnv.animationsAllowed) return true
        if (hasPulseToken && LockEnv.animationsAllowed) return true
        if (hasOscToken && LockEnv.animationsAllowed) return true
        return false
    }

    readonly property bool isSpringActive: {
        if (!hasTokens) return false
        if (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined" && LockAnimSlots.areDescsSpringAnimating(driver._animSlotDescs, driver.scopeId || "@", driver.objId, driver.screenName)) return true
        if (hasFollowToken && followAnimLoader.item && followAnimLoader.item.isSpring && followAnimLoader.item.running) return true
        if (hasOnceToken && isOnceSpring && onceSpringLoader.item && onceSpringLoader.item.running) return true
        if ((hasHoverToken || hasPressToken) && interactiveAnimLoader.item && interactiveAnimLoader.item.isSpring && interactiveAnimLoader.item.running) return true
        if (hasWhenToken && whenAnimLoader.item && whenAnimLoader.item.isSpring && whenAnimLoader.item.running) return true
        if (hasToggleToken && toggleAnimLoader.item && toggleAnimLoader.item.isSpring && toggleAnimLoader.item.running) return true
        if (hasCycleToken && cycleAnimLoader.item && cycleAnimLoader.item.isSpring && cycleAnimLoader.item.running) return true
        if (hasStepToggleToken && stepAnimLoader.item && stepAnimLoader.item.isSpring && stepAnimLoader.item.running) return true
        if (hasRandomToken && randomAnimLoader.item && randomAnimLoader.item.isSpring && randomAnimLoader.item.running) return true
        if (hasAddToken && addAnimLoader.item && addAnimLoader.item.isSpring && addAnimLoader.item.running) return true
        return false
    }

    readonly property bool hasExpression: compiled !== null && compiled.tokens.length > 0
    readonly property real value: (hasExpression && !LockEnv.gamemodeActive) ? calculatedValue : baseValue
}
