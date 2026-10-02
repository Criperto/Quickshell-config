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
    // Parsing Reactivo de la Expresión
    // ─────────────────────────────────────────────────────────────────────────
    readonly property var parsedExpr: LockExpressionEngine.parse(expression)
    readonly property string rawFn: parsedExpr ? parsedExpr.fn : ""

    // Soporte para condicional isAudioPlaying(onPlay, onPause)
    readonly property bool isAudioPlayingCond: rawFn === "isaudioplaying"
    readonly property bool isAudioCurrentlyPlaying: (typeof MediaPlayerState !== "undefined" && !!MediaPlayerState.isPlaying)
    readonly property string activeSubExpr: {
        if (!isAudioPlayingCond || !parsedExpr) return ""
        return isAudioCurrentlyPlaying ? (parsedExpr.args[0] || "1") : (parsedExpr.args.length > 1 ? parsedExpr.args[1] : "0")
    }
    readonly property var parsedSubExpr: activeSubExpr !== "" ? LockExpressionEngine.parse(activeSubExpr) : null

    // Función y argumentos activos evaluados
    readonly property string activeFn: {
        if (!parsedExpr) return ""
        if (isAudioPlayingCond) {
            return parsedSubExpr ? parsedSubExpr.fn : "static"
        }
        return rawFn
    }
    readonly property var activeArgs: {
        if (!parsedExpr) return []
        if (isAudioPlayingCond) {
            return parsedSubExpr ? parsedSubExpr.args : [activeSubExpr]
        }
        return parsedExpr.args
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 1. Hover
    // ─────────────────────────────────────────────────────────────────────────
    property real hoverNormal: activeArgs.length > 0 ? (parseFloat(activeArgs[0]) ?? baseValue) : baseValue
    property real hoverTarget: activeArgs.length > 1 ? (parseFloat(activeArgs[1]) ?? (baseValue * 1.15)) : (baseValue * 1.15)
    property int hoverDuration: activeArgs.length > 2 ? (parseInt(activeArgs[2]) || 200) : 200
    property int hoverEasing: activeArgs.length > 3 ? LockExpressionEngine.parseEasing(activeArgs[3]) : Easing.OutCubic

    property real hoverAnimatedVal: hoverNormal
    Binding {
        target: driver
        property: "hoverAnimatedVal"
        value: driver.isHovered ? driver.hoverTarget : driver.hoverNormal
    }
    Behavior on hoverAnimatedVal {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && driver.activeFn === "hover"
        NumberAnimation { duration: driver.hoverDuration; easing.type: driver.hoverEasing }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. Press
    // ─────────────────────────────────────────────────────────────────────────
    property real pressNormal: activeArgs.length > 0 ? (parseFloat(activeArgs[0]) ?? baseValue) : baseValue
    property real pressTarget: activeArgs.length > 1 ? (parseFloat(activeArgs[1]) ?? (baseValue * 0.9)) : (baseValue * 0.9)
    property int pressDuration: activeArgs.length > 2 ? (parseInt(activeArgs[2]) || 80) : 80

    property real pressAnimatedVal: pressNormal
    Binding {
        target: driver
        property: "pressAnimatedVal"
        value: driver.isPressed ? driver.pressTarget : driver.pressNormal
    }
    Behavior on pressAnimatedVal {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && driver.activeFn === "press"
        NumberAnimation { duration: driver.pressDuration; easing.type: Easing.OutQuad }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. Spin (Rotación Continua con NumberAnimation - Regla de Rendimiento)
    // ─────────────────────────────────────────────────────────────────────────
    property real spinDegPerSec: activeArgs.length > 0 ? (parseFloat(activeArgs[0]) || 45.0) : 45.0
    property real spinAngle: 0
    NumberAnimation {
        id: spinAnim
        target: driver
        property: "spinAngle"
        from: 0
        to: (driver.spinDegPerSec >= 0 ? 360 : -360)
        duration: Math.max(10, Math.round(360000 / Math.max(0.1, Math.abs(driver.spinDegPerSec))))
        loops: Animation.Infinite
        running: driver.activeFn === "spin" && !GamemodeService.gamemodeActive
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 4. Add (Incremento por Intervalo de Tiempo / Ticking)
    // ─────────────────────────────────────────────────────────────────────────
    property real addStep: activeArgs.length > 0 ? (parseFloat(activeArgs[0]) || 1.0) : 1.0
    property real addIntervalSec: activeArgs.length > 1 ? (parseFloat(activeArgs[1]) || 1.0) : 1.0
    property real addAccumulator: 0
    Timer {
        id: addTimer
        interval: Math.max(50, Math.round(driver.addIntervalSec * 1000))
        repeat: true
        running: driver.activeFn === "add" && !GamemodeService.gamemodeActive
        onTriggered: {
            driver.addAccumulator += driver.addStep
            if (driver.addAccumulator > 360000 || driver.addAccumulator < -360000) {
                driver.addAccumulator = driver.addAccumulator % 360
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 5. Pulse (Respiración / Latido Ping-Pong)
    // ─────────────────────────────────────────────────────────────────────────
    property real pulseMin: activeArgs.length > 0 ? (parseFloat(activeArgs[0]) ?? 0.9) : 0.9
    property real pulseMax: activeArgs.length > 1 ? (parseFloat(activeArgs[1]) ?? 1.1) : 1.1
    property real pulsePeriodSec: activeArgs.length > 2 ? (parseFloat(activeArgs[2]) || 2.0) : 2.0
    property int pulseEasing: activeArgs.length > 3 ? LockExpressionEngine.parseEasing(activeArgs[3]) : Easing.InOutSine
    property real pulseVal: pulseMin
    SequentialAnimation {
        id: pulseAnim
        loops: Animation.Infinite
        running: driver.activeFn === "pulse" && !GamemodeService.gamemodeActive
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

    // ─────────────────────────────────────────────────────────────────────────
    // 6. Osc (Balanceo Armónico / Péndulo)
    // ─────────────────────────────────────────────────────────────────────────
    property real oscMin: activeArgs.length > 0 ? (parseFloat(activeArgs[0]) ?? -15.0) : -15.0
    property real oscMax: activeArgs.length > 1 ? (parseFloat(activeArgs[1]) ?? 15.0) : 15.0
    property real oscPeriodSec: activeArgs.length > 2 ? (parseFloat(activeArgs[2]) || 3.0) : 3.0
    property int oscEasing: activeArgs.length > 3 ? LockExpressionEngine.parseEasing(activeArgs[3]) : Easing.InOutQuad
    property real oscVal: oscMin
    SequentialAnimation {
        id: oscAnim
        loops: Animation.Infinite
        running: driver.activeFn === "osc" && !GamemodeService.gamemodeActive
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

    // ─────────────────────────────────────────────────────────────────────────
    // 7. Battery (Mapeo reactivo de hardware)
    // ─────────────────────────────────────────────────────────────────────────
    property real batteryMin: activeArgs.length > 0 ? (parseFloat(activeArgs[0]) ?? 0.0) : 0.0
    property real batteryMax: activeArgs.length > 1 ? (parseFloat(activeArgs[1]) ?? 100.0) : 100.0
    readonly property real batteryPct: (typeof BatteryState !== "undefined" && BatteryState.hasBattery) ? BatteryState.percentage : 85.0
    readonly property real batteryVal: batteryMin + (Math.max(0, Math.min(100, batteryPct)) / 100.0) * (batteryMax - batteryMin)

    // ─────────────────────────────────────────────────────────────────────────
    // 8. Audio Volume (Ecualizador / Nivel reactivo)
    // ─────────────────────────────────────────────────────────────────────────
    property real audioVolMin: activeArgs.length > 0 ? (parseFloat(activeArgs[0]) ?? 0.0) : 0.0
    property real audioVolMax: activeArgs.length > 1 ? (parseFloat(activeArgs[1]) ?? 1.0) : 1.0
    readonly property real curAudioVol: (typeof AudioConfig !== "undefined" && AudioConfig.masterVolume !== undefined) ? AudioConfig.masterVolume : 0.7
    readonly property real audioVolVal: audioVolMin + curAudioVol * (audioVolMax - audioVolMin)

    // ─────────────────────────────────────────────────────────────────────────
    // 9. Time (Manecillas de Reloj Analógico)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property var curDate: TimeProvider.currentDate
    readonly property real timeSecondVal: curDate ? (curDate.getSeconds() * 6.0) : 0.0
    readonly property real timeMinuteVal: curDate ? (curDate.getMinutes() * 6.0 + curDate.getSeconds() * 0.1) : 0.0
    readonly property real timeHourVal: curDate ? (((curDate.getHours() % 12)) * 30.0 + curDate.getMinutes() * 0.5) : 0.0

    // ─────────────────────────────────────────────────────────────────────────
    // Resolución Final de Valor
    // ─────────────────────────────────────────────────────────────────────────
    readonly property real calculatedValue: {
        switch (activeFn) {
            case "hover":
                return hoverAnimatedVal
            case "press":
                return pressAnimatedVal
            case "spin":
                return (propName === "rotation") ? (baseValue + spinAngle) : spinAngle
            case "add":
                return (propName === "rotation" || propName === "posX" || propName === "posY") ? (baseValue + addAccumulator) : addAccumulator
            case "pulse":
                return pulseVal
            case "osc":
                return oscVal
            case "battery":
                return batteryVal
            case "audiovol":
                return audioVolVal
            case "timesecond":
                return timeSecondVal
            case "timeminute":
                return timeMinuteVal
            case "timehour":
                return timeHourVal
            case "static":
                var n = parseFloat(activeArgs[0])
                return isNaN(n) ? baseValue : n
            default:
                return baseValue
        }
    }

    readonly property real value: (expression !== "" && !GamemodeService.gamemodeActive) ? calculatedValue : baseValue
}
