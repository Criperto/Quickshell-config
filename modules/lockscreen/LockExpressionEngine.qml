pragma Singleton
import QtQuick
import quickshell 1.0

Item {
    id: engine

    // ─────────────────────────────────────────────────────────────────────────
    // 1. CLASIFICACIÓN Y VALIDACIÓN DE EXPRESIONES
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Comprueba si una cadena es una invocación de función sintácticamente válida
     * o una macro de texto (ej. "hover(1, 2)", "spin(45)", "$USER").
     */
    function isExpression(str) {
        if (!str || typeof str !== "string") return false
        var s = str.trim()
        if (s.startsWith("$")) return true
        return /^[a-zA-Z_$][a-zA-Z0-9_$]*\s*\(.*\)$/.test(s)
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
        if (/^[\d.]+\s*[-+*\/]\s*[\d.]+$/.test(s)) return true
        return false
    }

    /**
     * Evalúa operaciones matemáticas seguras sin utilizar eval().
     */
    function evalMath(str, currentVal, from, to) {
        if (!str || typeof str !== "string") return currentVal
        var s = str.trim()

        // Operadores de asignación compuesta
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

        // Operadores relativos directos (+10, *2, /2, -5)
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
        if (s.startsWith("-")) {
            var n = parseFloat(s.substring(1))
            if (from !== undefined && from >= 0) {
                return isNaN(n) ? currentVal : (currentVal - n)
            }
            return isNaN(n) ? currentVal : -n
        }

        // Aritmética infija estándar (A + B, A - B, A * B, A / B)
        var infixMatch = s.match(/^([\d.]+)\s*([-+*\/])\s*([\d.]+)$/)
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

    // ─────────────────────────────────────────────────────────────────────────
    // 2. PARSER DE EXPRESIONES (MANEJO DE PARÉNTESIS ANIDADOS)
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Parsea una expresión en estructura { fn: string, rawArgs: string, args: Array<string> }
     * respetando funciones anidadas como isAudioPlaying(spin(45), 0).
     */
    function parse(str) {
        if (!str || typeof str !== "string") return null
        var s = str.trim()
        var match = s.match(/^([a-zA-Z_$][a-zA-Z0-9_$]*)\s*\((.*)\)$/)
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

    function parseEasing(str) {
        if (!str) return Easing.OutCubic
        var s = str.trim().toLowerCase()
        if (s.includes("inoutquad")) return Easing.InOutQuad
        if (s.includes("inquad")) return Easing.InQuad
        if (s.includes("outquad")) return Easing.OutQuad
        if (s.includes("inoutsine") || s.includes("sine")) return Easing.InOutSine
        if (s.includes("outback")) return Easing.OutBack
        if (s.includes("inoutcubic")) return Easing.InOutCubic
        if (s.includes("linear")) return Easing.Linear
        return Easing.OutCubic
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. OBTENCIÓN DE VALOR ESCALAR POR DEFECTO / REPOSO
    // ─────────────────────────────────────────────────────────────────────────

    function getDefaultFallback(exprStr, currentVal) {
        var parsed = parse(exprStr)
        if (!parsed) {
            var n = parseFloat(exprStr)
            return (!isNaN(n) && isFinite(n)) ? n : currentVal
        }

        var fn = parsed.fn
        var args = parsed.args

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
            var isPlaying = (typeof MediaPlayerState !== "undefined" && MediaPlayerState.isPlaying)
            var targetArg = isPlaying ? (args[0] || "1") : (args.length > 1 ? args[1] : "0")
            return getDefaultFallback(targetArg, currentVal)
        }
        return currentVal
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 4. INTERPOLACIÓN DE MACROS DE TEXTO ($USER, $BATTERY, etc.)
    // ─────────────────────────────────────────────────────────────────────────

    function interpolateMacros(str) {
        if (!str || typeof str !== "string") return ""
        var out = str

        if (out.indexOf("$USER") !== -1) {
            var u = (typeof UserInfo !== "undefined" && UserInfo.userName) ? UserInfo.userName : "User"
            out = out.split("$USER").join(u)
        }
        if (out.indexOf("$HOST") !== -1) {
            var h = (typeof UserInfo !== "undefined" && UserInfo.hostName) ? UserInfo.hostName : "Host"
            out = out.split("$HOST").join(h)
        }
        if (out.indexOf("$BATTERY") !== -1) {
            var b = (typeof BatteryState !== "undefined" && BatteryState.hasBattery) ? (Math.round(BatteryState.percentage) + "%") : "100%"
            out = out.split("$BATTERY").join(b)
        }
        if (out.indexOf("$TRACK") !== -1) {
            var tr = (typeof MediaPlayerState !== "undefined" && MediaPlayerState.title) ? MediaPlayerState.title : "No Media"
            out = out.split("$TRACK").join(tr)
        }
        if (out.indexOf("$ARTIST") !== -1) {
            var ar = (typeof MediaPlayerState !== "undefined" && MediaPlayerState.artist) ? MediaPlayerState.artist : ""
            out = out.split("$ARTIST").join(ar)
        }
        if (out.indexOf("$WEATHER_TEMP") !== -1) {
            var wt = (typeof WeatherService !== "undefined" && WeatherService.currentTemperature) ? (WeatherService.currentTemperature + "°") : "--°"
            out = out.split("$WEATHER_TEMP").join(wt)
        }
        if (out.indexOf("$DATE") !== -1) {
            var d = new Date()
            var dStr = d.toLocaleDateString()
            out = out.split("$DATE").join(dStr)
        }

        return out
    }
}
