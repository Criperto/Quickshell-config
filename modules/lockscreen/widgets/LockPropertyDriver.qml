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
    // Parsing Reactivo de Expresiones (Multi-Token: Coma ',' y Suma '+')
    // ─────────────────────────────────────────────────────────────────────────
    readonly property var rawTokens: LockExpressionEngine.splitChained(expression)

    // Token interactivo Hover
    readonly property var hoverToken: {
        for (var i = 0; i < rawTokens.length; i++) {
            var p = LockExpressionEngine.parse(rawTokens[i].expr)
            if (p && p.fn === "hover") return { parsed: p, op: rawTokens[i].op }
        }
        return null
    }
    readonly property bool hasHoverToken: hoverToken !== null
    property real hoverNormal: hasHoverToken && hoverToken.parsed.args.length > 0 ? (parseFloat(hoverToken.parsed.args[0]) ?? baseValue) : baseValue
    property real hoverTarget: hasHoverToken && hoverToken.parsed.args.length > 1 ? (parseFloat(hoverToken.parsed.args[1]) ?? (baseValue * 1.15)) : (baseValue * 1.15)
    property int hoverDuration: hasHoverToken && hoverToken.parsed.args.length > 2 ? (parseInt(hoverToken.parsed.args[2]) || 200) : 200
    property int hoverEasing: hasHoverToken && hoverToken.parsed.args.length > 3 ? LockExpressionEngine.parseEasing(hoverToken.parsed.args[3]) : Easing.OutCubic

    // Token interactivo Press
    readonly property var pressToken: {
        for (var i = 0; i < rawTokens.length; i++) {
            var p = LockExpressionEngine.parse(rawTokens[i].expr)
            if (p && p.fn === "press") return { parsed: p, op: rawTokens[i].op }
        }
        return null
    }
    readonly property bool hasPressToken: pressToken !== null
    property real pressNormal: {
        if (!hasPressToken) return baseValue
        var args = pressToken.parsed.args
        if (args.length > 1) return (parseFloat(args[0]) ?? baseValue)
        return hasHoverToken ? hoverNormal : baseValue
    }
    property real pressTarget: {
        if (!hasPressToken) return baseValue * 0.88
        var args = pressToken.parsed.args
        if (args.length > 1) return (parseFloat(args[1]) ?? (baseValue * 0.88))
        return (parseFloat(args[0]) ?? (baseValue * 0.88))
    }
    property int pressDuration: hasPressToken && pressToken.parsed.args.length > 2 ? (parseInt(pressToken.parsed.args[2]) || 80) : 80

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
    readonly property var spinToken: {
        for (var i = 0; i < rawTokens.length; i++) {
            var p = LockExpressionEngine.parse(rawTokens[i].expr)
            if (p && p.fn === "spin") return { parsed: p, op: rawTokens[i].op }
            if (p && p.fn === "isaudioplaying" && rawTokens[i].expr.indexOf("spin") !== -1) {
                var isPlaying = (typeof MediaPlayerState !== "undefined" && !!MediaPlayerState.isPlaying)
                if (isPlaying) return { parsed: LockExpressionEngine.parse("spin(" + (p.args[0].replace(/[^0-9.-]/g, "") || "45") + ")"), op: rawTokens[i].op }
            }
        }
        return null
    }
    readonly property bool hasSpinToken: spinToken !== null
    property real spinDegPerSec: hasSpinToken && spinToken.parsed.args.length > 0 ? (parseFloat(spinToken.parsed.args[0]) || 45.0) : 45.0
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
    readonly property var addToken: {
        for (var i = 0; i < rawTokens.length; i++) {
            var p = LockExpressionEngine.parse(rawTokens[i].expr)
            if (p && p.fn === "add") return { parsed: p, op: rawTokens[i].op }
        }
        return null
    }
    readonly property bool hasAddToken: addToken !== null
    property real addStep: hasAddToken && addToken.parsed.args.length > 0 ? (parseFloat(addToken.parsed.args[0]) || 1.0) : 1.0
    property real addIntervalSec: hasAddToken && addToken.parsed.args.length > 1 ? (parseFloat(addToken.parsed.args[1]) || 1.0) : 1.0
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
    readonly property var pulseToken: {
        for (var i = 0; i < rawTokens.length; i++) {
            var p = LockExpressionEngine.parse(rawTokens[i].expr)
            if (p && p.fn === "pulse") return { parsed: p, op: rawTokens[i].op }
        }
        return null
    }
    readonly property bool hasPulseToken: pulseToken !== null
    property real pulseMin: hasPulseToken && pulseToken.parsed.args.length > 0 ? (parseFloat(pulseToken.parsed.args[0]) ?? 0.9) : 0.9
    property real pulseMax: hasPulseToken && pulseToken.parsed.args.length > 1 ? (parseFloat(pulseToken.parsed.args[1]) ?? 1.1) : 1.1
    property real pulsePeriodSec: hasPulseToken && pulseToken.parsed.args.length > 2 ? (parseFloat(pulseToken.parsed.args[2]) || 2.0) : 2.0
    property int pulseEasing: hasPulseToken && pulseToken.parsed.args.length > 3 ? LockExpressionEngine.parseEasing(pulseToken.parsed.args[3]) : Easing.InOutSine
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
    readonly property var oscToken: {
        for (var i = 0; i < rawTokens.length; i++) {
            var p = LockExpressionEngine.parse(rawTokens[i].expr)
            if (p && p.fn === "osc") return { parsed: p, op: rawTokens[i].op }
        }
        return null
    }
    readonly property bool hasOscToken: oscToken !== null
    property real oscMin: hasOscToken && oscToken.parsed.args.length > 0 ? (parseFloat(oscToken.parsed.args[0]) ?? -15.0) : -15.0
    property real oscMax: hasOscToken && oscToken.parsed.args.length > 1 ? (parseFloat(oscToken.parsed.args[1]) ?? 15.0) : 15.0
    property real oscPeriodSec: hasOscToken && oscToken.parsed.args.length > 2 ? (parseFloat(oscToken.parsed.args[2]) || 3.0) : 3.0
    property int oscEasing: hasOscToken && oscToken.parsed.args.length > 3 ? LockExpressionEngine.parseEasing(oscToken.parsed.args[3]) : Easing.InOutQuad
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
    readonly property var batteryToken: {
        for (var i = 0; i < rawTokens.length; i++) {
            var p = LockExpressionEngine.parse(rawTokens[i].expr)
            if (p && p.fn === "battery") return { parsed: p, op: rawTokens[i].op }
        }
        return null
    }
    readonly property bool hasBatteryToken: batteryToken !== null
    property real batteryMin: hasBatteryToken && batteryToken.parsed.args.length > 0 ? (parseFloat(batteryToken.parsed.args[0]) ?? 0.0) : 0.0
    property real batteryMax: hasBatteryToken && batteryToken.parsed.args.length > 1 ? (parseFloat(batteryToken.parsed.args[1]) ?? 100.0) : 100.0
    readonly property real batteryPct: (typeof BatteryState !== "undefined" && BatteryState.hasBattery) ? BatteryState.percentage : 85.0
    readonly property real batteryVal: batteryMin + (Math.max(0, Math.min(100, batteryPct)) / 100.0) * (batteryMax - batteryMin)

    // Audio Volume
    readonly property var audioVolToken: {
        for (var i = 0; i < rawTokens.length; i++) {
            var p = LockExpressionEngine.parse(rawTokens[i].expr)
            if (p && p.fn === "audiovol") return { parsed: p, op: rawTokens[i].op }
        }
        return null
    }
    readonly property bool hasAudioVolToken: audioVolToken !== null
    property real audioVolMin: hasAudioVolToken && audioVolToken.parsed.args.length > 0 ? (parseFloat(audioVolToken.parsed.args[0]) ?? 0.0) : 0.0
    property real audioVolMax: hasAudioVolToken && audioVolToken.parsed.args.length > 1 ? (parseFloat(audioVolToken.parsed.args[1]) ?? 1.0) : 1.0
    readonly property real curAudioVol: (typeof AudioConfig !== "undefined" && AudioConfig.masterVolume !== undefined) ? AudioConfig.masterVolume : 0.7
    readonly property real audioVolVal: audioVolMin + curAudioVol * (audioVolMax - audioVolMin)

    // Time Hands
    readonly property var curDate: TimeProvider.currentDate
    readonly property real timeSecondVal: curDate ? (curDate.getSeconds() * 6.0) : 0.0
    readonly property real timeMinuteVal: curDate ? (curDate.getMinutes() * 6.0 + curDate.getSeconds() * 0.1) : 0.0
    readonly property real timeHourVal: curDate ? (((curDate.getHours() % 12)) * 30.0 + curDate.getMinutes() * 0.5) : 0.0

    // ─────────────────────────────────────────────────────────────────────────
    // Resolución Final de Valor (Composición Dual: Estado + Cinemática)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property real calculatedValue: {
        var base = (hasHoverToken || hasPressToken) ? interactiveAnimatedVal : baseValue

        // Caso 1: Única función declarada y es un generador absoluto directo
        if (rawTokens.length === 1 && !hasHoverToken && !hasPressToken) {
            var single = LockExpressionEngine.parse(rawTokens[0].expr)
            if (single) {
                if (single.fn === "pulse") return pulseVal
                if (single.fn === "osc") return (propName === "rotation" || propName === "posX" || propName === "posY") ? (baseValue + oscVal) : oscVal
                if (single.fn === "battery") return batteryVal
                if (single.fn === "audiovol") return audioVolVal
                if (single.fn === "spin") return (propName === "rotation") ? (baseValue + spinAngle) : spinAngle
                if (single.fn === "add") return (propName === "rotation" || propName === "posX" || propName === "posY") ? (baseValue + addAccumulator) : addAccumulator
                if (single.fn === "timesecond") return timeSecondVal
                if (single.fn === "timeminute") return timeMinuteVal
                if (single.fn === "timehour") return timeHourVal
                if (single.fn === "isaudioplaying") {
                    var isPlaying = (typeof MediaPlayerState !== "undefined" && !!MediaPlayerState.isPlaying)
                    var sub = isPlaying ? (single.args[0] || "1") : (single.args.length > 1 ? single.args[1] : "0")
                    if (sub.indexOf("spin") !== -1) return (propName === "rotation") ? (baseValue + spinAngle) : spinAngle
                    var n = parseFloat(sub)
                    return isNaN(n) ? baseValue : n
                }
            }
        }

        // Caso 2: Composición multi-función (+, - o estados interactivos combinados)
        var result = base
        for (var i = 0; i < rawTokens.length; i++) {
            var tok = rawTokens[i]
            var p = LockExpressionEngine.parse(tok.expr)
            if (!p) continue
            var fn = p.fn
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

    readonly property real value: (expression !== "" && !GamemodeService.gamemodeActive) ? calculatedValue : baseValue
}
