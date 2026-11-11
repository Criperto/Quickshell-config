pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import CripertoShell 1.0
import "LockExprCore.js" as LockExprCore
import "LockFunctions.js" as LockFunctions

Item {
    id: engine

    // ─────────────────────────────────────────────────────────────────────────
    // 0. ESTADO MULTIMEDIA Y SISTEMA PARA EXPRESIONES CONDICIONALES
    // ─────────────────────────────────────────────────────────────────────────

    readonly property var activePlayer: LockEnv.activePlayer
    readonly property bool isAudioPlaying: LockEnv.isAudioPlaying
    readonly property bool hasMedia: LockEnv.hasMedia
    readonly property bool hasCover: LockEnv.hasCover
    readonly property bool hasBattery: LockEnv.hasBattery
    readonly property bool isCharging: LockEnv.isCharging
    readonly property real batteryLevel: LockEnv.batteryPercentage
    property var lockContext: null
    readonly property bool isCapsLock: {
        try {
            if (lockContext && lockContext.capsLockActive !== undefined) {
                return Boolean(lockContext.capsLockActive)
            }
        } catch(e) {}
        return Boolean(LockEnv.capsLockActive)
    }
    readonly property bool isWrongPassword: {
        if (LockEnv.hasSimOverride("isWrongPassword")) {
            return Boolean(LockEnv.simOverrides.isWrongPassword)
        }
        try {
            if (lockContext && lockContext.showFailure !== undefined) {
                return Boolean(lockContext.showFailure)
            }
        } catch(e) {}
        return false
    }

    readonly property real t: LockEnv.t
    readonly property real mediaProgress: LockEnv.mediaProgress
    readonly property real mediaPosition: LockEnv.mediaPosition
    readonly property real mediaLength: LockEnv.mediaLength
    readonly property int isShuffle: LockEnv.isShuffle
    readonly property int isLoop: LockEnv.isLoop
    readonly property bool canNext: LockEnv.canNext
    readonly property bool canPrev: LockEnv.canPrev
    readonly property real screenW: LockEnv.screenW
    readonly property real screenH: LockEnv.screenH
    readonly property real volume: LockEnv.volume
    readonly property int hour: LockEnv.hour
    readonly property int minute: LockEnv.minute
    readonly property real second: LockEnv.second
    readonly property real millisecond: LockEnv.millisecond

    property int contextRevision: 0
    onHourChanged: contextRevision++
    onMinuteChanged: contextRevision++
    onSecondChanged: contextRevision++
    onHasCoverChanged: contextRevision++
    onHasMediaChanged: contextRevision++
    onIsAudioPlayingChanged: contextRevision++
    onHasBatteryChanged: contextRevision++
    onIsChargingChanged: contextRevision++
    onBatteryLevelChanged: contextRevision++
    onIsCapsLockChanged: contextRevision++
    onIsWrongPasswordChanged: contextRevision++
    onActivePlayerChanged: contextRevision++
    onCanNextChanged: contextRevision++
    onCanPrevChanged: contextRevision++
    onIsShuffleChanged: contextRevision++
    onIsLoopChanged: contextRevision++
    onMediaProgressChanged: contextRevision++

    Connections {
        target: LockEnv
        function onSimOverridesChanged() { engine.contextRevision++ }
    }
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

    property var _splitCache: new Map()
    readonly property int _maxCacheSize: 2000

    /**
     * Divide expresiones encadenadas por coma (',') o sumadas ('+', '-')
     * respetando paréntesis anidados y comillas (con memoización O(1)).
     */
    function splitChained(exprStr) {
        if (!exprStr || typeof exprStr !== "string") return []
        var hit = engine._splitCache.get(exprStr)
        if (hit !== undefined) return hit
        var res = _splitChainedUncached(exprStr)
        if (engine._splitCache.size >= engine._maxCacheSize) {
            engine._splitCache.delete(engine._splitCache.keys().next().value)
        }
        engine._splitCache.set(exprStr, res)
        return res
    }

    function _splitChainedUncached(exprStr) {
        var tokens = []
        var depth = 0
        var cur = ""
        var op = "+"
        var inQuote = null

        for (var i = 0; i < exprStr.length; i++) {
            var c = exprStr[i]
            if (inQuote) {
                if (c === inQuote && (i === 0 || exprStr[i - 1] !== '\\')) {
                    inQuote = null
                }
                cur += c
            } else if (c === '"' || c === "'") {
                inQuote = c
                cur += c
            } else if (c === '(') {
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

    readonly property var _knownFunctions: LockFunctions.getKnownMap()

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
            if (m && LockFunctions.has(m[1].toLowerCase())) {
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
    property var _parseCache: new Map()

    /**
     * Parsea una expresión individual en estructura { fn: string, rawArgs: string, args: Array<string> }
     * respetando llamadas anidadas y strings con comillas (con memoización O(1)).
     */
    function parse(str) {
        if (!str || typeof str !== "string") return null
        var hit = engine._parseCache.get(str)
        if (hit !== undefined) return hit
        var res = _parseUncached(str)
        if (engine._parseCache.size >= engine._maxCacheSize) {
            engine._parseCache.delete(engine._parseCache.keys().next().value)
        }
        engine._parseCache.set(str, res)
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
        var inQuote = null

        for (var i = 0; i < rawArgs.length; i++) {
            var c = rawArgs[i]
            if (inQuote) {
                if (c === inQuote && (i === 0 || rawArgs[i - 1] !== '\\')) {
                    inQuote = null
                }
                cur += c
            } else if (c === '"' || c === "'") {
                inQuote = c
                cur += c
            } else if (c === '(') {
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

    /**
     * Evalúa una condición booleana arbitraria de forma reactiva y segura delegando en el parser AST.
     * Soporta identificadores de sistema y operadores lógicos/comparativos sin usar eval() ni Function().
     */
    function evalCondition(condStr, contextObj) {
        return LockExprCore.evalCondition(condStr, contextObj, engine)
    }

    /**
     * Evalúa recursivamente un nodo de expresión numérica o anidada mediante AST Pratt.
     * Ejemplo: when(hasMedia, map(battery, 0, 100, 10, 60), 0)
     */
    function evalNode(nodeOrStr, contextObj) {
        return LockExprCore.evalNode(nodeOrStr, contextObj, engine)
    }

    function hasState(name, scopeId) {
        return (typeof LockStateStore !== "undefined") ? LockStateStore.has(name, scopeId) : false
    }

    function getState(name, scopeId) {
        return (typeof LockStateStore !== "undefined") ? LockStateStore.get(name, scopeId) : 0
    }

    function getAnimSlotValue(scopeId, condStr, motionStr, delayMs) {
        if (typeof LockAnimSlots !== "undefined" && typeof LockAnimSlots.getOrCreateValue === "function") {
            return LockAnimSlots.getOrCreateValue(scopeId, condStr, motionStr, delayMs)
        }
        return undefined
    }

    function readElementProp(alias, propName) {
        if (typeof LockElementRegistry !== "undefined" && typeof LockElementRegistry.readProp === "function") {
            return LockElementRegistry.readProp(alias, propName)
        }
        return undefined
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2c. METADATOS DE PROPIEDADES (PropertyMeta - B5)
    // ─────────────────────────────────────────────────────────────────────────

    readonly property var propertyMeta: ({
        "rotation": "angle",
        "perspectiveX": "angle",
        "perspectiveY": "angle",
        "circleStart": "angle",
        "circleSweep": "angle",

        "posX": "offset",
        "posY": "offset",
        "groupOffsetX": "offset",
        "groupOffsetY": "offset",

        "width": "size",
        "height": "size",
        "baseWidth": "size",
        "baseHeight": "size",
        "groupWidth": "size",
        "groupHeight": "size",
        "fontSize": "size",
        "baseFontSize": "size",
        "letterSpacing": "size",
        "strokeWidth": "size",
        "circleRadius": "size",
        "radiusUniform": "size",
        "radiusTopLeft": "size",
        "radiusTopRight": "size",
        "radiusBottomLeft": "size",
        "radiusBottomRight": "size",
        "depthCutoutThreshold": "size",
        "perspectiveDistance": "size",

        "scaleX": "scale",
        "scaleY": "scale",
        "uniformScale": "scale",
        "parallaxFactor": "scale",
        "pivotX": "scale",
        "pivotY": "scale",

        "elementOpacity": "opacity",
        "fillAlpha": "opacity",
        "strokeAlpha": "opacity",

        "anim": "anim"
    })

    function getPropertyType(propName) {
        if (!propName) return "other"
        return engine.propertyMeta[propName] || "other"
    }

    function getDefaultEpsilon(propName) {
        var t = getPropertyType(propName)
        if (t === "offset" || t === "size") return 0.5
        if (t === "angle") return 0.1
        if (t === "scale") return 0.001
        if (t === "opacity" || t === "anim") return 0.002
        return 0.5
    }

    function isAdditiveProperty(propName) {
        var t = getPropertyType(propName)
        return t === "angle" || t === "offset"
    }

    function resolveEasing(strOrObj, propName, fallbackMotion) {
        if (!strOrObj) {
            if (fallbackMotion) return resolveEasing(fallbackMotion, propName)
            return { kind: "ease", type: Easing.OutCubic, bezierCurve: [] }
        }
        var defaultEps = getDefaultEpsilon(propName)
        if (typeof strOrObj === "object") {
            var kind = (strOrObj.kind || strOrObj.type) === "spring" ? "spring" : "ease"
            if (kind === "spring") {
                return {
                    kind: "spring",
                    type: Easing.OutCubic,
                    spring: strOrObj.spring !== undefined ? Number(strOrObj.spring) : 10.0,
                    damping: strOrObj.damping !== undefined ? Number(strOrObj.damping) : 0.65,
                    mass: strOrObj.mass !== undefined ? Number(strOrObj.mass) : 1.0,
                    epsilon: strOrObj.epsilon !== undefined ? Number(strOrObj.epsilon) : defaultEps,
                    modulus: strOrObj.modulus !== undefined ? Number(strOrObj.modulus) : 0
                }
            } else {
                return {
                    kind: "ease",
                    type: strOrObj.type !== undefined ? strOrObj.type : Easing.OutCubic,
                    duration: strOrObj.duration !== undefined ? Number(strOrObj.duration) : 150,
                    bezierCurve: strOrObj.bezierCurve || []
                }
            }
        }
        var str = String(strOrObj)
        var s = str.trim()
        if ((s.startsWith('"') && s.endsWith('"')) || (s.startsWith("'") && s.endsWith("'"))) {
            s = s.slice(1, -1).trim()
        }
        var lower = s.toLowerCase()

        // 0. Spring tokens y presets
        var defaultEps = getDefaultEpsilon(propName)

        if (lower === "springsmooth") {
            return { kind: "spring", type: Easing.OutCubic, spring: 7.5, damping: 0.92, mass: 1.0, epsilon: defaultEps, modulus: 0 }
        }
        if (lower === "springsoft") {
            return { kind: "spring", type: Easing.OutCubic, spring: 6.0, damping: 0.8, mass: 1.0, epsilon: defaultEps, modulus: 0 }
        }
        if (lower === "springsnappy") {
            return { kind: "spring", type: Easing.OutCubic, spring: 14.0, damping: 0.7, mass: 1.0, epsilon: defaultEps, modulus: 0 }
        }
        if (lower === "springbouncy") {
            return { kind: "spring", type: Easing.OutCubic, spring: 10.0, damping: 0.35, mass: 1.0, epsilon: defaultEps, modulus: 0 }
        }
        if (lower === "spring") {
            return { kind: "spring", type: Easing.OutCubic, spring: 10.0, damping: 0.65, mass: 1.0, epsilon: defaultEps, modulus: 0 }
        }

        var springMatch = s.match(/^(?:spring|springsmooth|springsoft|springsnappy|springbouncy)\s*\((.*)\)$/i)
        if (springMatch) {
            var prefix = s.match(/^[a-zA-Z]+/)[0].toLowerCase()
            var baseK = 10.0, baseD = 0.65, baseM = 1.0
            if (prefix === "springsmooth") { baseK = 7.5; baseD = 0.92; }
            else if (prefix === "springsoft") { baseK = 6.0; baseD = 0.8; }
            else if (prefix === "springsnappy") { baseK = 14.0; baseD = 0.7; }
            else if (prefix === "springbouncy") { baseK = 10.0; baseD = 0.35; }

            var argsStr = springMatch[1].trim()
            if (argsStr === "") {
                return { kind: "spring", type: Easing.OutCubic, spring: baseK, damping: baseD, mass: baseM, epsilon: defaultEps, modulus: 0 }
            }
            var parts = argsStr.split(",").map(p => parseFloat(p.trim()))
            var spVal = (!isNaN(parts[0]) && parts.length > 0) ? parts[0] : baseK
            var dpVal = (parts.length > 1 && !isNaN(parts[1])) ? parts[1] : baseD
            var msVal = (parts.length > 2 && !isNaN(parts[2])) ? parts[2] : baseM
            var epVal = (parts.length > 3 && !isNaN(parts[3])) ? parts[3] : defaultEps
            var modVal = (parts.length > 4 && !isNaN(parts[4])) ? parts[4] : 0
            return {
                kind: "spring",
                type: Easing.OutCubic,
                spring: spVal,
                damping: dpVal,
                mass: msVal,
                epsilon: epVal,
                modulus: modVal
            }
        }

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
                    kind: "ease",
                    type: Easing.BezierSpline,
                    bezierCurve: [x1, y1, x2, y2, 1.0, 1.0]
                }
            }
        }

        // 2. Presets de Material Design 3 / Android
        if (lower === "material" || lower === "standard") {
            return { kind: "ease", type: Easing.BezierSpline, bezierCurve: [0.2, 0.0, 0.0, 1.0, 1.0, 1.0] }
        }
        if (lower === "decelerate") {
            return { kind: "ease", type: Easing.BezierSpline, bezierCurve: [0.0, 0.0, 0.2, 1.0, 1.0, 1.0] }
        }
        if (lower === "accelerate") {
            return { kind: "ease", type: Easing.BezierSpline, bezierCurve: [0.4, 0.0, 1.0, 1.0, 1.0, 1.0] }
        }
        if (lower === "emphasized") {
            return { kind: "ease", type: Easing.BezierSpline, bezierCurve: [0.2, 0.0, 0.0, 1.0, 1.0, 1.0] }
        }

        // 3. Nombres estándar de Qt Quick
        if (lower.includes("linear")) return { kind: "ease", type: Easing.Linear, bezierCurve: [] }

        // InOut
        if (lower === "easeinout" || lower === "inout" || lower.includes("inoutcubic")) return { kind: "ease", type: Easing.InOutCubic, bezierCurve: [] }
        if (lower.includes("inoutquad")) return { kind: "ease", type: Easing.InOutQuad, bezierCurve: [] }
        if (lower.includes("inoutquart")) return { kind: "ease", type: Easing.InOutQuart, bezierCurve: [] }
        if (lower.includes("inoutquint")) return { kind: "ease", type: Easing.InOutQuint, bezierCurve: [] }
        if (lower.includes("inoutsine") || lower === "sine") return { kind: "ease", type: Easing.InOutSine, bezierCurve: [] }
        if (lower.includes("inoutexpo")) return { kind: "ease", type: Easing.InOutExpo, bezierCurve: [] }
        if (lower.includes("inoutcirc")) return { kind: "ease", type: Easing.InOutCirc, bezierCurve: [] }
        if (lower.includes("inoutback")) return { kind: "ease", type: Easing.InOutBack, bezierCurve: [] }
        if (lower.includes("inoutbounce")) return { kind: "ease", type: Easing.InOutBounce, bezierCurve: [] }
        if (lower.includes("inoutelastic")) return { kind: "ease", type: Easing.InOutElastic, bezierCurve: [] }

        // In
        if (lower === "easein" || lower.includes("incubic")) return { kind: "ease", type: Easing.InCubic, bezierCurve: [] }
        if (lower.includes("inquad")) return { kind: "ease", type: Easing.InQuad, bezierCurve: [] }
        if (lower.includes("inquart")) return { kind: "ease", type: Easing.InQuart, bezierCurve: [] }
        if (lower.includes("inquint")) return { kind: "ease", type: Easing.InQuint, bezierCurve: [] }
        if (lower.includes("insine")) return { kind: "ease", type: Easing.InSine, bezierCurve: [] }
        if (lower.includes("inexpo")) return { kind: "ease", type: Easing.InExpo, bezierCurve: [] }
        if (lower.includes("incirc")) return { kind: "ease", type: Easing.InCirc, bezierCurve: [] }
        if (lower.includes("inback")) return { kind: "ease", type: Easing.InBack, bezierCurve: [] }
        if (lower.includes("inbounce")) return { kind: "ease", type: Easing.InBounce, bezierCurve: [] }
        if (lower.includes("inelastic")) return { kind: "ease", type: Easing.InElastic, bezierCurve: [] }

        // Out
        if (lower === "easeout" || lower.includes("outcubic")) return { kind: "ease", type: Easing.OutCubic, bezierCurve: [] }
        if (lower.includes("outquad")) return { kind: "ease", type: Easing.OutQuad, bezierCurve: [] }
        if (lower.includes("outquart")) return { kind: "ease", type: Easing.OutQuart, bezierCurve: [] }
        if (lower.includes("outquint")) return { kind: "ease", type: Easing.OutQuint, bezierCurve: [] }
        if (lower.includes("outsine")) return { kind: "ease", type: Easing.OutSine, bezierCurve: [] }
        if (lower.includes("outexpo")) return { kind: "ease", type: Easing.OutExpo, bezierCurve: [] }
        if (lower.includes("outcirc")) return { kind: "ease", type: Easing.OutCirc, bezierCurve: [] }
        if (lower.includes("outback")) return { kind: "ease", type: Easing.OutBack, bezierCurve: [] }
        if (lower.includes("outbounce")) return { kind: "ease", type: Easing.OutBounce, bezierCurve: [] }
        if (lower.includes("outelastic")) return { kind: "ease", type: Easing.OutElastic, bezierCurve: [] }

        return { kind: "ease", type: Easing.OutCubic, bezierCurve: [] }
    }

    function parseEasing(str, propName) {
        return resolveEasing(str, propName).type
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
            var pct = LockEnv.batteryPercentage
            return min + (pct / 100.0) * (max - min)
        }
        if (fn === "audiovol") {
            var min = args.length > 0 ? parseFloat(args[0]) : 0
            var max = args.length > 1 ? parseFloat(args[1]) : 1
            var vol = LockEnv.masterVolume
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
            var b = Math.round(LockEnv.batteryPercentage) + "%"
            out = out.split("$BATTERY").join(b)
        }
        if (out.indexOf("$TRACK") !== -1) {
            var tr = LockEnv.mediaTitle ? LockEnv.mediaTitle : "No Media"
            out = out.split("$TRACK").join(tr)
        }
        if (out.indexOf("$ARTIST") !== -1) {
            var ar = LockEnv.mediaArtist
            out = out.split("$ARTIST").join(ar)
        }
        if (out.indexOf("$WEATHER_TEMP") !== -1) {
            var wt = LockEnv.currentTemperature ? (LockEnv.currentTemperature + "°") : "--°"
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
    property bool allowCommands: LockEnv.allowCommands
    property var allowedCommandBinaries: ["date", "uptime", "cat", "uname", "whoami", "hostname", "echo", "printf", "cut", "head", "tail", "wc", "free", "df", "sensors", "playerctl"]
    readonly property var allowedCatPrefixes: [
        "/sys/class/power_supply/",
        "/sys/class/thermal/",
        "/proc/loadavg",
        "/proc/uptime",
        "/proc/meminfo"
    ]
    property var cmdCache: ({})
    property var _usedCommands: ({})
    property var pendingCmds: []
    signal commandsUpdated()

    /**
     * Comprueba si el comando está en la lista blanca, no contiene metacaracteres de shell (S1)
     * y las rutas de cat están dentro de los prefijos permitidos.
     */
    function isCommandAllowed(cmd) {
        if (!cmd || typeof cmd !== "string") return false
        var s = cmd.trim()
        if (s === "") return false

        // S1: Rechazar metacaracteres peligrosos de shell o saltos de línea
        if (/[\;&|<>\$`()\\{}\n\r]/.test(s)) return false

        var tokens = s.split(/\s+/)
        var firstToken = tokens[0]
        var binary = firstToken.split("/").pop()
        if (engine.allowedCommandBinaries.indexOf(binary) === -1) return false

        // S1: Restricción estricta de rutas permitidas para 'cat'
        if (binary === "cat") {
            if (tokens.length < 2) return false
            for (var i = 1; i < tokens.length; i++) {
                var p = tokens[i]
                if (p.startsWith("-")) continue
                var ok = false
                for (var j = 0; j < engine.allowedCatPrefixes.length; j++) {
                    if (p.startsWith(engine.allowedCatPrefixes[j])) {
                        ok = true
                        break
                    }
                }
                if (!ok) return false
            }
        }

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
        if (!engine.active || LockEnv.gamemodeActive) return
        if (cmdRunner.running) return
        if (pendingCmds.length === 0) return

        var nextCmd = pendingCmds.shift()
        cmdRunner.activeCmd = nextCmd
        cmdRunner.outBuffer = ""
        // S1: Ejecución directa con timeout sin bash -c para eliminar riesgos de inyección
        var tokens = nextCmd.trim().split(/\s+/)
        cmdRunner.command = ["timeout", "-k", "1s", "3s"].concat(tokens)
        cmdRunner.running = true
    }

    function requestCommand(cmd) {
        if (!engine.active || LockEnv.gamemodeActive || !engine.allowCommands) return
        if (!isCommandAllowed(cmd)) return
        if (cmdCache[cmd] !== undefined) return
        if (cmdRunner.activeCmd === cmd) return
        if (pendingCmds.indexOf(cmd) !== -1) return

        pendingCmds.push(cmd)
        processNextCmd()
    }

    /**
     * Refresco automático periódico de comandos terminales cada 6 segundos.
     * B9: Poda los comandos que no han sido solicitados en los últimos 12 segundos (mark & sweep).
     */
    Timer {
        id: cmdRefreshTimer
        interval: 6000
        repeat: true
        running: engine.active && engine.allowCommands && Object.keys(engine.cmdCache).length > 0 && !LockEnv.gamemodeActive
        onTriggered: {
            var now = Date.now()
            var newCache = Object.assign({}, engine.cmdCache)
            var newUsed = Object.assign({}, engine._usedCommands)
            for (var c in newUsed) {
                if (now - newUsed[c] > 12000) {
                    delete newUsed[c]
                    delete newCache[c]
                }
            }
            engine._usedCommands = newUsed
            engine.cmdCache = newCache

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
            engine._usedCommands[c] = Date.now()
            if (engine.cmdCache[c] !== undefined) {
                return engine.cmdCache[c]
            }
            Qt.callLater(function() { engine.requestCommand(c) })
            return "[cargando...]"
        })
    }
}

