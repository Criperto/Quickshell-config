import QtQuick
import quickshell 1.0
import ".."

Item {
    id: driver

    property string propName: ""
    property color baseColor: "#ffffff"
    property string expression: ""
    property bool isHovered: false
    property bool isPressed: false
    property var player: undefined
    property string scopeId: "@"
    property string objId: ""

    readonly property string tgKey: "__tg|" + (objId || "anon") + "|" + propName
    readonly property string cyKey: "__cy|" + (objId || "anon") + "|" + propName

    // ─────────────────────────────────────────────────────────────────────────
    // Parsing Reactivo & Compilación Memoizada de Expresiones de Color
    // ─────────────────────────────────────────────────────────────────────────
    readonly property var rawTokens: (expression && expression.trim() !== "") ? LockExpressionEngine.splitChained(expression) : []
    readonly property bool hasTokens: rawTokens.length > 0

    readonly property var compiled: {
        if (!hasTokens) return null
        var once = null
        var hover = null
        var press = null
        var whenToken = null
        var toggle = null
        var cycle = null
        var pulse = null
        var battery = null
        var isAudioPlaying = null
        var mix = null
        var parsedTokens = []

        for (var i = 0; i < rawTokens.length; i++) {
            var tok = rawTokens[i]
            var p = LockExpressionEngine.parse(tok.expr)
            if (!p) {
                // Puede ser un color directo como "#ff0055" o "accent"
                var directCol = tok.expr.trim()
                if (directCol !== "") {
                    parsedTokens.push({ fn: directCol, args: [], op: tok.op, isDirect: true })
                }
                continue
            }
            var item = { fn: p.fn, args: p.args, op: tok.op, isDirect: false }
            parsedTokens.push(item)

            if (p.fn === "mix" && !mix) mix = item
            else if ((p.fn === "once" || p.fn === "intro") && !once) once = item
            else if (p.fn === "hover" && !hover) hover = item
            else if (p.fn === "press" && !press) press = item
            else if ((p.fn === "when" || p.fn === "if") && !whenToken) whenToken = item
            else if (p.fn === "toggle" && !toggle) toggle = item
            else if (p.fn === "cycle" && !cycle) cycle = item
            else if (p.fn === "pulse" && !pulse) pulse = item
            else if (p.fn === "battery" && !battery) battery = item
            else if (p.fn === "isaudioplaying") isAudioPlaying = item
        }

        return {
            tokens: parsedTokens,
            isSingle: (parsedTokens.length === 1 && !hover && !press),
            mix: mix,
            once: once,
            hover: hover,
            press: press,
            whenToken: whenToken,
            toggle: toggle,
            cycle: cycle,
            pulse: pulse,
            battery: battery,
            isAudioPlaying: isAudioPlaying
        }
    }

    function num(arg, fallback) {
        if (arg === undefined || arg === null || arg === "") return fallback
        var val = LockExpressionEngine.evalNode(arg, driver)
        return (typeof val === "number" && isFinite(val)) ? val : fallback
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Token de Transición Única / Intro (Once)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool hasOnceToken: compiled !== null && compiled.once !== null
    property color onceFromColor: hasOnceToken && compiled.once.args.length > 0 ? ColorUtils.parseAnyColor(compiled.once.args[0]) : baseColor
    property color onceToColor: hasOnceToken && compiled.once.args.length > 1 ? ColorUtils.parseAnyColor(compiled.once.args[1]) : baseColor
    property int onceDuration: hasOnceToken && compiled.once.args.length > 2 ? Math.round(num(compiled.once.args[2], 400)) : 400
    property int onceDelay: hasOnceToken && compiled.once.args.length > 3 ? Math.round(num(compiled.once.args[3], 0)) : 0
    readonly property var onceResolvedEasing: hasOnceToken && compiled.once.args.length > 4 ? LockExpressionEngine.resolveEasing(compiled.once.args[4]) : LockExpressionEngine.resolveEasing("OutCubic")
    property color onceColorVal: hasOnceToken ? onceFromColor : baseColor

    SequentialAnimation {
        id: onceAnim
        running: false
        PauseAnimation { duration: Math.max(0, driver.onceDelay) }
        ColorAnimation {
            target: driver
            property: "onceColorVal"
            from: driver.onceFromColor
            to: driver.onceToColor
            duration: Math.max(10, driver.onceDuration)
            easing.type: driver.onceResolvedEasing.type
            easing.bezierCurve: driver.onceResolvedEasing.bezierCurve
        }
    }

    function replayOnce() {
        if (hasOnceToken && LockEnv.animationsAllowed) {
            onceColorVal = onceFromColor
            onceAnim.restart()
        } else if (hasOnceToken) {
            onceColorVal = onceToColor
        }
        LockStateStore.set(tgKey, 0, "@")
        LockStateStore.set(cyKey, 0, "@")
    }

    Component.onCompleted: replayOnce()
    onExpressionChanged: replayOnce()

    // ─────────────────────────────────────────────────────────────────────────
    // Tokens Interactivos: Hover y Press
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool hasHoverToken: compiled !== null && compiled.hover !== null
    property color hoverNormalColor: hasHoverToken && compiled.hover.args.length > 0 ? ColorUtils.parseAnyColor(compiled.hover.args[0]) : (hasOnceToken ? onceToColor : baseColor)
    property color hoverTargetColor: hasHoverToken && compiled.hover.args.length > 1 ? ColorUtils.parseAnyColor(compiled.hover.args[1]) : LockEnv.accent
    property int hoverDuration: hasHoverToken && compiled.hover.args.length > 2 ? Math.round(num(compiled.hover.args[2], 200)) : 200
    readonly property var hoverResolvedEasing: hasHoverToken && compiled.hover.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.hover.args[3]) : LockExpressionEngine.resolveEasing("OutCubic")

    readonly property bool hasPressToken: compiled !== null && compiled.press !== null
    property color pressNormalColor: {
        if (!hasPressToken) return hasOnceToken ? onceToColor : baseColor
        var args = compiled.press.args
        if (args.length > 1) return ColorUtils.parseAnyColor(args[0])
        return hasHoverToken ? hoverNormalColor : (hasOnceToken ? onceToColor : baseColor)
    }
    property color pressTargetColor: {
        if (!hasPressToken) return LockEnv.accent
        var args = compiled.press.args
        if (args.length > 1) return ColorUtils.parseAnyColor(args[1])
        return ColorUtils.parseAnyColor(args[0])
    }
    property int pressDuration: hasPressToken && compiled.press.args.length > 2 ? Math.round(num(compiled.press.args[2], 80)) : 80
    readonly property var pressResolvedEasing: hasPressToken && compiled.press.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.press.args[3]) : LockExpressionEngine.resolveEasing("OutQuad")

    readonly property color interactiveTargetColor: {
        if (hasPressToken && driver.isPressed) return pressTargetColor
        if (hasHoverToken && driver.isHovered) return hoverTargetColor
        if (hasHoverToken) return hoverNormalColor
        if (hasPressToken) return pressNormalColor
        return hasOnceToken ? onceColorVal : baseColor
    }

    property color interactiveAnimatedColor: interactiveTargetColor
    Binding {
        target: driver
        property: "interactiveAnimatedColor"
        value: driver.interactiveTargetColor
    }
    Behavior on interactiveAnimatedColor {
        enabled: LockEnv.animationsAllowed && (driver.hasHoverToken || driver.hasPressToken)
        ColorAnimation {
            duration: (driver.hasPressToken && driver.isPressed) ? driver.pressDuration : (driver.hasHoverToken ? driver.hoverDuration : 200)
            easing.type: (driver.hasPressToken && driver.isPressed) ? driver.pressResolvedEasing.type : driver.hoverResolvedEasing.type
            easing.bezierCurve: (driver.hasPressToken && driver.isPressed) ? driver.pressResolvedEasing.bezierCurve : driver.hoverResolvedEasing.bezierCurve
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Tokens Condicionales e Interactivos de Color
    // ─────────────────────────────────────────────────────────────────────────

    // Token Condicional Dinámico: when(cond, colA, colB, [duration], [easing]) / if(...)
    readonly property bool hasWhenToken: compiled !== null && compiled.whenToken !== null
    readonly property bool whenConditionSatisfied: hasWhenToken ? LockExpressionEngine.evalCondition(compiled.whenToken.args[0], driver) : false
    property color whenColorTrue: hasWhenToken && compiled.whenToken.args.length > 1 ? ColorUtils.parseAnyColor(compiled.whenToken.args[1]) : LockEnv.accent
    property color whenColorFalse: hasWhenToken && compiled.whenToken.args.length > 2 ? ColorUtils.parseAnyColor(compiled.whenToken.args[2]) : baseColor
    property int whenDuration: hasWhenToken && compiled.whenToken.args.length > 3 ? Math.round(num(compiled.whenToken.args[3], 150)) : 150
    readonly property var whenResolvedEasing: hasWhenToken && compiled.whenToken.args.length > 4 ? LockExpressionEngine.resolveEasing(compiled.whenToken.args[4]) : LockExpressionEngine.resolveEasing("InOutQuad")
    readonly property color whenTargetColor: whenConditionSatisfied ? whenColorTrue : whenColorFalse
    property color whenAnimatedColor: whenTargetColor
    Binding {
        target: driver
        property: "whenAnimatedColor"
        value: driver.whenTargetColor
    }
    Behavior on whenAnimatedColor {
        enabled: LockEnv.animationsAllowed && driver.hasWhenToken
        ColorAnimation {
            duration: driver.whenDuration
            easing.type: driver.whenResolvedEasing.type
            easing.bezierCurve: driver.whenResolvedEasing.bezierCurve
        }
    }

    // Token interactivo Toggle: toggle(colA, colB, [duration], [easing])
    readonly property bool hasToggleToken: compiled !== null && compiled.toggle !== null
    readonly property bool toggleState: Boolean(LockStateStore.get(tgKey, "@"))
    property color toggleColorA: hasToggleToken && compiled.toggle.args.length > 0 ? ColorUtils.parseAnyColor(compiled.toggle.args[0]) : baseColor
    property color toggleColorB: hasToggleToken && compiled.toggle.args.length > 1 ? ColorUtils.parseAnyColor(compiled.toggle.args[1]) : LockEnv.accent
    property int toggleDuration: hasToggleToken && compiled.toggle.args.length > 2 ? Math.round(num(compiled.toggle.args[2], 150)) : 150
    readonly property var toggleResolvedEasing: hasToggleToken && compiled.toggle.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.toggle.args[3]) : LockExpressionEngine.resolveEasing("InOutQuad")
    readonly property color toggleTargetColor: toggleState ? toggleColorB : toggleColorA
    property color toggleAnimatedColor: toggleTargetColor
    Binding {
        target: driver
        property: "toggleAnimatedColor"
        value: driver.toggleTargetColor
    }
    Behavior on toggleAnimatedColor {
        enabled: LockEnv.animationsAllowed && driver.hasToggleToken
        ColorAnimation {
            duration: driver.toggleDuration
            easing.type: driver.toggleResolvedEasing.type
            easing.bezierCurve: driver.toggleResolvedEasing.bezierCurve
        }
    }

    // Token interactivo Cycle: cycle(colA, colB, colC, ...)
    readonly property bool hasCycleToken: compiled !== null && compiled.cycle !== null
    readonly property int cycleIndex: Math.round(LockStateStore.get(cyKey, "@"))
    readonly property int cycleCount: hasCycleToken ? compiled.cycle.args.length : 1
    readonly property color cycleTargetColor: {
        if (!hasCycleToken || compiled.cycle.args.length === 0) return baseColor
        var safeIdx = ((cycleIndex % cycleCount) + cycleCount) % cycleCount
        return ColorUtils.parseAnyColor(compiled.cycle.args[safeIdx])
    }
    property color cycleAnimatedColor: cycleTargetColor
    Binding {
        target: driver
        property: "cycleAnimatedColor"
        value: driver.cycleTargetColor
    }
    Behavior on cycleAnimatedColor {
        enabled: LockEnv.animationsAllowed && driver.hasCycleToken
        ColorAnimation { duration: 150; easing.type: Easing.InOutQuad }
    }

    // Alternar estados interactivos exclusivamente con tap confirmado (B7)
    property var tapSource: parent

    function triggerTap() {
        if (hasToggleToken) {
            LockStateStore.flip(tgKey, "@")
        }
        if (hasCycleToken && cycleCount > 0) {
            LockStateStore.set(cyKey, (cycleIndex + 1) % cycleCount, "@")
        }
    }

    Connections {
        target: driver.tapSource
        ignoreUnknownSignals: true
        function onDriverTapRequested() {
            driver.triggerTap()
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Pulse (Ping-Pong entre dos colores)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool hasPulseToken: compiled !== null && compiled.pulse !== null
    property color pulseColorA: hasPulseToken && compiled.pulse.args.length > 0 ? ColorUtils.parseAnyColor(compiled.pulse.args[0]) : baseColor
    property color pulseColorB: hasPulseToken && compiled.pulse.args.length > 1 ? ColorUtils.parseAnyColor(compiled.pulse.args[1]) : LockEnv.accent
    property real pulsePeriodSec: hasPulseToken && compiled.pulse.args.length > 2 ? num(compiled.pulse.args[2], 2.0) : 2.0
    readonly property var pulseResolvedEasing: hasPulseToken && compiled.pulse.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.pulse.args[3]) : LockExpressionEngine.resolveEasing("InOutSine")
    property color pulseColorVal: pulseColorA

    SequentialAnimation {
        id: pulseAnim
        loops: Animation.Infinite
        running: driver.hasPulseToken && !LockEnv.gamemodeActive
        ColorAnimation {
            target: driver
            property: "pulseColorVal"
            to: driver.pulseColorB
            duration: Math.max(20, Math.round(driver.pulsePeriodSec * 500))
            easing.type: driver.pulseResolvedEasing.type
            easing.bezierCurve: driver.pulseResolvedEasing.bezierCurve
        }
        ColorAnimation {
            target: driver
            property: "pulseColorVal"
            to: driver.pulseColorA
            duration: Math.max(20, Math.round(driver.pulsePeriodSec * 500))
            easing.type: driver.pulseResolvedEasing.type
            easing.bezierCurve: driver.pulseResolvedEasing.bezierCurve
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Sensores de Hardware y Sistema: Batería y Reproductor
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool hasBatteryToken: compiled !== null && compiled.battery !== null
    property color batteryColorEmpty: hasBatteryToken && compiled.battery.args.length > 0 ? ColorUtils.parseAnyColor(compiled.battery.args[0]) : "#ff2222"
    property color batteryColorFull: hasBatteryToken && compiled.battery.args.length > 1 ? ColorUtils.parseAnyColor(compiled.battery.args[1]) : "#22ff44"
    readonly property real batteryPct: LockEnv.batteryPercentage
    readonly property color batteryColorVal: ColorUtils.interpolateColor(batteryColorEmpty, batteryColorFull, Math.max(0, Math.min(100, batteryPct)) / 100.0)

    readonly property bool hasAudioPlayingToken: compiled !== null && compiled.isAudioPlaying !== null
    readonly property bool isAudioPlayingActive: (hasAudioPlayingToken && LockEnv.isAudioPlaying)
    readonly property color audioPlayingColorVal: {
        if (!hasAudioPlayingToken) return baseColor
        var tok = compiled.isAudioPlaying
        var pCol = tok.args.length > 0 ? ColorUtils.parseAnyColor(tok.args[0]) : LockEnv.accent
        var sCol = tok.args.length > 1 ? ColorUtils.parseAnyColor(tok.args[1]) : baseColor
        return isAudioPlayingActive ? pCol : sCol
    }

    // Token de Mezcla Dinámica de Color: mix(colorA, colorB, t)
    readonly property bool hasMixToken: compiled !== null && compiled.mix !== null
    property color mixColorA: hasMixToken && compiled.mix.args.length > 0 ? ColorUtils.parseAnyColor(compiled.mix.args[0]) : baseColor
    property color mixColorB: hasMixToken && compiled.mix.args.length > 1 ? ColorUtils.parseAnyColor(compiled.mix.args[1]) : baseColor
    readonly property real mixFactor: hasMixToken && compiled.mix.args.length > 2 ? num(compiled.mix.args[2], 0.0) : 0.0
    readonly property color mixColorVal: hasMixToken ? ColorUtils.interpolateColor(mixColorA, mixColorB, mixFactor) : baseColor

    // ─────────────────────────────────────────────────────────────────────────
    // Resolución Final de Color
    // ─────────────────────────────────────────────────────────────────────────
    readonly property color calculatedValue: {
        if (!compiled || compiled.tokens.length === 0) return baseColor

        if (compiled.isSingle) {
            var tok0 = compiled.tokens[0]
            var fn0 = tok0.fn
            if (tok0.isDirect) return ColorUtils.parseAnyColor(fn0)
            if (fn0 === "mix") return mixColorVal
            if (fn0 === "once" || fn0 === "intro") return onceColorVal
            if (fn0 === "when" || fn0 === "if") return whenAnimatedColor
            if (fn0 === "toggle") return toggleAnimatedColor
            if (fn0 === "cycle") return cycleAnimatedColor
            if (fn0 === "pulse") return pulseColorVal
            if (fn0 === "battery") return batteryColorVal
            if (fn0 === "isaudioplaying") return audioPlayingColorVal
        }

        if (hasMixToken) return mixColorVal
        if (hasHoverToken || hasPressToken) return interactiveAnimatedColor
        if (hasToggleToken) return toggleAnimatedColor
        if (hasCycleToken) return cycleAnimatedColor
        if (hasWhenToken) return whenAnimatedColor
        if (hasOnceToken) return onceColorVal
        if (hasPulseToken) return pulseColorVal
        if (hasBatteryToken) return batteryColorVal
        if (hasAudioPlayingToken) return audioPlayingColorVal

        return baseColor
    }

    readonly property bool hasExpression: compiled !== null && compiled.tokens.length > 0
    readonly property color value: (hasExpression && !LockEnv.gamemodeActive) ? calculatedValue : baseColor
}
