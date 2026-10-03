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
        var pulse = null
        var battery = null
        var isAudioPlaying = null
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

            if ((p.fn === "once" || p.fn === "intro") && !once) once = item
            else if (p.fn === "hover" && !hover) hover = item
            else if (p.fn === "press" && !press) press = item
            else if (p.fn === "pulse" && !pulse) pulse = item
            else if (p.fn === "battery" && !battery) battery = item
            else if (p.fn === "isaudioplaying") isAudioPlaying = item
        }

        return {
            tokens: parsedTokens,
            isSingle: (parsedTokens.length === 1 && !hover && !press),
            once: once,
            hover: hover,
            press: press,
            pulse: pulse,
            battery: battery,
            isAudioPlaying: isAudioPlaying
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Token de Transición Única / Intro (Once)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool hasOnceToken: compiled !== null && compiled.once !== null
    property color onceFromColor: hasOnceToken && compiled.once.args.length > 0 ? ColorUtils.parseAnyColor(compiled.once.args[0]) : baseColor
    property color onceToColor: hasOnceToken && compiled.once.args.length > 1 ? ColorUtils.parseAnyColor(compiled.once.args[1]) : baseColor
    property int onceDuration: hasOnceToken && compiled.once.args.length > 2 ? (parseInt(compiled.once.args[2]) || 400) : 400
    property int onceDelay: hasOnceToken && compiled.once.args.length > 3 ? (parseInt(compiled.once.args[3]) || 0) : 0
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
        if (hasOnceToken && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            onceColorVal = onceFromColor
            onceAnim.restart()
        } else if (hasOnceToken) {
            onceColorVal = onceToColor
        }
    }

    Component.onCompleted: replayOnce()
    onExpressionChanged: replayOnce()

    // ─────────────────────────────────────────────────────────────────────────
    // Tokens Interactivos: Hover y Press
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool hasHoverToken: compiled !== null && compiled.hover !== null
    property color hoverNormalColor: hasHoverToken && compiled.hover.args.length > 0 ? ColorUtils.parseAnyColor(compiled.hover.args[0]) : (hasOnceToken ? onceToColor : baseColor)
    property color hoverTargetColor: hasHoverToken && compiled.hover.args.length > 1 ? ColorUtils.parseAnyColor(compiled.hover.args[1]) : Theme.accent
    property int hoverDuration: hasHoverToken && compiled.hover.args.length > 2 ? (parseInt(compiled.hover.args[2]) || 200) : 200
    readonly property var hoverResolvedEasing: hasHoverToken && compiled.hover.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.hover.args[3]) : LockExpressionEngine.resolveEasing("OutCubic")

    readonly property bool hasPressToken: compiled !== null && compiled.press !== null
    property color pressNormalColor: {
        if (!hasPressToken) return hasOnceToken ? onceToColor : baseColor
        var args = compiled.press.args
        if (args.length > 1) return ColorUtils.parseAnyColor(args[0])
        return hasHoverToken ? hoverNormalColor : (hasOnceToken ? onceToColor : baseColor)
    }
    property color pressTargetColor: {
        if (!hasPressToken) return Theme.accent
        var args = compiled.press.args
        if (args.length > 1) return ColorUtils.parseAnyColor(args[1])
        return ColorUtils.parseAnyColor(args[0])
    }
    property int pressDuration: hasPressToken && compiled.press.args.length > 2 ? (parseInt(compiled.press.args[2]) || 80) : 80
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
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (driver.hasHoverToken || driver.hasPressToken)
        ColorAnimation {
            duration: (driver.hasPressToken && driver.isPressed) ? driver.pressDuration : (driver.hasHoverToken ? driver.hoverDuration : 200)
            easing.type: (driver.hasPressToken && driver.isPressed) ? driver.pressResolvedEasing.type : driver.hoverResolvedEasing.type
            easing.bezierCurve: (driver.hasPressToken && driver.isPressed) ? driver.pressResolvedEasing.bezierCurve : driver.hoverResolvedEasing.bezierCurve
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Pulse (Ping-Pong entre dos colores)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool hasPulseToken: compiled !== null && compiled.pulse !== null
    property color pulseColorA: hasPulseToken && compiled.pulse.args.length > 0 ? ColorUtils.parseAnyColor(compiled.pulse.args[0]) : baseColor
    property color pulseColorB: hasPulseToken && compiled.pulse.args.length > 1 ? ColorUtils.parseAnyColor(compiled.pulse.args[1]) : Theme.accent
    property real pulsePeriodSec: hasPulseToken && compiled.pulse.args.length > 2 ? (parseFloat(compiled.pulse.args[2]) || 2.0) : 2.0
    readonly property var pulseResolvedEasing: hasPulseToken && compiled.pulse.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.pulse.args[3]) : LockExpressionEngine.resolveEasing("InOutSine")
    property color pulseColorVal: pulseColorA

    SequentialAnimation {
        id: pulseAnim
        loops: Animation.Infinite
        running: driver.hasPulseToken && !GamemodeService.gamemodeActive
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
    readonly property real batteryPct: (hasBatteryToken && typeof BatteryState !== "undefined" && BatteryState.hasBattery) ? BatteryState.percentage : 85.0
    readonly property color batteryColorVal: ColorUtils.interpolateColor(batteryColorEmpty, batteryColorFull, Math.max(0, Math.min(100, batteryPct)) / 100.0)

    readonly property bool hasAudioPlayingToken: compiled !== null && compiled.isAudioPlaying !== null
    readonly property bool isAudioPlayingActive: (hasAudioPlayingToken && typeof MediaPlayerState !== "undefined" && !!MediaPlayerState.isPlaying)
    readonly property color audioPlayingColorVal: {
        if (!hasAudioPlayingToken) return baseColor
        var tok = compiled.isAudioPlaying
        var pCol = tok.args.length > 0 ? ColorUtils.parseAnyColor(tok.args[0]) : Theme.accent
        var sCol = tok.args.length > 1 ? ColorUtils.parseAnyColor(tok.args[1]) : baseColor
        return isAudioPlayingActive ? pCol : sCol
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Resolución Final de Color
    // ─────────────────────────────────────────────────────────────────────────
    readonly property color calculatedValue: {
        if (!compiled || compiled.tokens.length === 0) return baseColor

        if (compiled.isSingle) {
            var tok0 = compiled.tokens[0]
            var fn0 = tok0.fn
            if (tok0.isDirect) return ColorUtils.parseAnyColor(fn0)
            if (fn0 === "once" || fn0 === "intro") return onceColorVal
            if (fn0 === "pulse") return pulseColorVal
            if (fn0 === "battery") return batteryColorVal
            if (fn0 === "isaudioplaying") return audioPlayingColorVal
        }

        if (hasHoverToken || hasPressToken) return interactiveAnimatedColor
        if (hasOnceToken) return onceColorVal
        if (hasPulseToken) return pulseColorVal
        if (hasBatteryToken) return batteryColorVal
        if (hasAudioPlayingToken) return audioPlayingColorVal

        return baseColor
    }

    readonly property bool hasExpression: compiled !== null && compiled.tokens.length > 0
    readonly property color value: (hasExpression && !GamemodeService.gamemodeActive) ? calculatedValue : baseColor
}
