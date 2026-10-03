pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Item {
    id: engine

    // ─────────────────────────────────────────────────────────────────────────
    // 1. RESOLUCIÓN DE IDENTIDAD DE SISTEMA ($USER, $HOST)
    // ─────────────────────────────────────────────────────────────────────────

    FileView {
        id: hostnameFile
        path: "/etc/hostname"
        preload: true
        printErrors: false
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
        var fromFile = hostnameFile.text()
        if (fromFile && fromFile.trim() !== "") return fromFile.trim()
        return "localhost"
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. PARSER Y CLASIFICACIÓN DE EXPRESIONES (COMPUESTAS & SIMPLES)
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Divide expresiones encadenadas por coma (',') o sumadas ('+', '-')
     * respetando paréntesis anidados.
     * Ejemplo: "hover(1, 1.15), press(0.88)" -> [{ expr: "hover(1, 1.15)", op: "+" }, { expr: "press(0.88)", op: "," }]
     */
    function splitChained(exprStr) {
        if (!exprStr || typeof exprStr !== "string") return []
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
            if (/^[a-zA-Z_$][a-zA-Z0-9_$]*\s*\(.*\)$/.test(tokens[i].expr)) {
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
        if (/^[\d.]+\s*[-+*\/]\s*[\d.]+$/.test(s)) return true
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
        if (s.startsWith("-")) {
            var n = parseFloat(s.substring(1))
            if (from !== undefined && from >= 0) {
                return isNaN(n) ? currentVal : (currentVal - n)
            }
            return isNaN(n) ? currentVal : -n
        }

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

    /**
     * Parsea una expresión individual en estructura { fn: string, rawArgs: string, args: Array<string> }
     * respetando llamadas anidadas como isAudioPlaying(spin(45), 0).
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
            var isPlaying = (typeof MediaPlayerState !== "undefined" && !!MediaPlayerState.isPlaying)
            var targetArg = isPlaying ? (args[0] || "1") : (args.length > 1 ? args[1] : "0")
            return getDefaultFallback(targetArg, currentVal)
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

        if (out.indexOf("$USER") !== -1) {
            out = out.split("$USER").join(engine.resolvedUsername)
        }
        if (out.indexOf("$HOST") !== -1) {
            out = out.split("$HOST").join(engine.resolvedHostname)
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

    // ─────────────────────────────────────────────────────────────────────────
    // 5. MOTOR DE COMANDOS DE TERMINAL ASÍNCRONO EN TEXTOS ({cmd})
    // ─────────────────────────────────────────────────────────────────────────

    property bool active: true
    property var cmdCache: ({})
    property var pendingCmds: []
    signal commandsUpdated()

    /**
     * Comprueba si el comando intenta invocar sudo, doas, pkexec o su.
     * Si es así, se rechaza de inmediato sin ejecutar ningún proceso.
     */
    function isForbiddenCommand(cmd) {
        if (!cmd || typeof cmd !== "string") return true
        var s = cmd.trim()
        return /\b(sudo|doas|pkexec|su)\b/i.test(s)
    }

    Process {
        id: cmdRunner
        property string activeCmd: ""
        property string outBuffer: ""
        running: false

        stdout: SplitParser {
            onRead: line => {
                cmdRunner.outBuffer += (cmdRunner.outBuffer === "" ? "" : " ") + line.trim()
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
        if (!engine.active || GamemodeService.gamemodeActive) return
        if (cmdRunner.running) return
        if (pendingCmds.length === 0) return

        var nextCmd = pendingCmds.shift()
        cmdRunner.activeCmd = nextCmd
        cmdRunner.outBuffer = ""
        // timeout de seguridad de 3 segundos para evitar bloqueos por comandos interactivos
        cmdRunner.command = ["bash", "-c", "timeout 3s bash -c \"$1\"", "_", nextCmd]
        cmdRunner.running = true
    }

    function requestCommand(cmd) {
        if (!engine.active || GamemodeService.gamemodeActive) return
        if (isForbiddenCommand(cmd)) return
        if (cmdCache[cmd] !== undefined) return
        if (cmdRunner.activeCmd === cmd) return
        if (pendingCmds.indexOf(cmd) !== -1) return

        pendingCmds.push(cmd)
        processNextCmd()
    }

    /**
     * Refresco automático periódico de comandos terminales cada 6 segundos
     * para que widgets tipo {uptime -p} o {cat /sys/...} se mantengan vivos.
     */
    Timer {
        id: cmdRefreshTimer
        interval: 6000
        repeat: true
        running: engine.active && Object.keys(engine.cmdCache).length > 0 && !GamemodeService.gamemodeActive
        onTriggered: {
            for (var cmd in engine.cmdCache) {
                if (engine.pendingCmds.indexOf(cmd) === -1 && cmdRunner.activeCmd !== cmd) {
                    engine.pendingCmds.push(cmd)
                }
            }
            engine.processNextCmd()
        }
    }

    /**
     * Interpola todos los bloques {comando} en una cadena de texto.
     * Si el comando usa sudo, devuelve un mensaje de bloqueo seguro.
     */
    function interpolateCommands(str) {
        if (!str || typeof str !== "string") return ""
        if (str.indexOf("{") === -1 || str.indexOf("}") === -1) return str

        return str.replace(/\{([^}]+)\}/g, function(match, cmd) {
            var c = cmd.trim()
            if (isForbiddenCommand(c)) {
                return "[No permitido: sudo no soportado]"
            }
            if (engine.cmdCache[c] !== undefined) {
                return engine.cmdCache[c]
            }
            engine.requestCommand(c)
            return "[cargando...]"
        })
    }
}
