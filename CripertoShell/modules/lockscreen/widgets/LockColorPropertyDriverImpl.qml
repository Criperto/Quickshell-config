import QtQuick
import CripertoShell 1.0
import "../LockFunctions.js" as LockFunctions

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
    property var tapSource: parent
    property string screenName: ""
    property real screenW: 0
    property real screenH: 0
    property bool isFocusedScreen: true

    readonly property string tgKey: "__tg|" + (objId || "anon") + "|" + propName
    readonly property string cyKey: "__cy|" + (objId || "anon") + "|" + propName

    // Parsing Reactivo & Compilación Memoizada de Expresiones de Color
    readonly property var rawTokens: (expression && expression.trim() !== "") ? LockExpressionEngine.splitChained(expression) : []
    readonly property bool hasTokens: rawTokens.length > 0

    readonly property var _ternaryParts: {
        if (!expression || typeof expression !== "string") return null
        var s = expression.trim()
        if (s === "" || s.indexOf("?") === -1 || s.indexOf(":") === -1) return null
        var depth = 0
        var inQuote = null
        var qPos = -1
        var cPos = -1
        for (var i = 0; i < s.length; i++) {
            var ch = s[i]
            if (inQuote) {
                if (ch === inQuote && s[i - 1] !== "\\") inQuote = null
            } else if (ch === '"' || ch === "'") {
                inQuote = ch
            } else if (ch === "(") {
                depth++
            } else if (ch === ")") {
                if (depth > 0) depth--
            } else if (depth === 0) {
                if (ch === "?" && qPos === -1) {
                    qPos = i
                } else if (ch === ":" && qPos !== -1) {
                    cPos = i
                    break
                }
            }
        }
        if (qPos > 0 && cPos > qPos + 1) {
            return {
                cond: s.slice(0, qPos).trim(),
                colTrue: s.slice(qPos + 1, cPos).trim(),
                colFalse: s.slice(cPos + 1).trim()
            }
        }
        return null
    }
    readonly property bool hasTernaryColor: _ternaryParts !== null

    readonly property var compiled: {
        if (!hasTokens || hasTernaryColor) return null
        var once = null
        var hover = null
        var press = null
        var whenToken = null
        var morphToken = null
        var toggle = null
        var cycle = null
        var pulse = null
        var battery = null
        var isAudioPlaying = null
        var mix = null
        var colorMod = null
        var parsedTokens = []

        for (var i = 0; i < rawTokens.length; i++) {
            var tok = rawTokens[i]
            var p = LockExpressionEngine.parse(tok.expr)
            if (!p) {
                // Puede ser un color directo como "#ff0055" o "accent"
                var directCol = tok.expr.trim()
                if (directCol !== "") {
                    parsedTokens.push({ fn: directCol, args: [], op: tok.op, isDirect: true, rawExpr: tok.expr })
                }
                continue
            }
            var item = { fn: p.fn, args: p.args, op: tok.op, isDirect: false, rawExpr: tok.expr }
            parsedTokens.push(item)

            if (p.fn === "mix" && !mix) mix = item
            else if ((p.fn === "alpha" || p.fn === "lighten" || p.fn === "darken") && !colorMod) colorMod = item
            else if (p.fn === "morph" && !morphToken) morphToken = item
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
            colorMod: colorMod,
            morph: morphToken,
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

    readonly property var evalContext: ({
        scopeId: driver.scopeId || "@",
        objId: driver.objId || "",
        isHovered: driver.isHovered,
        isPressed: driver.isPressed,
        baseValue: 0,
        screenName: driver.screenName || "",
        screenW: driver.screenW > 0 ? driver.screenW : LockEnv.screenW,
        screenH: driver.screenH > 0 ? driver.screenH : LockEnv.screenH,
        surfaceW: driver.screenW > 0 ? driver.screenW : LockEnv.screenW,
        surfaceH: driver.screenH > 0 ? driver.screenH : LockEnv.screenH,
        aspectRatio: (driver.screenW > 0 && driver.screenH > 0) ? (driver.screenW / driver.screenH) : (LockEnv.screenH > 0 ? LockEnv.screenW / LockEnv.screenH : 1.7778),
        isPortrait: (driver.screenW > 0 && driver.screenH > 0) ? (driver.screenH > driver.screenW) : (LockEnv.screenH > LockEnv.screenW),
        isFocusedScreen: driver.isFocusedScreen
    })

    function _unwrapOuterParens(s) {
        if (!s || typeof s !== "string") return ""
        var t = s.trim()
        while (t.length >= 2 && t.charAt(0) === "(" && t.charAt(t.length - 1) === ")") {
            var depth = 0
            var inQ = null
            var wrapsAll = true
            for (var i = 0; i < t.length; i++) {
                var ch = t[i]
                if (inQ) {
                    if (ch === inQ && t[i - 1] !== "\\") inQ = null
                } else if (ch === '"' || ch === "'") {
                    inQ = ch
                } else if (ch === "(") {
                    depth++
                } else if (ch === ")") {
                    depth--
                    if (depth === 0 && i < t.length - 1) {
                        wrapsAll = false
                        break
                    }
                }
            }
            if (wrapsAll && depth === 0) {
                t = t.slice(1, -1).trim()
            } else {
                break
            }
        }
        return t
    }

    function _splitTernary(s) {
        if (!s || typeof s !== "string") return null
        var trimmed = _unwrapOuterParens(s)
        if (trimmed === "" || trimmed.indexOf("?") === -1 || trimmed.indexOf(":") === -1) return null
        var depth = 0
        var inQuote = null
        var qPos = -1
        var cPos = -1
        var ternaryDepth = 0
        for (var i = 0; i < trimmed.length; i++) {
            var ch = trimmed[i]
            if (inQuote) {
                if (ch === inQuote && trimmed[i - 1] !== "\\") inQuote = null
            } else if (ch === '"' || ch === "'") {
                inQuote = ch
            } else if (ch === "(") {
                depth++
            } else if (ch === ")") {
                if (depth > 0) depth--
            } else if (depth === 0) {
                if (ch === "?") {
                    if (qPos === -1) qPos = i
                    ternaryDepth++
                } else if (ch === ":" && qPos !== -1) {
                    ternaryDepth--
                    if (ternaryDepth === 0) {
                        cPos = i
                        break
                    }
                }
            }
        }
        if (qPos > 0 && cPos > qPos + 1) {
            return {
                cond: trimmed.slice(0, qPos).trim(),
                colTrue: trimmed.slice(qPos + 1, cPos).trim(),
                colFalse: trimmed.slice(cPos + 1).trim()
            }
        }
        return null
    }

    function num(arg, fallback) {
        if (arg === undefined || arg === null || arg === "") return fallback
        var val = LockExpressionEngine.evalNode(arg, driver.evalContext)
        return (typeof val === "number" && isFinite(val)) ? val : fallback
    }

    function resolveColorArg(str, depth) {
        if (depth === undefined) depth = 0
        if (str === undefined || str === null || depth > 8) return baseColor
        if (typeof str === "object" && str.r !== undefined) return str
        var s = _unwrapOuterParens(String(str))
        if (s === "") return baseColor
        if ((s.startsWith("\"") && s.endsWith("\"")) || (s.startsWith("'") && s.endsWith("'"))) {
            s = _unwrapOuterParens(s.slice(1, -1))
        }
        var tern = _splitTernary(s)
        if (tern) {
            var tc = LockExpressionEngine.evalCondition(tern.cond, driver.evalContext)
            return resolveColorArg(tc ? tern.colTrue : tern.colFalse, depth + 1)
        }
        var p = LockExpressionEngine.parse(s)
        if (p) {
            if ((p.fn === "when" || p.fn === "if") && p.args.length >= 2) {
                var wc = LockExpressionEngine.evalCondition(p.args[0], driver.evalContext)
                return resolveColorArg(wc ? p.args[1] : (p.args.length > 2 ? p.args[2] : baseColor), depth + 1)
            }
            if (p.fn === "alpha" && p.args.length >= 2) {
                return ColorUtils.withAlpha(resolveColorArg(p.args[0], depth + 1), num(p.args[1], 1.0))
            }
            if (p.fn === "lighten" && p.args.length >= 2) {
                return ColorUtils.lightenColor(resolveColorArg(p.args[0], depth + 1), num(p.args[1], 0.2))
            }
            if (p.fn === "darken" && p.args.length >= 2) {
                return ColorUtils.darkenColor(resolveColorArg(p.args[0], depth + 1), num(p.args[1], 0.2))
            }
            if (p.fn === "mix" && p.args.length >= 3) {
                return ColorUtils.interpolateColor(
                    resolveColorArg(p.args[0], depth + 1),
                    resolveColorArg(p.args[1], depth + 1),
                    num(p.args[2], 0.5)
                )
            }
        }
        return ColorUtils.parseAnyColor(s)
    }

    // Token de Transición Única / Intro (Once)
    readonly property bool hasOnceToken: compiled !== null && compiled.once !== null
    property color onceFromColor: hasOnceToken && compiled.once.args.length > 0 ? resolveColorArg(compiled.once.args[0]) : baseColor
    property color onceToColor: hasOnceToken && compiled.once.args.length > 1 ? resolveColorArg(compiled.once.args[1]) : baseColor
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
        if (hasToggleToken) {
            if (toggleState !== false) toggleState = false
            LockStateStore.setDriverVar(tgKey, 0)
        }
        if (hasCycleToken) {
            if (cycleIndex !== 0) cycleIndex = 0
            LockStateStore.setDriverVar(cyKey, 0)
        }
    }

    property bool _completed: false
    Component.onCompleted: {
        _completed = true
        replayOnce()
    }
    onExpressionChanged: {
        if (_completed) replayOnce()
    }

    // Tokens Interactivos: Hover y Press
    readonly property bool hasHoverToken: compiled !== null && compiled.hover !== null
    property color hoverNormalColor: hasHoverToken && compiled.hover.args.length > 0 ? resolveColorArg(compiled.hover.args[0]) : (hasOnceToken ? onceToColor : baseColor)
    property color hoverTargetColor: hasHoverToken && compiled.hover.args.length > 1 ? resolveColorArg(compiled.hover.args[1]) : LockEnv.accent
    property int hoverDuration: hasHoverToken && compiled.hover.args.length > 2 ? Math.round(num(compiled.hover.args[2], 200)) : 200
    readonly property var hoverResolvedEasing: hasHoverToken && compiled.hover.args.length > 3 ? LockExpressionEngine.resolveEasing(compiled.hover.args[3]) : LockExpressionEngine.resolveEasing("OutCubic")

    readonly property bool hasPressToken: compiled !== null && compiled.press !== null
    property color pressNormalColor: {
        if (!hasPressToken) return hasOnceToken ? onceToColor : baseColor
        var args = compiled.press.args
        if (args.length > 1) return resolveColorArg(args[0])
        return hasHoverToken ? hoverNormalColor : (hasOnceToken ? onceToColor : baseColor)
    }
    property color pressTargetColor: {
        if (!hasPressToken) return LockEnv.accent
        var args = compiled.press.args
        if (args.length > 1) return resolveColorArg(args[1])
        return resolveColorArg(args[0])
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
            duration: (driver.hasPressToken && driver.isPressed) ? driver.pressDuration : (driver.hasHoverToken ? driver.hoverDuration : (driver.hasPressToken ? driver.pressDuration : 200))
            easing.type: (driver.hasPressToken && driver.isPressed) ? driver.pressResolvedEasing.type : (driver.hasHoverToken ? driver.hoverResolvedEasing.type : driver.pressResolvedEasing.type)
            easing.bezierCurve: (driver.hasPressToken && driver.isPressed) ? driver.pressResolvedEasing.bezierCurve : (driver.hasHoverToken ? driver.hoverResolvedEasing.bezierCurve : driver.pressResolvedEasing.bezierCurve)
        }
    }

    // Tokens Condicionales e Interactivos de Color

    readonly property bool _exprUsesTyping: Boolean(expression && (expression.indexOf("passwordLength") !== -1 || expression.indexOf("isTypingPassword") !== -1 || expression.indexOf("authState") !== -1))
    readonly property bool _exprUsesSecond: Boolean(expression && (expression.indexOf("second") !== -1 || expression.indexOf("Second") !== -1 || expression.indexOf("dayProgress") !== -1))
    readonly property bool _exprUsesAudio: Boolean(expression && /\b(?:audioPeak|audioBand|audioBands)\b/i.test(expression))
    readonly property bool _exprUsesAnimSlot: Boolean(expression && /\b(?:anim|morph)\s*\(/i.test(expression))
    readonly property bool _exprUsesContTime: Boolean(expression && /(?:\b(?:t|millisecond|millis|time)\b|\b(?:wave|pingpong|saw|triangle|stagger)\s*\()/i.test(expression))
    readonly property bool _exprUsesProp: Boolean(expression && /\bprop\s*\(/i.test(expression))

    // Token Condicional Dinámico: when(cond, colA, colB, [duration], [easing]) / if(...) / ternario
    readonly property bool hasWhenToken: (compiled !== null && compiled.whenToken !== null) || hasTernaryColor
    readonly property bool whenConditionSatisfied: {
        if (!hasWhenToken) return false
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        if (hasTernaryColor && _ternaryParts) {
            return LockExpressionEngine.evalCondition(_ternaryParts.cond, driver.evalContext)
        }
        return (compiled && compiled.whenToken) ? LockExpressionEngine.evalCondition(compiled.whenToken.args[0], driver.evalContext) : false
    }
    property color whenColorTrue: {
        if (!hasWhenToken) return baseColor
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        if (hasTernaryColor && _ternaryParts) return resolveColorArg(_ternaryParts.colTrue)
        return (compiled && compiled.whenToken && compiled.whenToken.args.length > 1) ? resolveColorArg(compiled.whenToken.args[1]) : LockEnv.accent
    }
    property color whenColorFalse: {
        if (!hasWhenToken) return baseColor
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        if (hasTernaryColor && _ternaryParts) return resolveColorArg(_ternaryParts.colFalse)
        return (compiled && compiled.whenToken && compiled.whenToken.args.length > 2) ? resolveColorArg(compiled.whenToken.args[2]) : baseColor
    }
    property int whenDuration: (compiled && compiled.whenToken && compiled.whenToken.args.length > 3) ? Math.round(num(compiled.whenToken.args[3], 150)) : 150
    readonly property var whenResolvedEasing: (compiled && compiled.whenToken && compiled.whenToken.args.length > 4) ? LockExpressionEngine.resolveEasing(compiled.whenToken.args[4]) : LockExpressionEngine.resolveEasing("InOutQuad")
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
    property bool toggleState: hasToggleToken ? Boolean(LockStateStore.getDriverVar(tgKey)) : false
    property color toggleColorA: hasToggleToken && compiled.toggle.args.length > 0 ? resolveColorArg(compiled.toggle.args[0]) : baseColor
    property color toggleColorB: hasToggleToken && compiled.toggle.args.length > 1 ? resolveColorArg(compiled.toggle.args[1]) : LockEnv.accent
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
    property int cycleIndex: hasCycleToken ? Math.round(LockStateStore.getDriverVar(cyKey)) : 0
    readonly property int cycleCount: hasCycleToken ? compiled.cycle.args.length : 1
    readonly property color cycleTargetColor: {
        if (!hasCycleToken || compiled.cycle.args.length === 0) return baseColor
        var safeIdx = ((cycleIndex % cycleCount) + cycleCount) % cycleCount
        return resolveColorArg(compiled.cycle.args[safeIdx])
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
    function triggerTap() {
        if (hasToggleToken) {
            LockStateStore.flipDriverVar(tgKey)
        }
        if (hasCycleToken && cycleCount > 0) {
            LockStateStore.setDriverVar(cyKey, (cycleIndex + 1) % cycleCount)
        }
    }

    Connections {
        target: LockStateStore
        enabled: driver.hasToggleToken || driver.hasCycleToken
        function onDriverKeyChanged(key) {
            if (driver.hasToggleToken && key === driver.tgKey) {
                var nv = Boolean(LockStateStore.getDriverVar(driver.tgKey))
                if (driver.toggleState !== nv) driver.toggleState = nv
            } else if (driver.hasCycleToken && key === driver.cyKey) {
                var nc = Math.round(LockStateStore.getDriverVar(driver.cyKey))
                if (driver.cycleIndex !== nc) driver.cycleIndex = nc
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
        }
    }

    Connections {
        target: driver.tapSource
        ignoreUnknownSignals: true
        function onDriverTapRequested() {
            driver.triggerTap()
        }
    }

    // Pulse (Ping-Pong entre dos colores)
    readonly property bool hasPulseToken: compiled !== null && compiled.pulse !== null
    property color pulseColorA: hasPulseToken && compiled.pulse.args.length > 0 ? resolveColorArg(compiled.pulse.args[0]) : baseColor
    property color pulseColorB: hasPulseToken && compiled.pulse.args.length > 1 ? resolveColorArg(compiled.pulse.args[1]) : LockEnv.accent
    property real pulsePeriodSec: hasPulseToken && compiled.pulse.args.length > 2 ? num(compiled.pulse.args[2], 2.0) : 2.0
    readonly property string pulseEasingName: hasPulseToken && compiled.pulse.args.length > 3 ? String(compiled.pulse.args[3]).trim().replace(/^["']|["']$/g, "") : "InOutSine"
    readonly property real pulseProgress: {
        if (!hasPulseToken) return 0.0
        var p = pulsePeriodSec > 0 ? pulsePeriodSec : 2.0
        var u = (LockEnv.t % p) / p
        if (u < 0) u += 1.0
        var isReturn = (u >= 0.5)
        var progress = isReturn ? (u - 0.5) * 2.0 : u * 2.0
        var eased = LockFunctions.evaluateEase(pulseEasingName, progress)
        return isReturn ? (1.0 - eased) : eased
    }
    readonly property color pulseColorVal: hasPulseToken ? ColorUtils.interpolateColor(pulseColorA, pulseColorB, pulseProgress) : pulseColorA

    // Sensores de Hardware y Sistema: Batería y Reproductor
    readonly property bool hasBatteryToken: compiled !== null && compiled.battery !== null
    property color batteryColorEmpty: hasBatteryToken && compiled.battery.args.length > 0 ? resolveColorArg(compiled.battery.args[0]) : "#ff2222"
    property color batteryColorFull: hasBatteryToken && compiled.battery.args.length > 1 ? resolveColorArg(compiled.battery.args[1]) : "#22ff44"
    readonly property real batteryPct: hasBatteryToken ? LockEnv.batteryPercentage : 0.0
    readonly property color batteryColorVal: ColorUtils.interpolateColor(batteryColorEmpty, batteryColorFull, Math.max(0, Math.min(100, batteryPct)) / 100.0)

    readonly property bool hasAudioPlayingToken: compiled !== null && compiled.isAudioPlaying !== null
    readonly property bool isAudioPlayingActive: (hasAudioPlayingToken && LockEnv.isAudioPlaying)
    readonly property color audioPlayingColorVal: {
        if (!hasAudioPlayingToken) return baseColor
        var tok = compiled.isAudioPlaying
        var pCol = tok.args.length > 0 ? resolveColorArg(tok.args[0]) : LockEnv.accent
        var sCol = tok.args.length > 1 ? resolveColorArg(tok.args[1]) : baseColor
        return isAudioPlayingActive ? pCol : sCol
    }

    // Token de Mezcla Dinámica de Color: mix(colorA, colorB, t) y morph(cond, colA, colB, [motion], [delay])
    readonly property bool hasMixToken: compiled !== null && compiled.mix !== null
    property color mixColorA: {
        if (!hasMixToken || compiled.mix.args.length === 0) return baseColor
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        return resolveColorArg(compiled.mix.args[0])
    }
    property color mixColorB: {
        if (!hasMixToken || compiled.mix.args.length <= 1) return baseColor
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        return resolveColorArg(compiled.mix.args[1])
    }
    readonly property real mixFactor: {
        if (!hasMixToken || compiled.mix.args.length <= 2) return 0.0
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        return num(compiled.mix.args[2], 0.0)
    }
    readonly property color mixColorVal: hasMixToken ? ColorUtils.interpolateColor(mixColorA, mixColorB, mixFactor) : baseColor

    readonly property bool hasColorModToken: compiled !== null && compiled.colorMod !== null
    readonly property color colorModVal: {
        if (!hasColorModToken || !compiled.colorMod || !compiled.colorMod.rawExpr) return baseColor
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        return resolveColorArg(compiled.colorMod.rawExpr)
    }

    readonly property bool hasMorphToken: compiled !== null && compiled.morph !== null
    property color morphColorA: {
        if (!hasMorphToken || compiled.morph.args.length <= 1) return baseColor
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        return resolveColorArg(compiled.morph.args[1])
    }
    property color morphColorB: {
        if (!hasMorphToken || compiled.morph.args.length <= 2) return baseColor
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        var _pr = (_exprUsesProp && typeof LockElementRegistry !== "undefined") ? (LockElementRegistry.interactionRevision + LockElementRegistry.registryRevision) : 0
        return resolveColorArg(compiled.morph.args[2])
    }
    readonly property real morphFactor: {
        if (!hasMorphToken || compiled.morph.args.length < 1) return 0.0
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_exprUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_exprUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        var _au = (_exprUsesAudio && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.audioRevision : 0
        var _ct = _exprUsesContTime ? LockEnv.t : 0
        var _a = (_exprUsesAnimSlot && typeof LockAnimSlots !== "undefined") ? LockAnimSlots.animTick : 0
        var condStr = compiled.morph.args[0]
        var motionStr = compiled.morph.args.length > 3 ? compiled.morph.args[3] : "spring"
        var delayMs = compiled.morph.args.length > 4 ? Math.round(num(compiled.morph.args[4], 0)) : 0
        var slotVal = LockExpressionEngine.getAnimSlotValue(driver.scopeId || "@", condStr, motionStr.replace(/\s+/g, ""), delayMs, driver.evalContext)
        if (slotVal !== undefined) return Math.max(0.0, Math.min(1.0, slotVal))
        return LockExpressionEngine.evalCondition(condStr, driver.evalContext) ? 1.0 : 0.0
    }
    readonly property color morphColorVal: hasMorphToken ? ColorUtils.interpolateColor(morphColorA, morphColorB, morphFactor) : baseColor

    // Resolución Final de Color
    readonly property color calculatedValue: {
        if (hasTernaryColor) return whenAnimatedColor
        if (!compiled || compiled.tokens.length === 0) return baseColor

        if (compiled.isSingle) {
            var tok0 = compiled.tokens[0]
            var fn0 = tok0.fn
            if (tok0.isDirect) return resolveColorArg(fn0)
            if (fn0 === "alpha" || fn0 === "lighten" || fn0 === "darken") return colorModVal
            if (fn0 === "mix") return mixColorVal
            if (fn0 === "morph") return morphColorVal
            if (fn0 === "once" || fn0 === "intro") return onceColorVal
            if (fn0 === "when" || fn0 === "if") return whenAnimatedColor
            if (fn0 === "toggle") return toggleAnimatedColor
            if (fn0 === "cycle") return cycleAnimatedColor
            if (fn0 === "pulse") return pulseColorVal
            if (fn0 === "battery") return batteryColorVal
            if (fn0 === "isaudioplaying") return audioPlayingColorVal
        }

        if (hasMorphToken) return morphColorVal
        if (hasColorModToken) return colorModVal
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

    readonly property bool hasExpression: hasTernaryColor || (compiled !== null && compiled.tokens.length > 0)
    readonly property color value: (hasExpression && !LockEnv.gamemodeActive) ? calculatedValue : baseColor
}
