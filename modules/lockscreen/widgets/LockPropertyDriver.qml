import QtQuick
import quickshell 1.0
import ".."

Item {
    id: driver

    property string propName: ""
    property real baseValue: 0.0
    property string expression: ""
    property bool isHovered: false
    property bool isPressed: false

    // ─────────────────────────────────────────────────────────────────────────
    // Parsing Reactivo & Compilación Memoizada de Expresiones
    // ─────────────────────────────────────────────────────────────────────────
    readonly property var rawTokens: (expression && expression.trim() !== "") ? LockExpressionEngine.splitChained(expression) : []
    readonly property bool hasTokens: rawTokens.length > 0

    // Compila los tokens una sola vez en un objeto plano para evitar regex y allocaciones por frame
    readonly property var compiled: {
        if (!hasTokens) return null
        var hover = null
        var press = null
        var spin = null
        var add = null
        var pulse = null
        var osc = null
        var battery = null
        var audiovol = null
        var timeSecond = false
        var timeMinute = false
        var timeHour = false
        var isAudioPlaying = null
        var parsedTokens = []

        for (var i = 0; i < rawTokens.length; i++) {
            var tok = rawTokens[i]
            var p = LockExpressionEngine.parse(tok.expr)
            if (!p) continue
            var item = { fn: p.fn, args: p.args, op: tok.op }
            parsedTokens.push(item)

            if (p.fn === "hover" && !hover) hover = item
            else if (p.fn === "press" && !press) press = item
            else if (p.fn === "spin" && !spin) spin = item
            else if (p.fn === "add" && !add) add = item
            else if (p.fn === "pulse" && !pulse) pulse = item
            else if (p.fn === "osc" && !osc) osc = item
            else if (p.fn === "battery" && !battery) battery = item
            else if (p.fn === "audiovol" && !audiovol) audiovol = item
            else if (p.fn === "timesecond") timeSecond = true
            else if (p.fn === "timeminute") timeMinute = true
            else if (p.fn === "timehour") timeHour = true
            else if (p.fn === "isaudioplaying") {
                isAudioPlaying = item
                if (tok.expr.indexOf("spin") !== -1 && !spin) {
                    var sDeg = parseFloat(p.args[0].replace(/[^0-9.-]/g, "") || "45")
                    spin = { fn: "spin", args: [String(sDeg)], op: tok.op }
                }
            }
        }

        return {
            tokens: parsedTokens,
            isSingle: (parsedTokens.length === 1 && !hover && !press),
            hover: hover,
            press: press,
            spin: spin,
            add: add,
            pulse: pulse,
            osc: osc,
            battery: battery,
            audiovol: audiovol,
            timeSecond: timeSecond,
            timeMinute: timeMinute,
            timeHour: timeHour,
            isAudioPlaying: isAudioPlaying
        }
    }

    // Token interactivo Hover
    readonly property bool hasHoverToken: compiled !== null && compiled.hover !== null
    property real hoverNormal: hasHoverToken && compiled.hover.args.length > 0 ? (parseFloat(compiled.hover.args[0]) ?? baseValue) : baseValue
    property real hoverTarget: hasHoverToken && compiled.hover.args.length > 1 ? (parseFloat(compiled.hover.args[1]) ?? (baseValue * 1.15)) : (baseValue * 1.15)
    property int hoverDuration: hasHoverToken && compiled.hover.args.length > 2 ? (parseInt(compiled.hover.args[2]) || 200) : 200
    property int hoverEasing: hasHoverToken && compiled.hover.args.length > 3 ? LockExpressionEngine.parseEasing(compiled.hover.args[3]) : Easing.OutCubic

    // Token interactivo Press
    readonly property bool hasPressToken: compiled !== null && compiled.press !== null
    property real pressNormal: {
        if (!hasPressToken) return baseValue
        var args = compiled.press.args
        if (args.length > 1) return (parseFloat(args[0]) ?? baseValue)
        return hasHoverToken ? hoverNormal : baseValue
    }
    property real pressTarget: {
        if (!hasPressToken) return baseValue * 0.88
        var args = compiled.press.args
        if (args.length > 1) return (parseFloat(args[1]) ?? (baseValue * 0.88))
        return (parseFloat(args[0]) ?? (baseValue * 0.88))
    }
    property int pressDuration: hasPressToken && compiled.press.args.length > 2 ? (parseInt(compiled.press.args[2]) || 80) : 80

    // Cascada de Estados Interactivos (Press tiene prioridad sobre Hover)
    readonly property real interactiveTarget: {
        if (hasPressToken && driver.isPressed) return pressTarget
        if (hasHoverToken && driver.isHovered) return hoverTarget
        if (hasHoverToken) return hoverNormal
        if (hasPressToken) return pressNormal
        return baseValue
    }

    property real interactiveAnimatedVal: interactiveTarget
    Binding {
        target: driver
        property: "interactiveAnimatedVal"
        value: driver.interactiveTarget
    }
    Behavior on interactiveAnimatedVal {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (driver.hasHoverToken || driver.hasPressToken)
        NumberAnimation {
            duration: (driver.hasPressToken && driver.isPressed) ? driver.pressDuration : (driver.hasHoverToken ? driver.hoverDuration : 200)
            easing.type: (driver.hasPressToken && driver.isPressed) ? Easing.OutQuad : (driver.hasHoverToken ? driver.hoverEasing : Easing.OutCubic)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Tokens Cinemáticos y Sensores de Hardware
    // ─────────────────────────────────────────────────────────────────────────

    // Spin
    readonly property bool hasSpinToken: compiled !== null && compiled.spin !== null
    property real spinDegPerSec: hasSpinToken && compiled.spin.args.length > 0 ? (parseFloat(compiled.spin.args[0]) || 45.0) : 45.0
    property real spinAngle: 0
    NumberAnimation {
        id: spinAnim
        target: driver
        property: "spinAngle"
        from: 0
        to: (driver.spinDegPerSec >= 0 ? 360 : -360)
        duration: Math.max(10, Math.round(360000 / Math.max(0.1, Math.abs(driver.spinDegPerSec))))
        loops: Animation.Infinite
        running: driver.hasSpinToken && !GamemodeService.gamemodeActive
    }

    // Add (Interval Stepper)
    readonly property bool hasAddToken: compiled !== null && compiled.add !== null
    property real addStep: hasAddToken && compiled.add.args.length > 0 ? (parseFloat(compiled.add.args[0]) || 1.0) : 1.0
    property real addIntervalSec: hasAddToken && compiled.add.args.length > 1 ? (parseFloat(compiled.add.args[1]) || 1.0) : 1.0
    property real addAccumulator: 0
    Timer {
        id: addTimer
        interval: Math.max(50, Math.round(driver.addIntervalSec * 1000))
        repeat: true
        running: driver.hasAddToken && !GamemodeService.gamemodeActive
        onTriggered: {
            driver.addAccumulator += driver.addStep
            if (driver.addAccumulator > 360000 || driver.addAccumulator < -360000) {
                driver.addAccumulator = driver.addAccumulator % 360
            }
        }
    }

    // Pulse (Ping-Pong)
    readonly property bool hasPulseToken: compiled !== null && compiled.pulse !== null
    property real pulseMin: hasPulseToken && compiled.pulse.args.length > 0 ? (parseFloat(compiled.pulse.args[0]) ?? 0.9) : 0.9
    property real pulseMax: hasPulseToken && compiled.pulse.args.length > 1 ? (parseFloat(compiled.pulse.args[1]) ?? 1.1) : 1.1
    property real pulsePeriodSec: hasPulseToken && compiled.pulse.args.length > 2 ? (parseFloat(compiled.pulse.args[2]) || 2.0) : 2.0
    property int pulseEasing: hasPulseToken && compiled.pulse.args.length > 3 ? LockExpressionEngine.parseEasing(compiled.pulse.args[3]) : Easing.InOutSine
    property real pulseVal: pulseMin
    SequentialAnimation {
        id: pulseAnim
        loops: Animation.Infinite
        running: driver.hasPulseToken && !GamemodeService.gamemodeActive
        NumberAnimation {
            target: driver
            property: "pulseVal"
            to: driver.pulseMax
            duration: Math.max(20, Math.round(driver.pulsePeriodSec * 500))
            easing.type: driver.pulseEasing
        }
        NumberAnimation {
            target: driver
            property: "pulseVal"
            to: driver.pulseMin
            duration: Math.max(20, Math.round(driver.pulsePeriodSec * 500))
            easing.type: driver.pulseEasing
        }
    }

    // Osc (Pendulum Swing)
    readonly property bool hasOscToken: compiled !== null && compiled.osc !== null
    property real oscMin: hasOscToken && compiled.osc.args.length > 0 ? (parseFloat(compiled.osc.args[0]) ?? -15.0) : -15.0
    property real oscMax: hasOscToken && compiled.osc.args.length > 1 ? (parseFloat(compiled.osc.args[1]) ?? 15.0) : 15.0
    property real oscPeriodSec: hasOscToken && compiled.osc.args.length > 2 ? (parseFloat(compiled.osc.args[2]) || 3.0) : 3.0
    property int oscEasing: hasOscToken && compiled.osc.args.length > 3 ? LockExpressionEngine.parseEasing(compiled.osc.args[3]) : Easing.InOutQuad
    property real oscVal: oscMin
    SequentialAnimation {
        id: oscAnim
        loops: Animation.Infinite
        running: driver.hasOscToken && !GamemodeService.gamemodeActive
        NumberAnimation {
            target: driver
            property: "oscVal"
            to: driver.oscMax
            duration: Math.max(20, Math.round(driver.oscPeriodSec * 500))
            easing.type: driver.oscEasing
        }
        NumberAnimation {
            target: driver
            property: "oscVal"
            to: driver.oscMin
            duration: Math.max(20, Math.round(driver.oscPeriodSec * 500))
            easing.type: driver.oscEasing
        }
    }

    // Battery
    readonly property bool hasBatteryToken: compiled !== null && compiled.battery !== null
    property real batteryMin: hasBatteryToken && compiled.battery.args.length > 0 ? (parseFloat(compiled.battery.args[0]) ?? 0.0) : 0.0
    property real batteryMax: hasBatteryToken && compiled.battery.args.length > 1 ? (parseFloat(compiled.battery.args[1]) ?? 100.0) : 100.0
    readonly property real batteryPct: (hasBatteryToken && typeof BatteryState !== "undefined" && BatteryState.hasBattery) ? BatteryState.percentage : 85.0
    readonly property real batteryVal: batteryMin + (Math.max(0, Math.min(100, batteryPct)) / 100.0) * (batteryMax - batteryMin)

    // Audio Volume
    readonly property bool hasAudioVolToken: compiled !== null && compiled.audiovol !== null
    property real audioVolMin: hasAudioVolToken && compiled.audiovol.args.length > 0 ? (parseFloat(compiled.audiovol.args[0]) ?? 0.0) : 0.0
    property real audioVolMax: hasAudioVolToken && compiled.audiovol.args.length > 1 ? (parseFloat(compiled.audiovol.args[1]) ?? 1.0) : 1.0
    readonly property real curAudioVol: (hasAudioVolToken && typeof AudioConfig !== "undefined" && AudioConfig.masterVolume !== undefined) ? AudioConfig.masterVolume : 0.7
    readonly property real audioVolVal: audioVolMin + curAudioVol * (audioVolMax - audioVolMin)

    // Time Hands
    readonly property bool hasTimeToken: compiled !== null && (compiled.timeSecond || compiled.timeMinute || compiled.timeHour)
    readonly property var curDate: hasTimeToken ? TimeProvider.currentDate : null
    readonly property real timeSecondVal: curDate ? (curDate.getSeconds() * 6.0) : 0.0
    readonly property real timeMinuteVal: curDate ? (curDate.getMinutes() * 6.0 + curDate.getSeconds() * 0.1) : 0.0
    readonly property real timeHourVal: curDate ? (((curDate.getHours() % 12)) * 30.0 + curDate.getMinutes() * 0.5) : 0.0

    // ─────────────────────────────────────────────────────────────────────────
    // Resolución Final de Valor (Composición Dual: Estado + Cinemática)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property real calculatedValue: {
        if (!compiled || compiled.tokens.length === 0) return baseValue

        var base = (hasHoverToken || hasPressToken) ? interactiveAnimatedVal : baseValue

        // Caso 1: Única función declarada y es un generador absoluto directo
        if (compiled.isSingle) {
            var tok0 = compiled.tokens[0]
            var fn0 = tok0.fn
            if (fn0 === "pulse") return pulseVal
            if (fn0 === "osc") return (propName === "rotation" || propName === "posX" || propName === "posY") ? (baseValue + oscVal) : oscVal
            if (fn0 === "battery") return batteryVal
            if (fn0 === "audiovol") return audioVolVal
            if (fn0 === "spin") return (propName === "rotation") ? (baseValue + spinAngle) : spinAngle
            if (fn0 === "add") return (propName === "rotation" || propName === "posX" || propName === "posY") ? (baseValue + addAccumulator) : addAccumulator
            if (fn0 === "timesecond") return timeSecondVal
            if (fn0 === "timeminute") return timeMinuteVal
            if (fn0 === "timehour") return timeHourVal
            if (fn0 === "isaudioplaying") {
                var isPlaying = (typeof MediaPlayerState !== "undefined" && !!MediaPlayerState.isPlaying)
                var sub = isPlaying ? (tok0.args[0] || "1") : (tok0.args.length > 1 ? tok0.args[1] : "0")
                if (sub.indexOf("spin") !== -1) return (propName === "rotation") ? (baseValue + spinAngle) : spinAngle
                var n = parseFloat(sub)
                return isNaN(n) ? baseValue : n
            }
        }

        // Caso 2: Composición multi-función (+, - o estados interactivos combinados)
        var result = base
        var toks = compiled.tokens
        for (var i = 0; i < toks.length; i++) {
            var tok = toks[i]
            var fn = tok.fn
            // hover y press ya están fusionados en interactiveAnimatedVal
            if (fn === "hover" || fn === "press") continue

            var delta = 0
            if (fn === "spin") {
                delta = spinAngle
            } else if (fn === "add") {
                delta = addAccumulator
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

    readonly property bool hasExpression: compiled !== null && compiled.tokens.length > 0
    readonly property real value: (hasExpression && !GamemodeService.gamemodeActive) ? calculatedValue : baseValue
}
