pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import quickshell 1.0

Item {
    id: engine

    // ─────────────────────────────────────────────────────────────────────────
    // 0. ESTADO MULTIMEDIA Y SISTEMA PARA EXPRESIONES CONDICIONALES
    // ─────────────────────────────────────────────────────────────────────────

    readonly property var activePlayer: (typeof MediaPrefs !== "undefined" ? MediaPrefs.pick(Mpris.players.values) : null)
    readonly property bool isAudioPlaying: activePlayer !== null && (activePlayer.playbackState === 1 || (typeof MprisPlaybackState !== "undefined" && activePlayer.playbackState === MprisPlaybackState.Playing))
    readonly property bool hasMedia: activePlayer !== null && !!activePlayer.trackTitle
    readonly property bool hasCover: activePlayer !== null && !!activePlayer.trackArtUrl
    readonly property bool hasBattery: (typeof BatteryState !== "undefined" && !!BatteryState.hasBattery)
    readonly property bool isCharging: (typeof BatteryState !== "undefined" && !!BatteryState.isCharging)
    readonly property real batteryLevel: (typeof BatteryState !== "undefined" && BatteryState.hasBattery) ? BatteryState.percentage : 85.0
    property var lockContext: null
    readonly property bool isCapsLock: lockContext ? !!lockContext.capsLockActive : false
    readonly property bool isWrongPassword: lockContext ? !!lockContext.showFailure : false


    // ─────────────────────────────────────────────────────────────────────────
    // 1. RESOLUCIÓN DE IDENTIDAD DE SISTEMA ($USER, $HOST)
    // ─────────────────────────────────────────────────────────────────────────

    property string fileHostname: ""

    FileView {
        id: hostnameFile
        path: "/etc/hostname"
        preload: true
        printErrors: false
        onLoaded: {
            try {
                engine.fileHostname = (text() || "").trim()
            } catch(e) {
                console.warn("[LockExpressionEngine] Error reading /etc/hostname:", e)
            }
        }
    }

    readonly property string resolvedUsername: {
        var fromEnv = Quickshell.env("USER")
        if (fromEnv && fromEnv.trim() !== "") return fromEnv.trim()
        if (typeof UserInfo !== "undefined" && UserInfo.username) return UserInfo.username
        return "user"
    }

    readonly property string resolvedHostname: {
        var fromEnv = Quickshell.env("HOSTNAME") || Quickshell.env("HOST")
        if (fromEnv && fromEnv.trim() !== "") return fromEnv.trim()
        if (engine.fileHostname !== "") return engine.fileHostname
        try {
            var fromFile = hostnameFile.text()
            if (fromFile && fromFile.trim() !== "") return fromFile.trim()
        } catch(e) {
            console.warn("[LockExpressionEngine] Error reading hostnameFile.text():", e)
        }
        return "localhost"
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. PARSER Y CLASIFICACIÓN DE EXPRESIONES (COMPUESTAS & SIMPLES)
    // ─────────────────────────────────────────────────────────────────────────

    property var _splitCache: ({})
    property int _splitCacheCount: 0

    /**
     * Divide expresiones encadenadas por coma (',') o sumadas ('+', '-')
     * respetando paréntesis anidados (con memoización O(1)).
     * Ejemplo: "hover(1, 1.15), press(0.88)" -> [{ expr: "hover(1, 1.15)", op: "+" }, { expr: "press(0.88)", op: "," }]
     */
    function splitChained(exprStr) {
        if (!exprStr || typeof exprStr !== "string") return []
        var hit = engine._splitCache[exprStr]
        if (hit !== undefined) return hit
        var res = _splitChainedUncached(exprStr)
        if (engine._splitCacheCount > 300) {
            engine._splitCache = ({})
            engine._splitCacheCount = 0
        }
        engine._splitCache[exprStr] = res
        engine._splitCacheCount++
        return res
    }

    function _splitChainedUncached(exprStr) {
        var tokens = []
        var depth = 0
        var cur = ""
        var op = "+"

        for (var i = 0; i < exprStr.length; i++) {
            var c = exprStr[i]
            if (c === '(') {
                depth++
                cur += c
            } else if (c === ')') {
                depth--
                cur += c
            } else if (depth === 0 && (c === ',' || c === '+' || c === '-')) {
                if (cur.trim() !== "") {
                    tokens.push({ expr: cur.trim(), op: op })
                }
                op = c
                cur = ""
            } else {
                cur += c
            }
        }
        if (cur.trim() !== "") {
            tokens.push({ expr: cur.trim(), op: op })
        }
        return tokens
    }

    readonly property var _knownFunctions: ({
        "when": 1, "if": 1, "clamp": 1, "lerp": 1, "map": 1, "min": 1, "max": 1,
        "abs": 1, "round": 1, "sin": 1, "cos": 1, "random": 1, "once": 1, "intro": 1,
        "hover": 1, "press": 1, "spin": 1, "add": 1, "pulse": 1, "osc": 1, "wave": 1,
        "battery": 1, "audiovol": 1, "isaudioplaying": 1, "toggle": 1, "cycle": 1,
        "steptoggle": 1, "wiggle": 1
    })

    /**
     * Comprueba si una cadena es una invocación de función sintácticamente válida,
     * compuesta, macro o comando de terminal.
     */
    function isExpression(str) {
        if (!str || typeof str !== "string") return false
        var s = str.trim()
        if (s.startsWith("$")) return true
        if (/\{[^}]+\}/.test(s)) return true

        var tokens = splitChained(s)
        if (tokens.length === 0) return false
        for (var i = 0; i < tokens.length; i++) {
            var m = tokens[i].expr.match(/^([a-zA-Z_$][a-zA-Z0-9_$]*)\s*\(.*\)$/)
            if (m && engine._knownFunctions[m[1].toLowerCase()]) {
                return true
            }
        }
        return false
    }

    /**
     * Comprueba si la cadena representa una operación aritmética rápida (CAD)
     * relativa (ej. "+10", "-5", "*1.5", "/2", "+=10", "-=5") o infija ("10 + 20").
     */
    function isMathExpr(str) {
        if (!str || typeof str !== "string") return false
        var s = str.trim()
        if (isExpression(s)) return false
        if (/^(\+=|-=|\*=|\/=|[-+*\/])\s*[\d.]+$/.test(s)) return true
        if (/^[-]?[\d.]+\s*[-+*\/]\s*[\d.]+$/.test(s)) return true
        return false
    }

    /**
     * Evalúa operaciones matemáticas seguras sin utilizar eval().
     */
    function evalMath(str, currentVal, from, to) {
        if (!str || typeof str !== "string") return currentVal
        var s = str.trim()

        if (/^\+=\s*([\d.]+)$/.test(s)) {
            var n = parseFloat(s.replace("+=", ""))
            return isNaN(n) ? currentVal : (currentVal + n)
        }
        if (/^-=\s*([\d.]+)$/.test(s)) {
            var n = parseFloat(s.replace("-=", ""))
            return isNaN(n) ? currentVal : (currentVal - n)
        }
        if (/^\*=\s*([\d.]+)$/.test(s)) {
            var n = parseFloat(s.replace("*=", ""))
            return isNaN(n) ? currentVal : (currentVal * n)
        }
        if (/^\/=\s*([\d.]+)$/.test(s)) {
            var n = parseFloat(s.replace("/=", ""))
            return (!isNaN(n) && n !== 0) ? (currentVal / n) : currentVal
        }

        if (s.startsWith("+")) {
            var n = parseFloat(s.substring(1))
            return isNaN(n) ? currentVal : (currentVal + n)
        }
        if (s.startsWith("*")) {
            var n = parseFloat(s.substring(1))
            return isNaN(n) ? currentVal : (currentVal * n)
        }
        if (s.startsWith("/")) {
            var n = parseFloat(s.substring(1))
            return (!isNaN(n) && n !== 0) ? (currentVal / n) : currentVal
        }
        if (s.startsWith("-") && !/^-\d/.test(s)) {
            var n = parseFloat(s.substring(1))
            if (from !== undefined && from >= 0) {
                return isNaN(n) ? currentVal : (currentVal - n)
            }
            return isNaN(n) ? currentVal : -n
        }

        var infixMatch = s.match(/^([-\d.]+)\s*([-+*\/])\s*([\d.]+)$/)
        if (infixMatch) {
            var a = parseFloat(infixMatch[1])
            var op = infixMatch[2]
            var b = parseFloat(infixMatch[3])
            if (!isNaN(a) && !isNaN(b)) {
                if (op === "+") return a + b
                if (op === "-") return a - b
                if (op === "*") return a * b
                if (op === "/" && b !== 0) return a / b
            }
        }

        var raw = parseFloat(s)
        return isNaN(raw) ? currentVal : raw
    }

    readonly property var _reParse: /^([a-zA-Z_$][a-zA-Z0-9_$]*)\s*\((.*)\)$/
    property var _parseCache: ({})
    property int _parseCacheCount: 0

    /**
     * Parsea una expresión individual en estructura { fn: string, rawArgs: string, args: Array<string> }
     * respetando llamadas anidadas (con memoización O(1)).
     */
    function parse(str) {
        if (!str || typeof str !== "string") return null
        var hit = engine._parseCache[str]
        if (hit !== undefined) return hit
        var res = _parseUncached(str)
        if (engine._parseCacheCount > 300) {
            engine._parseCache = ({})
            engine._parseCacheCount = 0
        }
        engine._parseCache[str] = res
        engine._parseCacheCount++
        return res
    }

    function _parseUncached(str) {
        var s = str.trim()
        var match = s.match(engine._reParse)
        if (!match) return null

        var fnName = match[1].toLowerCase()
        var rawArgs = match[2]
        var args = []
        var depth = 0
        var cur = ""

        for (var i = 0; i < rawArgs.length; i++) {
            var c = rawArgs[i]
            if (c === '(') {
                depth++
                cur += c
            } else if (c === ')') {
                depth--
                cur += c
            } else if (c === ',' && depth === 0) {
                args.push(cur.trim())
                cur = ""
            } else {
                cur += c
            }
        }
        if (cur.trim() !== "") {
            args.push(cur.trim())
        }

        return {
            fn: fnName,
            rawArgs: rawArgs,
            args: args
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2b. MOTOR DE EVALUACIÓN CONDICIONAL Y OPERACIONES COMPUESTAS (ANIDABLES)
    // ─────────────────────────────────────────────────────────────────────────

    function clamp(val, minVal, maxVal) {
        return Math.max(minVal, Math.min(maxVal, val))
    }

    function lerp(a, b, t) {
        return a + (b - a) * t
    }

    function map(val, inMin, inMax, outMin, outMax) {
        if (inMax === inMin) return outMin
        var t = (val - inMin) / (inMax - inMin)
        return outMin + (outMax - outMin) * t
    }

    function randomRange(minVal, maxVal) {
        return minVal + Math.random() * (maxVal - minVal)
    }

    function _num(x) { return (typeof x === "number" && isFinite(x)) ? x.toFixed(4) : "0" }
    property var _condFnCache: ({})
    property int _condFnCount: 0

    /**
     * Evalúa una condición booleana arbitraria de forma reactiva y segura.
     * Soporta identificadores de sistema (hasMedia, isPlaying, hasCover, isCharging,
     * hasBattery, battery, isCapsLock, isWrongPassword, isHovered, isPressed)
     * y operadores lógicos/comparativos (!, &&, ||, ==, !=, <, <=, >, >=).
     */
    function evalCondition(condStr, contextObj) {
        if (!condStr || typeof condStr !== "string") return false
        var s = condStr.trim()
        if (s === "") return false
        if (s === "true" || s === "1") return true
        if (s === "false" || s === "0") return false

        // Resolución de reproductor según contexto o singleton
        var p = (contextObj && contextObj.player !== undefined) ? contextObj.player : engine.activePlayer
        var isPlayingVal = p !== null && (p.playbackState === 1 || (typeof MprisPlaybackState !== "undefined" && p.playbackState === MprisPlaybackState.Playing))
        var hasMediaVal = p !== null && !!p.trackTitle
        var hasCoverVal = p !== null && !!p.trackArtUrl
        var isHoveredVal = contextObj ? (contextObj.isWidgetHovered ?? contextObj.isHovered ?? false) : false
        var isPressedVal = contextObj ? (contextObj.isWidgetPressed ?? contextObj.isPressed ?? false) : false

        // Atajos comunes sin overhead de sustitución
        if (s === "hasMedia") return hasMediaVal
        if (s === "!hasMedia") return !hasMediaVal
        if (s === "isPlaying") return isPlayingVal
        if (s === "!isPlaying") return !isPlayingVal
        if (s === "hasCover") return hasCoverVal
        if (s === "!hasCover") return !hasCoverVal
        if (s === "isCharging") return engine.isCharging
        if (s === "!isCharging") return !engine.isCharging
        if (s === "isCapsLock") return engine.isCapsLock
        if (s === "!isCapsLock") return !engine.isCapsLock
        if (s === "isWrongPassword") return engine.isWrongPassword
        if (s === "isHovered") return isHoveredVal
        if (s === "isPressed") return isPressedVal

        // Reemplazo seguro de variables por valores primitivos
        var replaced = s
        if (s.indexOf("isPlaying") !== -1) replaced = replaced.replace(/\bisPlaying\b/g, isPlayingVal ? "true" : "false")
        if (s.indexOf("hasMedia") !== -1) replaced = replaced.replace(/\bhasMedia\b/g, hasMediaVal ? "true" : "false")
        if (s.indexOf("hasCover") !== -1) replaced = replaced.replace(/\bhasCover\b/g, hasCoverVal ? "true" : "false")
        if (s.indexOf("isCharging") !== -1) replaced = replaced.replace(/\bisCharging\b/g, engine.isCharging ? "true" : "false")
        if (s.indexOf("hasBattery") !== -1) replaced = replaced.replace(/\bhasBattery\b/g, engine.hasBattery ? "true" : "false")
        if (s.indexOf("battery") !== -1) replaced = replaced.replace(/\bbattery\b/g, _num(engine.batteryLevel))
        if (s.indexOf("isCapsLock") !== -1) replaced = replaced.replace(/\bisCapsLock\b/g, engine.isCapsLock ? "true" : "false")
        if (s.indexOf("isWrongPassword") !== -1) replaced = replaced.replace(/\bisWrongPassword\b/g, engine.isWrongPassword ? "true" : "false")
        if (s.indexOf("isHovered") !== -1) replaced = replaced.replace(/\bisHovered\b/g, isHoveredVal ? "true" : "false")
        if (s.indexOf("isPressed") !== -1) replaced = replaced.replace(/\bisPressed\b/g, isPressedVal ? "true" : "false")

        // Validación estricta con whitelist de caracteres permitidos
        var testStr = replaced.replace(/\btrue\b/g, "1").replace(/\bfalse\b/g, "0")
        if (!/^[\d.\s\(\)\+\-\*\/\%\!\&\|\=\<\>]+$/.test(testStr)) {
            console.warn("LockExpressionEngine: Expresión condicional contiene tokens no permitidos:", condStr)
            return false
        }

        try {
            var fn = engine._condFnCache[replaced]
            if (!fn) {
                fn = Function("return Boolean(" + replaced + ")")
                if (engine._condFnCount > 200) { engine._condFnCache = ({}); engine._condFnCount = 0 }
                engine._condFnCache[replaced] = fn
                engine._condFnCount++
            }
            return Boolean(fn())
        } catch(e) {
            console.warn("LockExpressionEngine: Error al evaluar condición:", condStr, e)
            return false
        }
    }

    /**
     * Evalúa recursivamente un nodo de expresión numérica o anidada.
     * Ejemplo: when(hasMedia, map(battery, 0, 100, 10, 60), 0)
     */
    function evalNode(nodeOrStr, contextObj) {
        if (typeof nodeOrStr === "number") return nodeOrStr
        if (!nodeOrStr || typeof nodeOrStr !== "string") return 0
        var s = nodeOrStr.trim()
        if (s === "") return 0

        // Sustitución de baseValue si el contexto lo provee
        if (s.indexOf("baseValue") !== -1 && contextObj && contextObj.baseValue !== undefined) {
            s = s.replace(/\bbaseValue\b/g, String(contextObj.baseValue))
        }

        // Variables directas
        if (s === "battery") return engine.batteryLevel
        if (s === "isPlaying") return engine.isAudioPlaying ? 1 : 0
        if (s === "hasMedia") return engine.hasMedia ? 1 : 0
        if (s === "hasCover") {
            var pCover = (contextObj && contextObj.player !== undefined) ? contextObj.player : engine.activePlayer
            return (pCover !== null && !!pCover.trackArtUrl) ? 1 : 0
        }
        if (s === "baseValue") return (contextObj && contextObj.baseValue !== undefined) ? contextObj.baseValue : 0

        var parsed = parse(s)
        if (!parsed) {
            if (isMathExpr(s)) {
                return evalMath(s, 0)
            }
            var n = parseFloat(s)
            return (!isNaN(n) && isFinite(n)) ? n : evalMath(s, 0)
        }

        var fn = parsed.fn
        var args = parsed.args

        if (fn === "when" || fn === "if") {
            if (args.length >= 3) {
                var cond = evalCondition(args[0], contextObj)
                return cond ? evalNode(args[1], contextObj) : evalNode(args[2], contextObj)
            } else if (args.length === 2) {
                var cond2 = evalCondition(args[0], contextObj)
                return cond2 ? evalNode(args[1], contextObj) : 0
            }
            return 0
        }
        if (fn === "clamp") {
            var v = args.length > 0 ? evalNode(args[0], contextObj) : 0
            var mn = args.length > 1 ? evalNode(args[1], contextObj) : 0
            var mx = args.length > 2 ? evalNode(args[2], contextObj) : 1
            return clamp(v, mn, mx)
        }
        if (fn === "lerp") {
            var a = args.length > 0 ? evalNode(args[0], contextObj) : 0
            var b = args.length > 1 ? evalNode(args[1], contextObj) : 1
            var t = args.length > 2 ? evalNode(args[2], contextObj) : 0.5
            return lerp(a, b, t)
        }
        if (fn === "map") {
            var mv = args.length > 0 ? evalNode(args[0], contextObj) : 0
            var imn = args.length > 1 ? evalNode(args[1], contextObj) : 0
            var imx = args.length > 2 ? evalNode(args[2], contextObj) : 100
            var omn = args.length > 3 ? evalNode(args[3], contextObj) : 0
            var omx = args.length > 4 ? evalNode(args[4], contextObj) : 1
            return map(mv, imn, imx, omn, omx)
        }
        if (fn === "min") {
            var mnA = args.length > 0 ? evalNode(args[0], contextObj) : 0
            var mnB = args.length > 1 ? evalNode(args[1], contextObj) : 0
            return Math.min(mnA, mnB)
        }
        if (fn === "max") {
            var mxA = args.length > 0 ? evalNode(args[0], contextObj) : 0
            var mxB = args.length > 1 ? evalNode(args[1], contextObj) : 0
            return Math.max(mxA, mxB)
        }
        if (fn === "abs") {
            return Math.abs(args.length > 0 ? evalNode(args[0], contextObj) : 0)
        }
        if (fn === "round") {
            return Math.round(args.length > 0 ? evalNode(args[0], contextObj) : 0)
        }
        if (fn === "sin") {
            var freq = args.length > 0 ? evalNode(args[0], contextObj) : 1
            var amp = args.length > 1 ? evalNode(args[1], contextObj) : 1
            return Math.sin(freq) * amp
        }
        if (fn === "cos") {
            var cFreq = args.length > 0 ? evalNode(args[0], contextObj) : 1
            var cAmp = args.length > 1 ? evalNode(args[1], contextObj) : 1
            return Math.cos(cFreq) * cAmp
        }
        if (fn === "random") {
            var rMin = args.length > 0 ? evalNode(args[0], contextObj) : 0
            var rMax = args.length > 1 ? evalNode(args[1], contextObj) : 1
            return randomRange(rMin, rMax)
        }

        return evalMath(s, 0)
    }

    function resolveEasing(str) {
        if (!str || typeof str !== "string") {
            return { type: Easing.OutCubic, bezierCurve: [] }
        }
        var s = str.trim()
        var lower = s.toLowerCase()

        // 1. Curvas Bézier Personalizadas: bezier(x1, y1, x2, y2) o cubic-bezier(x1, y1, x2, y2) o "x1, y1, x2, y2"
        var bezierMatch = s.match(/^(?:cubic-)?bezier\s*\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)$/i)
        if (!bezierMatch) {
            bezierMatch = s.match(/^([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)(?:\s*,\s*1(?:\.0)?\s*,\s*1(?:\.0)?)?$/)
        }
        if (bezierMatch) {
            var x1 = parseFloat(bezierMatch[1])
            var y1 = parseFloat(bezierMatch[2])
            var x2 = parseFloat(bezierMatch[3])
            var y2 = parseFloat(bezierMatch[4])
            if (!isNaN(x1) && !isNaN(y1) && !isNaN(x2) && !isNaN(y2)) {
                return {
                    type: Easing.BezierSpline,
                    bezierCurve: [x1, y1, x2, y2, 1.0, 1.0]
                }
            }
        }

        // 2. Presets de Material Design 3 / Android
        if (lower === "material" || lower === "standard") {
            return { type: Easing.BezierSpline, bezierCurve: [0.2, 0.0, 0.0, 1.0, 1.0, 1.0] }
        }
        if (lower === "decelerate") {
            return { type: Easing.BezierSpline, bezierCurve: [0.0, 0.0, 0.2, 1.0, 1.0, 1.0] }
        }
        if (lower === "accelerate") {
            return { type: Easing.BezierSpline, bezierCurve: [0.4, 0.0, 1.0, 1.0, 1.0, 1.0] }
        }
        if (lower === "emphasized") {
            return { type: Easing.BezierSpline, bezierCurve: [0.2, 0.0, 0.0, 1.0, 1.0, 1.0] }
        }

        // 3. Nombres estándar de Qt Quick
        if (lower.includes("linear")) return { type: Easing.Linear, bezierCurve: [] }

        // InOut
        if (lower === "easeinout" || lower === "inout" || lower.includes("inoutcubic")) return { type: Easing.InOutCubic, bezierCurve: [] }
        if (lower.includes("inoutquad")) return { type: Easing.InOutQuad, bezierCurve: [] }
        if (lower.includes("inoutquart")) return { type: Easing.InOutQuart, bezierCurve: [] }
        if (lower.includes("inoutquint")) return { type: Easing.InOutQuint, bezierCurve: [] }
        if (lower.includes("inoutsine") || lower === "sine") return { type: Easing.InOutSine, bezierCurve: [] }
        if (lower.includes("inoutexpo")) return { type: Easing.InOutExpo, bezierCurve: [] }
        if (lower.includes("inoutcirc")) return { type: Easing.InOutCirc, bezierCurve: [] }
        if (lower.includes("inoutback")) return { type: Easing.InOutBack, bezierCurve: [] }
        if (lower.includes("inoutbounce")) return { type: Easing.InOutBounce, bezierCurve: [] }
        if (lower.includes("inoutelastic")) return { type: Easing.InOutElastic, bezierCurve: [] }

        // In
        if (lower === "easein" || lower.includes("incubic")) return { type: Easing.InCubic, bezierCurve: [] }
        if (lower.includes("inquad")) return { type: Easing.InQuad, bezierCurve: [] }
        if (lower.includes("inquart")) return { type: Easing.InQuart, bezierCurve: [] }
        if (lower.includes("inquint")) return { type: Easing.InQuint, bezierCurve: [] }
        if (lower.includes("insine")) return { type: Easing.InSine, bezierCurve: [] }
        if (lower.includes("inexpo")) return { type: Easing.InExpo, bezierCurve: [] }
        if (lower.includes("incirc")) return { type: Easing.InCirc, bezierCurve: [] }
        if (lower.includes("inback")) return { type: Easing.InBack, bezierCurve: [] }
        if (lower.includes("inbounce")) return { type: Easing.InBounce, bezierCurve: [] }
        if (lower.includes("inelastic")) return { type: Easing.InElastic, bezierCurve: [] }

        // Out
        if (lower === "easeout" || lower.includes("outcubic")) return { type: Easing.OutCubic, bezierCurve: [] }
        if (lower.includes("outquad")) return { type: Easing.OutQuad, bezierCurve: [] }
        if (lower.includes("outquart")) return { type: Easing.OutQuart, bezierCurve: [] }
        if (lower.includes("outquint")) return { type: Easing.OutQuint, bezierCurve: [] }
        if (lower.includes("outsine")) return { type: Easing.OutSine, bezierCurve: [] }
        if (lower.includes("outexpo")) return { type: Easing.OutExpo, bezierCurve: [] }
        if (lower.includes("outcirc")) return { type: Easing.OutCirc, bezierCurve: [] }
        if (lower.includes("outback")) return { type: Easing.OutBack, bezierCurve: [] }
        if (lower.includes("outbounce")) return { type: Easing.OutBounce, bezierCurve: [] }
        if (lower.includes("outelastic")) return { type: Easing.OutElastic, bezierCurve: [] }

        return { type: Easing.OutCubic, bezierCurve: [] }
    }

    function parseEasing(str) {
        return resolveEasing(str).type
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. OBTENCIÓN DE VALOR ESCALAR POR DEFECTO / REPOSO
    // ─────────────────────────────────────────────────────────────────────────

    function getDefaultFallback(exprStr, currentVal) {
        if (!exprStr || typeof exprStr !== "string") return currentVal

        var tokens = splitChained(exprStr)
        if (tokens.length > 1) {
            for (var i = 0; i < tokens.length; i++) {
                var p = parse(tokens[i].expr)
                if (p && (p.fn === "hover" || p.fn === "press")) {
                    return getDefaultFallback(tokens[i].expr, currentVal)
                }
            }
            return getDefaultFallback(tokens[0].expr, currentVal)
        }

        var parsed = parse(exprStr)
        if (!parsed) {
            var n = parseFloat(exprStr)
            return (!isNaN(n) && isFinite(n)) ? n : currentVal
        }

        var fn = parsed.fn
        var args = parsed.args

        if (fn === "once" || fn === "intro") {
            if (args.length > 1) {
                var v1 = parseFloat(args[1])
                return (!isNaN(v1) && isFinite(v1)) ? v1 : currentVal
            } else if (args.length === 1) {
                var v0 = parseFloat(args[0])
                return (!isNaN(v0) && isFinite(v0)) ? v0 : currentVal
            }
            return currentVal
        }
        if (fn === "hover" || fn === "press") {
            var v0 = parseFloat(args[0])
            return (!isNaN(v0) && isFinite(v0)) ? v0 : currentVal
        }
        if (fn === "spin" || fn === "add") {
            return currentVal
        }
        if (fn === "pulse" || fn === "osc" || fn === "wave") {
            var v0 = parseFloat(args[0])
            return (!isNaN(v0) && isFinite(v0)) ? v0 : currentVal
        }
        if (fn === "battery") {
            var min = args.length > 0 ? parseFloat(args[0]) : 0
            var max = args.length > 1 ? parseFloat(args[1]) : 100
            var pct = (typeof BatteryState !== "undefined" && BatteryState.hasBattery) ? BatteryState.percentage : 85
            return min + (pct / 100.0) * (max - min)
        }
        if (fn === "audiovol") {
            var min = args.length > 0 ? parseFloat(args[0]) : 0
            var max = args.length > 1 ? parseFloat(args[1]) : 1
            var vol = (typeof AudioConfig !== "undefined" && AudioConfig.masterVolume !== undefined) ? AudioConfig.masterVolume : 0.7
            return min + vol * (max - min)
        }
        if (fn === "isaudioplaying") {
            var isPlaying = engine.isAudioPlaying
            var targetArg = isPlaying ? (args[0] || "1") : (args.length > 1 ? args[1] : "0")
            return getDefaultFallback(targetArg, currentVal)
        }
        if (fn === "when" || fn === "if") {
            if (args.length >= 3) {
                var c = evalCondition(args[0])
                return c ? getDefaultFallback(args[1], currentVal) : getDefaultFallback(args[2], currentVal)
            } else if (args.length === 2) {
                var c2 = evalCondition(args[0])
                return c2 ? getDefaultFallback(args[1], currentVal) : currentVal
            }
            return currentVal
        }
        if (fn === "toggle") {
            if (args.length > 0) {
                var t0 = parseFloat(args[0])
                return (!isNaN(t0) && isFinite(t0)) ? t0 : currentVal
            }
            return currentVal
        }
        if (fn === "cycle" || fn === "steptoggle") {
            if (args.length > 0) {
                var cy0 = parseFloat(args[0])
                return (!isNaN(cy0) && isFinite(cy0)) ? cy0 : currentVal
            }
            return currentVal
        }
        if (fn === "random") {
            if (args.length > 0) {
                var rd0 = parseFloat(args[0])
                return (!isNaN(rd0) && isFinite(rd0)) ? rd0 : currentVal
            }
            return currentVal
        }
        if (fn === "wiggle") {
            return currentVal
        }
        if (fn === "clamp" || fn === "map" || fn === "lerp" || fn === "min" || fn === "max" || fn === "abs" || fn === "round") {
            return evalNode(exprStr)
        }
        return currentVal
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 4. INTERPOLACIÓN DE MACROS DE TEXTO ($USER, $HOST, $BATTERY, etc.)
    // ─────────────────────────────────────────────────────────────────────────

    function interpolateMacros(str) {
        if (!str || typeof str !== "string") return ""
        if (str.indexOf("$") === -1) return str
        var out = str

        if (out.indexOf("$USERNAME") !== -1) {
            out = out.split("$USERNAME").join(engine.resolvedUsername)
        }
        if (out.indexOf("$USER") !== -1) {
            out = out.split("$USER").join(engine.resolvedUsername)
        }
        if (out.indexOf("$HOSTNAME") !== -1) {
            out = out.split("$HOSTNAME").join(engine.resolvedHostname)
        }
        if (out.indexOf("$HOST") !== -1) {
            out = out.split("$HOST").join(engine.resolvedHostname)
        }
        if (out.indexOf("$BATTERY") !== -1) {
            var b = (typeof BatteryState !== "undefined" && BatteryState.hasBattery) ? (Math.round(BatteryState.percentage) + "%") : (Math.round(engine.batteryLevel) + "%")
            out = out.split("$BATTERY").join(b)
        }
        if (out.indexOf("$TRACK") !== -1) {
            var tr = (engine.activePlayer && engine.activePlayer.trackTitle) ? engine.activePlayer.trackTitle : "No Media"
            out = out.split("$TRACK").join(tr)
        }
        if (out.indexOf("$ARTIST") !== -1) {
            var ar = (engine.activePlayer && engine.activePlayer.trackArtist) ? engine.activePlayer.trackArtist : ""
            out = out.split("$ARTIST").join(ar)
        }
        if (out.indexOf("$WEATHER_TEMP") !== -1) {
            var wt = (typeof WeatherService !== "undefined" && WeatherService.currentTemperature) ? (WeatherService.currentTemperature + "°") : "--°"
            out = out.split("$WEATHER_TEMP").join(wt)
        }
        if (out.indexOf("$DATETIME") !== -1) {
            var dt = (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate : new Date()
            out = out.split("$DATETIME").join(dt.toLocaleString())
        }
        if (out.indexOf("$DATE") !== -1) {
            var d = (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate : new Date()
            out = out.split("$DATE").join(d.toLocaleDateString())
        }

        return out
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 5. MOTOR DE COMANDOS DE TERMINAL ASÍNCRONO EN TEXTOS ({cmd})
    // ─────────────────────────────────────────────────────────────────────────

    property int activeSurfaces: 0
    readonly property bool active: activeSurfaces > 0

    function registerSurface() {
        activeSurfaces++
    }

    function unregisterSurface() {
        if (activeSurfaces > 0) activeSurfaces--
    }
    property bool allowCommands: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.allowCommands !== undefined) ? LockscreenConfig.allowCommands : false
    property var allowedCommandBinaries: ["date", "uptime", "cat", "uname", "whoami", "hostname", "echo", "printf", "awk", "sed", "cut", "head", "tail", "wc", "free", "df", "sensors", "playerctl"]
    property var cmdCache: ({})
    property var _usedCommands: ({})
    property var pendingCmds: []
    signal commandsUpdated()

    /**
     * Comprueba si el comando está en la lista blanca y no intenta invocar escalada de privilegios.
     */
    function isCommandAllowed(cmd) {
        if (!cmd || typeof cmd !== "string") return false
        var s = cmd.trim()
        if (s === "") return false
        var firstToken = s.split(/\s+/)[0]
        var binary = firstToken.split("/").pop()
        if (engine.allowedCommandBinaries.indexOf(binary) === -1) return false
        if (/\b(sudo|doas|pkexec|su)\b/i.test(s)) return false
        return true
    }

    function isForbiddenCommand(cmd) {
        return !isCommandAllowed(cmd)
    }

    Process {
        id: cmdRunner
        property string activeCmd: ""
        property string outBuffer: ""
        running: false

        stdout: SplitParser {
            onRead: line => {
                if (cmdRunner.outBuffer.length < 512) {
                    cmdRunner.outBuffer += (cmdRunner.outBuffer === "" ? "" : " ") + line.trim()
                    if (cmdRunner.outBuffer.length > 512) {
                        cmdRunner.outBuffer = cmdRunner.outBuffer.substring(0, 512)
                    }
                }
            }
        }

        onExited: (code, status) => {
            var res = cmdRunner.outBuffer.trim()
            var c = cmdRunner.activeCmd
            cmdRunner.outBuffer = ""
            cmdRunner.activeCmd = ""

            var newCache = Object.assign({}, engine.cmdCache)
            newCache[c] = (code === 0 || res !== "") ? res : "[sin salida]"
            engine.cmdCache = newCache
            engine.commandsUpdated()

            engine.processNextCmd()
        }
    }

    function processNextCmd() {
        var gmActive = (typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)
        if (!engine.active || gmActive) return
        if (cmdRunner.running) return
        if (pendingCmds.length === 0) return

        var nextCmd = pendingCmds.shift()
        cmdRunner.activeCmd = nextCmd
        cmdRunner.outBuffer = ""
        // timeout de seguridad con -k 1s 3s para evitar bloqueos por comandos interactivos y matar procesos hijos
        cmdRunner.command = ["bash", "-c", "timeout -k 1s 3s bash -c \"$1\"", "_", nextCmd]
        cmdRunner.running = true
    }

    function requestCommand(cmd) {
        var gmActive = (typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)
        if (!engine.active || gmActive || !engine.allowCommands) return
        if (!isCommandAllowed(cmd)) return
        if (cmdCache[cmd] !== undefined) return
        if (cmdRunner.activeCmd === cmd) return
        if (pendingCmds.indexOf(cmd) !== -1) return

        pendingCmds.push(cmd)
        processNextCmd()
    }

    /**
     * Refresco automático periódico de comandos terminales cada 6 segundos
     * para que widgets tipo {uptime -p} o {cat /sys/...} se mantengan vivos.
     * Solo refresca comandos que siguen en uso y poda los obsoletos del caché.
     */
    Timer {
        id: cmdRefreshTimer
        interval: 6000
        repeat: true
        running: engine.active && engine.allowCommands && Object.keys(engine.cmdCache).length > 0 && !(typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)
        onTriggered: {
            for (var cached in engine.cmdCache) {
                if (!engine._usedCommands[cached]) {
                    delete engine.cmdCache[cached]
                }
            }
            for (var cmd in engine._usedCommands) {
                if (engine.pendingCmds.indexOf(cmd) === -1 && cmdRunner.activeCmd !== cmd) {
                    engine.pendingCmds.push(cmd)
                }
            }
            engine.processNextCmd()
        }
    }

    /**
     * Interpola todos los bloques {comando} en una cadena de texto.
     * Si los comandos están desactivados o no están en la lista blanca, devuelve aviso seguro.
     */
    function interpolateCommands(str) {
        if (!str || typeof str !== "string") return ""
        if (str.indexOf("{") === -1 || str.indexOf("}") === -1) return str

        if (!engine.allowCommands) {
            return str.replace(/\{([^}]+)\}/g, "[comandos desactivados]")
        }

        return str.replace(/\{([^}]+)\}/g, function(match, cmd) {
            var c = cmd.trim()
            if (!isCommandAllowed(c)) {
                return "[No permitido: comando no autorizado]"
            }
            engine._usedCommands[c] = true
            if (engine.cmdCache[c] !== undefined) {
                return engine.cmdCache[c]
            }
            Qt.callLater(function() { engine.requestCommand(c) })
            return "[cargando...]"
        })
    }
}
