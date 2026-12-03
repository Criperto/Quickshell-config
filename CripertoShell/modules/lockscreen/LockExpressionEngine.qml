pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import CripertoShell 1.0
import "LockExprCore.js" as LockExprCore
import "LockFunctions.js" as LockFunctions
import "LockAuthMessages.js" as LockAuthMessages

Item {
    id: engine

    // 0. estado multimedia y sistema para expresiones condicionales

    readonly property var activePlayer: LockEnv.activePlayer
    readonly property bool isAudioPlaying: LockEnv.isAudioPlaying
    readonly property bool hasMedia: LockEnv.hasMedia
    readonly property bool hasCover: LockEnv.hasCover
    readonly property bool hasBattery: LockEnv.hasBattery
    readonly property bool isCharging: LockEnv.isCharging
    readonly property real batteryLevel: LockEnv.batteryPercentage
    property var lockContext: null
    readonly property bool isCapsLock: {
        if (LockEnv.hasSimOverride("isCapsLock")) {
            return Boolean(LockEnv.simOverrides.isCapsLock)
        }
        if (lockContext && lockContext.capsLockActive !== undefined) {
            return Boolean(lockContext.capsLockActive)
        }
        return Boolean(LockEnv.capsLockActive)
    }
    readonly property bool isWrongPassword: {
        if (LockEnv.hasSimOverride("isWrongPassword")) {
            return Boolean(LockEnv.simOverrides.isWrongPassword)
        }
        if (lockContext && lockContext.showFailure !== undefined) {
            return Boolean(lockContext.showFailure)
        }
        return false
    }
    readonly property string pendingPowerAction: LockEnv.pendingPowerAction
    readonly property bool hasPendingPowerAction: LockEnv.hasPendingPowerAction
    readonly property bool fingerprintAvailable: LockEnv.fingerprintAvailable
    readonly property bool fingerprintScanning: LockEnv.fingerprintScanning
    readonly property string fingerprintState: LockEnv.fingerprintState
    readonly property string pamMessage: LockEnv.pamMessage
    readonly property int lockoutSeconds: LockEnv.lockoutSeconds
    readonly property string keyboardLayout: LockEnv.keyboardLayoutShort
    readonly property string keyboardLayoutFull: LockEnv.keyboardLayoutFull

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
    readonly property real liveMillisecond: LockEnv.hasSimOverride("millisecond")
        ? LockEnv.millisecond
        : ((LockEnv.t >= 0 && LockClock.running) ? new Date().getMilliseconds() : LockEnv.millisecond)
    readonly property bool canDismissNotif: (typeof LockscreenConfig === "undefined" || LockscreenConfig.allowNotifDismissOnLock === true)

    function primeSysStats() { if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed) }
    function primeAudioPeak() { if (!LockEnv.exprUsesAudioPeak) Qt.callLater(LockEnv.ensureAudioPeakPrimed) }
    function primeAudioBands() { if (!LockEnv.exprUsesAudioBands) Qt.callLater(LockEnv.ensureAudioBandsPrimed) }
    function audioBand(idx, lo, hi) { return LockEnv.audioBand(idx, lo, hi) }
    function readElementProp(alias, propName, sName) {
        return (typeof LockElementRegistry !== "undefined") ? LockElementRegistry.readProp(alias, propName, sName) : 0
    }
    readonly property bool isMuted: LockEnv.isMuted
    readonly property bool isRecording: LockEnv.isRecording
    readonly property bool isMicActive: LockEnv.isMicActive
    readonly property int notifCount: LockEnv.notifCount
    readonly property bool isDnd: LockEnv.isDnd
    readonly property bool isNight: LockEnv.isNight
    readonly property real dayProgress: LockEnv.dayProgress
    readonly property real weatherTemp: LockEnv.weatherTemp
    readonly property int passwordLength: {
        if (LockEnv.hasSimOverride("passwordLength")) return LockEnv.passwordLength
        if (lockContext && lockContext.currentText !== undefined) return String(lockContext.currentText).length
        return LockEnv.passwordLength
    }
    readonly property bool isTypingPassword: {
        if (LockEnv.hasSimOverride("isTypingPassword")) return LockEnv.isTypingPassword
        return passwordLength > 0
    }
    readonly property string authState: {
        if (LockEnv.hasSimOverride("authState")) return LockEnv.authState
        if (lockContext) {
            if (lockContext.unlockInProgress) return "checking"
            if (lockContext.showFailure) return "fail"
            if (isTypingPassword) return "typing"
        }
        return LockEnv.authState
    }
    readonly property real cpuUsage: LockEnv.cpuUsage
    readonly property real ramUsage: LockEnv.ramUsage
    readonly property real cpuTemp: LockEnv.cpuTemp
    readonly property real gpuTemp: LockEnv.gpuTemp
    readonly property real netDownKbps: LockEnv.netDownKbps
    readonly property real netUpKbps: LockEnv.netUpKbps
    readonly property bool isWifiConnected: LockEnv.isWifiConnected
    readonly property int wifiSignal: LockEnv.wifiSignal
    readonly property string wifiSsid: LockEnv.wifiSsid
    readonly property bool isVpnActive: LockEnv.isVpnActive
    readonly property real audioPeak: LockEnv.audioPeak
    readonly property var audioBands: LockEnv.audioBands
    readonly property int audioRevision: LockEnv._audioRev

    onLockContextChanged: {
        if (LockEnv.lockContextRef !== lockContext) {
            LockEnv.lockContextRef = lockContext
        }
        contextRevision++
    }

    property int contextRevision: 0
    property int typingRevision: 0
    property int secondRevision: 0
    onHourChanged: contextRevision++
    onMinuteChanged: contextRevision++
    onSecondChanged: secondRevision++
    onHasCoverChanged: contextRevision++
    onHasMediaChanged: contextRevision++
    onIsAudioPlayingChanged: contextRevision++
    onHasBatteryChanged: contextRevision++
    onIsChargingChanged: contextRevision++
    onBatteryLevelChanged: contextRevision++
    onIsCapsLockChanged: contextRevision++
    onIsWrongPasswordChanged: contextRevision++
    onPendingPowerActionChanged: contextRevision++
    onFingerprintAvailableChanged: contextRevision++
    onFingerprintScanningChanged: contextRevision++
    onFingerprintStateChanged: contextRevision++
    onPamMessageChanged: contextRevision++
    onLockoutSecondsChanged: contextRevision++
    onKeyboardLayoutChanged: contextRevision++
    onKeyboardLayoutFullChanged: contextRevision++
    onActivePlayerChanged: contextRevision++
    onCanNextChanged: contextRevision++
    onCanPrevChanged: contextRevision++
    onIsShuffleChanged: contextRevision++
    onIsLoopChanged: contextRevision++
    onMediaProgressChanged: contextRevision++
    onIsMutedChanged: contextRevision++
    onIsRecordingChanged: contextRevision++
    onIsMicActiveChanged: contextRevision++
    onVolumeChanged: contextRevision++
    onNotifCountChanged: contextRevision++
    onIsDndChanged: contextRevision++
    onIsNightChanged: contextRevision++
    onDayProgressChanged: secondRevision++
    onWeatherTempChanged: contextRevision++
    onPasswordLengthChanged: typingRevision++
    onIsTypingPasswordChanged: typingRevision++
    onAuthStateChanged: typingRevision++
    onCpuUsageChanged: contextRevision++
    onRamUsageChanged: contextRevision++
    onCpuTempChanged: contextRevision++
    onGpuTempChanged: contextRevision++
    onNetDownKbpsChanged: contextRevision++
    onNetUpKbpsChanged: contextRevision++
    onIsWifiConnectedChanged: contextRevision++
    onWifiSignalChanged: contextRevision++
    onWifiSsidChanged: contextRevision++
    onIsVpnActiveChanged: contextRevision++

    Connections {
        target: LockEnv
        function onSimOverridesChanged() { engine.contextRevision++ }
        function onMediaAccentChanged() { engine.contextRevision++ }
        function onMediaAlbumChanged() { engine.contextRevision++ }
        function onCurrentLyricChanged() { engine.contextRevision++ }
        function onUptimeTextChanged() { engine.contextRevision++ }
    }
    // 1. resolución de identidad de sistema ($user, $host)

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

    // 2. parser y clasificación de expresiones (compuestas & simples)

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
    readonly property var _knownColors: ({
        "accent": true, "mediaaccent": true, "text": true, "background": true, "surface": true,
        "muted": true, "subtext": true, "border": true, "white": true, "black": true,
        "warning": true, "danger": true, "success": true,
        "color0": true, "color1": true, "color2": true, "color3": true,
        "color4": true, "color5": true, "color6": true, "color7": true,
        "color8": true, "color9": true, "color10": true, "color11": true,
        "color12": true, "color13": true, "color14": true, "color15": true
    })

    function _astHasDynamicNode(node) {
        if (!node || typeof node !== "object") return false
        if (node.type === "call") return LockFunctions.has(node.name)
        if (node.type === "ident") return true
        if (node.type === "ternary") return true
        if (node.type === "unary") return _astHasDynamicNode(node.expr)
        if (node.type === "binary") return _astHasDynamicNode(node.left) || _astHasDynamicNode(node.right)
        return false
    }

    function _validateAstFunctions(node) {
        if (!node || typeof node !== "object") return ""
        if (node.type === "call") {
            var fnName = (node.name || "").toLowerCase()
            if (!LockFunctions.has(fnName)) {
                return I18n.t("lockscreen.expr.unknown_fn", "Unknown function: '%1'").replace("%1", String(node.name))
            }
            var meta = LockFunctions.get(fnName)
            var argc = node.args ? node.args.length : 0
            if (meta && argc < meta.minArgs) {
                return I18n.t("lockscreen.expr.min_args", "%1() requires at least %2 argument(s)").replace("%1", fnName).replace("%2", String(meta.minArgs))
            }
            if (meta && meta.maxArgs > 0 && argc > meta.maxArgs) {
                return I18n.t("lockscreen.expr.max_args", "%1() accepts at most %2 argument(s)").replace("%1", fnName).replace("%2", String(meta.maxArgs))
            }
            if (node.args) {
                for (var i = 0; i < node.args.length; i++) {
                    var err = _validateAstFunctions(node.args[i])
                    if (err !== "") return err
                }
            }
            return ""
        }
        if (node.type === "unary") return _validateAstFunctions(node.expr)
        if (node.type === "binary") {
            return _validateAstFunctions(node.left) || _validateAstFunctions(node.right)
        }
        if (node.type === "ternary") {
            return _validateAstFunctions(node.cond) || _validateAstFunctions(node.consequent) || _validateAstFunctions(node.alternate)
        }
        return ""
    }

    /**
     * Comprueba si una cadena es una invocación de función sintácticamente válida,
     * compuesta, ternaria, con variables de entorno, macro o comando de terminal.
     */
    function isExpression(str) {
        if (!str || typeof str !== "string") return false
        var s = str.trim()
        if (s === "") return false
        if (s.startsWith("$")) return true
        if (/\{[^}]+\}/.test(s)) return true
        if (/^-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?$/.test(s)) return false
        if (isMathExpr(s)) return false

        var tokens = splitChained(s)
        for (var i = 0; i < tokens.length; i++) {
            var m = tokens[i].expr.match(/^([a-zA-Z_$][a-zA-Z0-9_$]*)\s*\(.*\)$/)
            if (m && LockFunctions.has(m[1].toLowerCase())) {
                return true
            }
        }

        // Soporte completo para ternarios, comparaciones y fórmulas con variables (ej. 300 * mediaProgress)
        var parsedRes = LockExprCore.parseWithError(s, I18n)
        if (parsedRes && parsedRes.ast && _astHasDynamicNode(parsedRes.ast)) {
            return true
        }
        return false
    }

    /**
     * Valida una expresión o valor sin descartar errores silenciosamente.
     * Devuelve { valid: bool, error: string, isExpression: bool }.
     */
    function validateExpression(str, expectedKind) {
        if (!str || typeof str !== "string") {
            return { valid: false, error: I18n.t("lockscreen.expr.empty_input", "Empty input"), isExpression: false }
        }
        var s = str.trim()
        if (s === "") {
            return { valid: true, error: "", isExpression: false }
        }

        if (expectedKind === "color") {
            if (s.startsWith("#") && (/^#[0-9a-fA-F]{3}$/.test(s) || /^#[0-9a-fA-F]{6}$/.test(s) || /^#[0-9a-fA-F]{8}$/.test(s))) {
                return { valid: true, error: "", isExpression: false }
            }
            if (/^[0-9a-fA-F]{6}$/.test(s) || /^[0-9a-fA-F]{8}$/.test(s) || _knownColors[s.toLowerCase()]) {
                return { valid: true, error: "", isExpression: false }
            }
            var colTokens = splitChained(s)
            if (colTokens.length > 0) {
                var firstParsed = parse(colTokens[0].expr)
                if (firstParsed && LockFunctions.has(firstParsed.fn)) {
                    var meta = LockFunctions.get(firstParsed.fn)
                    if (meta && firstParsed.args.length < meta.minArgs) {
                        return { valid: false, error: I18n.t("lockscreen.expr.min_args", "%1() requires at least %2 argument(s)").replace("%1", firstParsed.fn).replace("%2", String(meta.minArgs)), isExpression: true }
                    }
                    return { valid: true, error: "", isExpression: true }
                }
            }
            var qIdx = s.indexOf("?")
            if (qIdx !== -1 && s.indexOf(":", qIdx) !== -1) {
                var condPart = s.slice(0, qIdx).trim()
                var condCheck = LockExprCore.parseWithError(condPart, I18n)
                if (!condCheck.ast) {
                    return { valid: false, error: condCheck.error || I18n.t("lockscreen.expr.invalid_ternary_cond", "Invalid ternary condition"), isExpression: true }
                }
                return { valid: true, error: "", isExpression: true }
            }
            return { valid: false, error: I18n.t("lockscreen.expr.invalid_color_fn", "Invalid color or function (use #hex, theme key or function)"), isExpression: false }
        }

        if (/^-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?$/.test(s)) {
            return { valid: true, error: "", isExpression: false }
        }
        if (isMathExpr(s)) {
            return { valid: true, error: "", isExpression: false }
        }

        var parts = splitChained(s)
        var allChainedFuncsValid = parts.length > 1
        if (allChainedFuncsValid) {
            for (var pIdx = 0; pIdx < parts.length; pIdx++) {
                var pm = parts[pIdx].expr.match(/^([a-zA-Z_$][a-zA-Z0-9_$]*)\s*\(.*\)$/)
                if (!pm || !LockFunctions.has(pm[1].toLowerCase())) {
                    allChainedFuncsValid = false
                    break
                }
            }
            if (allChainedFuncsValid) {
                return { valid: true, error: "", isExpression: true }
            }
        }

        var res = LockExprCore.parseWithError(s, I18n)
        if (!res.ast) {
            return { valid: false, error: res.error || I18n.t("lockscreen.expr.syntax_error", "Syntax error"), isExpression: false }
        }
        var fnErr = _validateAstFunctions(res.ast)
        if (fnErr !== "") {
            return { valid: false, error: fnErr, isExpression: false }
        }
        return { valid: true, error: "", isExpression: _astHasDynamicNode(res.ast) }
    }

    /**
     * Comprueba si la cadena representa una operación aritmética rápida (CAD)
     * relativa (ej. "+10", "-5", "*1.5", "/2", "+=10", "-=5") o infija ("10 + 20").
     */
    function isMathExpr(str) {
        if (!str || typeof str !== "string") return false
        var s = str.trim()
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

        if (s.startsWith("-") && !s.startsWith("-=")) {
            var negVal = parseFloat(s.substring(1))
            if (!/^-\d/.test(s) && from !== undefined && from >= 0) {
                return isNaN(negVal) ? currentVal : (currentVal - negVal)
            }
            return isNaN(negVal) ? currentVal : -negVal
        }

        if (LockExprCore.isCadExpr(s)) {
            return LockExprCore.evalCad(s, currentVal, from, to)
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
                if (depth < 0) return null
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

    // 2b. MOTOR DE EVALUACIÓN CONDICIONAL Y OPERACIONES COMPUESTAS (ANIDABLES)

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

    function normalizeConditionStr(condStr) {
        return LockExprCore.normalizeConditionStr(condStr)
    }

    function hasState(name, scopeId) {
        return (typeof LockStateStore !== "undefined") ? LockStateStore.has(name, scopeId) : false
    }

    function getState(name, scopeId) {
        return (typeof LockStateStore !== "undefined") ? LockStateStore.get(name, scopeId) : 0
    }

    function getAnimSlotValue(scopeId, condStr, motionStr, delayMs, extraCtx) {
        if (typeof LockAnimSlots !== "undefined" && typeof LockAnimSlots.getOrCreateValue === "function") {
            return LockAnimSlots.getOrCreateValue(scopeId, condStr, motionStr, delayMs, extraCtx)
        }
        return undefined
    }

    // 2c. METADATOS DE PROPIEDADES (PropertyMeta - B5)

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

    readonly property var _springPresets: ({
        "springsmooth": { k: 7.5,  d: 0.92 },
        "springsoft":   { k: 6.0,  d: 0.80 },
        "springsnappy": { k: 14.0, d: 0.70 },
        "springbouncy": { k: 10.0, d: 0.35 },
        "spring":       { k: 10.0, d: 0.65 }
    })

    readonly property var _materialPresets: ({
        "material":   [0.2, 0.0, 0.0, 1.0, 1.0, 1.0],
        "standard":   [0.2, 0.0, 0.0, 1.0, 1.0, 1.0],
        "decelerate": [0.0, 0.0, 0.2, 1.0, 1.0, 1.0],
        "accelerate": [0.4, 0.0, 1.0, 1.0, 1.0, 1.0],
        "emphasized": [0.2, 0.0, 0.0, 1.0, 1.0, 1.0]
    })

    readonly property var _easingTable: [
        ["linear",        Easing.Linear],
        ["inoutcubic",    Easing.InOutCubic],
        ["inoutquad",     Easing.InOutQuad],
        ["inoutquart",    Easing.InOutQuart],
        ["inoutquint",    Easing.InOutQuint],
        ["inoutsine",     Easing.InOutSine],
        ["inoutexpo",     Easing.InOutExpo],
        ["inoutcirc",     Easing.InOutCirc],
        ["inoutback",     Easing.InOutBack],
        ["inoutbounce",   Easing.InOutBounce],
        ["inoutelastic",  Easing.InOutElastic],
        ["incubic",       Easing.InCubic],
        ["inquad",        Easing.InQuad],
        ["inquart",       Easing.InQuart],
        ["inquint",       Easing.InQuint],
        ["insine",        Easing.InSine],
        ["inexpo",        Easing.InExpo],
        ["incirc",        Easing.InCirc],
        ["inback",        Easing.InBack],
        ["inbounce",      Easing.InBounce],
        ["inelastic",     Easing.InElastic],
        ["outcubic",      Easing.OutCubic],
        ["outquad",       Easing.OutQuad],
        ["outquart",      Easing.OutQuart],
        ["outquint",      Easing.OutQuint],
        ["outsine",       Easing.OutSine],
        ["outexpo",       Easing.OutExpo],
        ["outcirc",       Easing.OutCirc],
        ["outback",       Easing.OutBack],
        ["outbounce",     Easing.OutBounce],
        ["outelastic",    Easing.OutElastic]
    ]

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
            }
            return {
                kind: "ease",
                type: strOrObj.type !== undefined ? strOrObj.type : Easing.OutCubic,
                duration: strOrObj.duration !== undefined ? Number(strOrObj.duration) : 150,
                bezierCurve: strOrObj.bezierCurve || []
            }
        }
        var s = String(strOrObj).trim()
        if ((s.startsWith('"') && s.endsWith('"')) || (s.startsWith("'") && s.endsWith("'"))) {
            s = s.slice(1, -1).trim()
        }
        var lower = s.toLowerCase()

        // 0. Spring tokens y presets
        if (_springPresets[lower]) {
            var sp = _springPresets[lower]
            return { kind: "spring", type: Easing.OutCubic, spring: sp.k, damping: sp.d, mass: 1.0, epsilon: defaultEps, modulus: 0 }
        }
        if (/^\d+(?:\.\d+)?$/.test(lower)) {
            return { kind: "ease", duration: Math.max(10, Math.round(Number(lower))), type: Easing.OutCubic, bezierCurve: [] }
        }

        var springMatch = s.match(/^(?:spring|springsmooth|springsoft|springsnappy|springbouncy)\s*\((.*)\)$/i)
        if (springMatch) {
            var prefix = s.match(/^[a-zA-Z]+/)[0].toLowerCase()
            var base = _springPresets[prefix] || _springPresets["spring"]
            var argsStr = springMatch[1].trim()
            if (argsStr === "") {
                return { kind: "spring", type: Easing.OutCubic, spring: base.k, damping: base.d, mass: 1.0, epsilon: defaultEps, modulus: 0 }
            }
            var parts = argsStr.split(",").map(p => parseFloat(p.trim()))
            return {
                kind: "spring",
                type: Easing.OutCubic,
                spring:  (parts.length > 0 && !isNaN(parts[0])) ? parts[0] : base.k,
                damping: (parts.length > 1 && !isNaN(parts[1])) ? parts[1] : base.d,
                mass:    (parts.length > 2 && !isNaN(parts[2])) ? parts[2] : 1.0,
                epsilon: (parts.length > 3 && !isNaN(parts[3])) ? parts[3] : defaultEps,
                modulus: (parts.length > 4 && !isNaN(parts[4])) ? parts[4] : 0
            }
        }

        // 1. Curvas Bézier Personalizadas
        var bezierMatch = s.match(/^(?:cubic-)?bezier\s*\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)$/i)
            || s.match(/^([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)(?:\s*,\s*1(?:\.0)?\s*,\s*1(?:\.0)?)?$/)
        if (bezierMatch) {
            var x1 = parseFloat(bezierMatch[1]), y1 = parseFloat(bezierMatch[2])
            var x2 = parseFloat(bezierMatch[3]), y2 = parseFloat(bezierMatch[4])
            if (!isNaN(x1) && !isNaN(y1) && !isNaN(x2) && !isNaN(y2)) {
                return { kind: "ease", type: Easing.BezierSpline, bezierCurve: [x1, y1, x2, y2, 1.0, 1.0] }
            }
        }

        // 2. Presets de Material Design 3 / Android
        if (_materialPresets[lower]) {
            return { kind: "ease", type: Easing.BezierSpline, bezierCurve: _materialPresets[lower] }
        }

        // 3. Nombres estándar de Qt Quick
        if (lower === "easeinout" || lower === "inout") return { kind: "ease", type: Easing.InOutCubic, bezierCurve: [] }
        if (lower === "sine") return { kind: "ease", type: Easing.InOutSine, bezierCurve: [] }
        if (lower === "easein") return { kind: "ease", type: Easing.InCubic, bezierCurve: [] }
        if (lower === "easeout") return { kind: "ease", type: Easing.OutCubic, bezierCurve: [] }

        for (var i = 0; i < _easingTable.length; i++) {
            if (lower.includes(_easingTable[i][0])) {
                return { kind: "ease", type: _easingTable[i][1], bezierCurve: [] }
            }
        }

        return { kind: "ease", type: Easing.OutCubic, bezierCurve: [] }
    }

    function parseEasing(str, propName) {
        return resolveEasing(str, propName).type
    }

    // 3. obtención de valor escalar por defecto / reposo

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
        if (fn === "clamp" || fn === "map" || fn === "lerp" || fn === "min" || fn === "max" || fn === "abs" || fn === "round" || fn === "remapclamp" || fn === "saw" || fn === "triangle" || fn === "pingpong" || fn === "stagger" || fn === "smooth" || fn === "smoothstep") {
            return evalNode(exprStr)
        }
        return currentVal
    }

    // 4. INTERPOLACIÓN DE MACROS Y EXPRESIONES DE TEXTO ($USER, $WRONG_PASS, {{ expr }}, etc.)

    function resolveTextMacro(macroName, overrides) {
        var ov = overrides || ({})
        if (macroName === "$WRONG_PASS") {
            if (!engine.isWrongPassword) return ""
            return (ov.wrongPasswordText && String(ov.wrongPasswordText).trim() !== "")
                ? String(ov.wrongPasswordText)
                : I18n.t("lockscreen.wrong_password", "Incorrect password")
        }
        if (macroName === "$CAPSLOCK") {
            if (!engine.isCapsLock) return ""
            return (ov.capsLockText && String(ov.capsLockText).trim() !== "")
                ? String(ov.capsLockText)
                : I18n.t("lockscreen.capslock_on", "⇪ Caps Lock active")
        }
        if (macroName === "$PAM_MSG") {
            return engine.pamMessage ? String(engine.pamMessage) : ""
        }
        if (macroName === "$FAILLOCK") {
            var secs = Number(engine.lockoutSeconds) || 0
            if (secs <= 0) return ""
            return I18n.t("lockscreen.faillock_wait", "Account locked (%1s remaining)").replace("%1", String(secs))
        }
        if (macroName === "$POWER_ACTION") {
            if (!engine.hasPendingPowerAction) return ""
            var actTpl = (ov.actionRequiredText && String(ov.actionRequiredText).trim() !== "") ? String(ov.actionRequiredText) : ""
            return LockAuthMessages.formatActionMessage(engine.pendingPowerAction, actTpl, I18n)
        }
        if (macroName === "$FINGERPRINT") {
            if (!engine.fingerprintAvailable) return ""
            var fst = engine.fingerprintState
            if (fst === "scanning") return I18n.t("lockscreen.fp_scanning", "Place your finger on the reader")
            if (fst === "no_match") return I18n.t("lockscreen.fp_no_match", "Fingerprint not recognized")
            if (fst === "error") return I18n.t("lockscreen.fp_error", "Fingerprint reader error")
            if (fst === "match") return I18n.t("lockscreen.fp_match", "Fingerprint verified")
            return I18n.t("lockscreen.fp_ready", "Fingerprint ready")
        }
        if (macroName === "$KB_LAYOUT_FULL") {
            return engine.keyboardLayoutFull ? String(engine.keyboardLayoutFull) : ""
        }
        if (macroName === "$KB_LAYOUT") {
            return engine.keyboardLayout ? String(engine.keyboardLayout) : ""
        }
        if (macroName === "$CPU_TEMP") {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            return Math.round(LockEnv.cpuTemp) + "°C"
        }
        if (macroName === "$GPU_TEMP") {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            return Math.round(LockEnv.gpuTemp) + "°C"
        }
        if (macroName === "$NET_DOWN") {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            var dn = Number(LockEnv.netDownKbps) || 0
            return dn < 1024 ? (Math.round(dn) + " KB/s") : ((dn / 1024.0).toFixed(1) + " MB/s")
        }
        if (macroName === "$NET_UP") {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            var up = Number(LockEnv.netUpKbps) || 0
            return up < 1024 ? (Math.round(up) + " KB/s") : ((up / 1024.0).toFixed(1) + " MB/s")
        }
        if (macroName === "$WIFI_SSID") {
            return LockEnv.wifiSsid || (LockEnv.isWifiConnected ? "Connected" : I18n.t("lockscreen.widgets.offline", "Offline"))
        }
        return ""
    }

    function interpolateTextExpressions(str, contextObj, overrides) {
        if (!str || typeof str !== "string") return ""
        if (str.indexOf("{{") === -1 || str.indexOf("}}") === -1) return str
        var evalCtx = (contextObj && typeof contextObj === "object") ? Object.assign({}, contextObj) : ({})
        if (overrides && typeof overrides === "object") {
            evalCtx.textOverrides = overrides
        }
        return str.replace(/\{\{([\s\S]*?)\}\}/g, function(match, expr) {
            var clean = String(expr || "").trim()
            if (clean === "") return ""
            var res = LockExprCore.evalValue(clean, evalCtx, engine)
            if (res === undefined || res === null || res === false) return ""
            return String(res)
        })
    }

    function interpolateMacros(str, overrides) {
        if (!str || typeof str !== "string") return ""
        if (str.indexOf("$") === -1) return str
        var out = str

        if (out.indexOf("$WRONG_PASS") !== -1) {
            out = out.split("$WRONG_PASS").join(resolveTextMacro("$WRONG_PASS", overrides))
        }
        if (out.indexOf("$CAPSLOCK") !== -1) {
            out = out.split("$CAPSLOCK").join(resolveTextMacro("$CAPSLOCK", overrides))
        }
        if (out.indexOf("$PAM_MSG") !== -1) {
            out = out.split("$PAM_MSG").join(resolveTextMacro("$PAM_MSG", overrides))
        }
        if (out.indexOf("$FAILLOCK") !== -1) {
            out = out.split("$FAILLOCK").join(resolveTextMacro("$FAILLOCK", overrides))
        }
        if (out.indexOf("$POWER_ACTION") !== -1) {
            out = out.split("$POWER_ACTION").join(resolveTextMacro("$POWER_ACTION", overrides))
        }
        if (out.indexOf("$FINGERPRINT") !== -1) {
            out = out.split("$FINGERPRINT").join(resolveTextMacro("$FINGERPRINT", overrides))
        }
        if (out.indexOf("$KB_LAYOUT_FULL") !== -1) {
            out = out.split("$KB_LAYOUT_FULL").join(resolveTextMacro("$KB_LAYOUT_FULL", overrides))
        }
        if (out.indexOf("$KB_LAYOUT") !== -1) {
            out = out.split("$KB_LAYOUT").join(resolveTextMacro("$KB_LAYOUT", overrides))
        }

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
            var tr = LockEnv.mediaTitle ? LockEnv.mediaTitle : I18n.t("lockscreen.media_no_playback", "No Playback")
            out = out.split("$TRACK").join(tr)
        }
        if (out.indexOf("$ARTIST") !== -1) {
            var ar = LockEnv.mediaArtist
            out = out.split("$ARTIST").join(ar)
        }
        if (out.indexOf("$WEATHER_TEMP") !== -1) {
            var wtNum = Number(LockEnv.currentTemperature)
            var wt = (LockEnv.currentTemperature !== null && LockEnv.currentTemperature !== undefined && !isNaN(wtNum)) ? (wtNum + "°") : "--°"
            out = out.split("$WEATHER_TEMP").join(wt)
        }
        if (out.indexOf("$WEATHER_DESC") !== -1) {
            var wdesc = (typeof WeatherService !== "undefined" && WeatherService.conditionText) ? String(WeatherService.conditionText) : ""
            out = out.split("$WEATHER_DESC").join(wdesc)
        }
        if (out.indexOf("$TEMP_FEELS") !== -1) {
            var wf = (typeof WeatherService !== "undefined" && WeatherService.feelsLike !== undefined && !isNaN(Number(WeatherService.feelsLike)))
                ? (Math.round(Number(WeatherService.feelsLike)) + "°") : "--°"
            out = out.split("$TEMP_FEELS").join(wf)
        }
        if (out.indexOf("$CITY") !== -1) {
            var wcity = (typeof WeatherService !== "undefined" && WeatherService.cityName) ? String(WeatherService.cityName) : ""
            out = out.split("$CITY").join(wcity)
        }
        if (out.indexOf("$ALBUM") !== -1) {
            out = out.split("$ALBUM").join(LockEnv.mediaAlbum || "")
        }
        if (out.indexOf("$LYRIC") !== -1) {
            out = out.split("$LYRIC").join(LockEnv.currentLyric || "")
        }
        if (out.indexOf("$UPTIME") !== -1) {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            out = out.split("$UPTIME").join(LockEnv.uptimeText || "0m")
        }
        if (out.indexOf("$DISTRO") !== -1) {
            var dstr = (typeof DistroInfo !== "undefined" && (DistroInfo.prettyName || DistroInfo.name))
                ? String(DistroInfo.prettyName || DistroInfo.name) : "Linux"
            out = out.split("$DISTRO").join(dstr)
        }
        if (out.indexOf("$KERNEL") !== -1) {
            var kern = (typeof DistroInfo !== "undefined" && DistroInfo.kernelVersion) ? String(DistroInfo.kernelVersion) : ""
            out = out.split("$KERNEL").join(kern)
        }
        if (out.indexOf("$NOTIFS") !== -1) {
            out = out.split("$NOTIFS").join(String(LockEnv.notifCount))
        }
        if (out.indexOf("$CPU_TEMP") !== -1) {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            out = out.split("$CPU_TEMP").join(Math.round(LockEnv.cpuTemp) + "°C")
        }
        if (out.indexOf("$CPU") !== -1) {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            out = out.split("$CPU").join(Math.round(LockEnv.cpuUsage) + "%")
        }
        if (out.indexOf("$RAM") !== -1) {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            out = out.split("$RAM").join(Math.round(LockEnv.ramUsage) + "%")
        }
        if (out.indexOf("$GPU_TEMP") !== -1) {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            out = out.split("$GPU_TEMP").join(Math.round(LockEnv.gpuTemp) + "°C")
        }
        if (out.indexOf("$NET_DOWN") !== -1) {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            var dn = Number(LockEnv.netDownKbps) || 0
            out = out.split("$NET_DOWN").join(dn < 1024 ? (Math.round(dn) + " KB/s") : ((dn / 1024.0).toFixed(1) + " MB/s"))
        }
        if (out.indexOf("$NET_UP") !== -1) {
            if (!LockEnv.exprUsesSysStats) Qt.callLater(LockEnv.ensureSysStatsPrimed)
            var up = Number(LockEnv.netUpKbps) || 0
            out = out.split("$NET_UP").join(up < 1024 ? (Math.round(up) + " KB/s") : ((up / 1024.0).toFixed(1) + " MB/s"))
        }
        if (out.indexOf("$WIFI_SSID") !== -1) {
            out = out.split("$WIFI_SSID").join(LockEnv.wifiSsid || (LockEnv.isWifiConnected ? "Connected" : I18n.t("lockscreen.widgets.offline", "Offline")))
        }
        if (out.indexOf("$DATETIME") !== -1) {
            var dt = (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate : new Date()
            out = out.split("$DATETIME").join(dt.toLocaleString())
        }
        if (out.indexOf("$DATE") !== -1) {
            var d = (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate : new Date()
            out = out.split("$DATE").join(d.toLocaleDateString())
        }
        if (out.indexOf("$DAY") !== -1) {
            var dd = (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate : new Date()
            out = out.split("$DAY").join(Qt.formatDate(dd, "dd"))
        }
        if (out.indexOf("$MONTH") !== -1) {
            var dm = (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate : new Date()
            out = out.split("$MONTH").join(Qt.formatDate(dm, "MM"))
        }
        if (out.indexOf("$YEAR") !== -1) {
            var dy = (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate : new Date()
            out = out.split("$YEAR").join(Qt.formatDate(dy, "yyyy"))
        }

        return out
    }

    // 5. MOTOR DE COMANDOS DE TERMINAL ASÍNCRONO EN TEXTOS ({cmd})

    property int activeSurfaces: 0
    readonly property bool active: activeSurfaces > 0

    function registerSurface() {
        activeSurfaces++
    }

    function unregisterSurface() {
        if (activeSurfaces > 0) activeSurfaces--
    }
    property bool allowCommands: LockEnv.allowCommands
    // S1: Whitelist endurecida (sin head/tail/cut/wc de lectura arbitraria de archivos)
    property var allowedCommandBinaries: ["date", "uptime", "cat", "uname", "whoami", "hostname", "echo", "printf", "free", "df", "sensors", "playerctl"]
    readonly property var allowedCatPrefixes: [
        "/sys/class/power_supply/",
        "/sys/class/thermal/",
        "/proc/loadavg",
        "/proc/uptime",
        "/proc/meminfo"
    ]
    readonly property var allowedPlayerctlSubcommands: ["status", "metadata", "position"]
    readonly property int _maxCmdCacheEntries: 32
    readonly property int _maxPendingCmds: 16
    property var cmdCache: ({})
    property var _usedCommands: ({})
    property var pendingCmds: []
    signal commandsUpdated()

    function _isSafeCatPath(rawPath) {
        if (!rawPath || typeof rawPath !== "string") return false
        if (!/^[A-Za-z0-9_./-]+$/.test(rawPath)) return false
        if (rawPath.indexOf("..") !== -1 || rawPath.indexOf("//") !== -1 || rawPath.charAt(0) === "~") return false
        for (var j = 0; j < engine.allowedCatPrefixes.length; j++) {
            var pref = engine.allowedCatPrefixes[j]
            if (pref.endsWith("/")) {
                if (rawPath.startsWith(pref) && rawPath.length > pref.length) return true
            } else {
                if (rawPath === pref) return true
            }
        }
        return false
    }

    /**
     * Comprueba si el comando está en la lista blanca estricta, sin rutas explícitas de binario,
     * sin traversal '..' ni metacaracteres de shell.
     */
    function isCommandAllowed(cmd) {
        if (!cmd || typeof cmd !== "string") return false
        var s = cmd.trim()
        if (s === "" || s.length > 160) return false

        // S1: Rechazar metacaracteres peligrosos de shell, wildcards o saltos de línea
        if (/[\;&|<>\$`()\\{}\n\r*?~\x00-\x1f]/.test(s)) return false

        var tokens = s.split(/\s+/)
        var firstToken = tokens[0]
        // S1: Prohibir rutas explícitas (ej. /tmp/echo, ./echo) para evitar suplantación de binarios
        if (firstToken.indexOf("/") !== -1) return false
        if (engine.allowedCommandBinaries.indexOf(firstToken) === -1) return false

        // S1: Restricción estricta de rutas permitidas para 'cat' (sin traversal '..')
        if (firstToken === "cat") {
            if (tokens.length < 2 || tokens.length > 4) return false
            var fileCount = 0
            for (var i = 1; i < tokens.length; i++) {
                var p = tokens[i]
                if (p.startsWith("-")) {
                    if (!/^-[nsbvET]+$/.test(p)) return false
                    continue
                }
                if (!_isSafeCatPath(p)) return false
                fileCount++
            }
            if (fileCount === 0) return false
        }

        // S1: Restringir playerctl estrictamente a subcomandos de solo lectura
        if (firstToken === "playerctl") {
            if (tokens.length < 2) return false
            var subIdx = 1
            if (tokens[1] === "--all-players" || tokens[1] === "-a") subIdx = 2
            if (subIdx >= tokens.length) return false
            var subCmd = tokens[subIdx]
            if (engine.allowedPlayerctlSubcommands.indexOf(subCmd) === -1) return false
            for (var pi = subIdx + 1; pi < tokens.length; pi++) {
                var arg = tokens[pi]
                if (arg.startsWith("-")) {
                    if (arg !== "--format" && arg !== "-f") return false
                } else if (!/^[A-Za-z0-9_.:% -]+$/.test(arg)) {
                    return false
                }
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
            if (!engine) return
            var res = cmdRunner.outBuffer.trim()
            var c = cmdRunner.activeCmd
            cmdRunner.outBuffer = ""
            cmdRunner.activeCmd = ""

            var newCache = Object.assign({}, engine.cmdCache)
            var keys = Object.keys(newCache)
            if (keys.length >= engine._maxCmdCacheEntries && newCache[c] === undefined) {
                delete newCache[keys[0]]
            }
            newCache[c] = (code === 0 || res !== "") ? res : I18n.t("lockscreen.expr.no_output", "[no output]")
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
        if (pendingCmds.length >= engine._maxPendingCmds) return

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
     * Determina si un token `{...}` es un marcador de plantilla de notificación (no un comando).
     */
    function isTemplatePlaceholder(token) {
        if (!token || typeof token !== "string") return false
        var c = token.trim()
        return /^notif\.[a-zA-Z0-9_]+$/.test(c)
    }

    /**
     * Interpola todos los bloques {comando} en una cadena de texto.
     * Preserva marcadores de plantilla de notificación ({notif.*}) sin tratarlos como shell.
     * Si los comandos están desactivados o no están en la lista blanca, devuelve aviso seguro.
     */
    function interpolateCommands(str, preserveTemplates) {
        if (!str || typeof str !== "string") return ""
        if (str.indexOf("{") === -1 || str.indexOf("}") === -1) return str

        var keepTpl = Boolean(preserveTemplates)
        var shortTpl = { "title": true, "content": true, "app": true, "time": true }

        // Ignorar bloques {{ ... }} (expresiones dinámicas) al buscar comandos de shell {cmd}
        return str.replace(/\{\{[\s\S]*?\}\}|\{([^{}]+)\}/g, function(match, cmd) {
            if (match.indexOf("{{") === 0) {
                return match
            }
            var c = (cmd || "").trim()
            if (isTemplatePlaceholder(c) || (keepTpl && shortTpl[c] === true)) {
                return match
            }
            if (!engine.allowCommands) {
                return I18n.t("lockscreen.expr.cmds_disabled", "[commands disabled]")
            }
            if (!isCommandAllowed(c)) {
                return I18n.t("lockscreen.expr.cmd_not_allowed", "[Not allowed: unauthorized command]")
            }
            engine._usedCommands[c] = Date.now()
            if (engine.cmdCache[c] !== undefined) {
                return engine.cmdCache[c]
            }
            Qt.callLater(function() { engine.requestCommand(c) })
            return I18n.t("lockscreen.expr.cmd_loading", "[loading...]")
        })
    }

    Component.onDestruction: {
        if (cmdRunner.running) cmdRunner.running = false
    }
}

