.pragma library

/**
 * LockExprCore.js
 * Motor de tokenización, análisis sintáctico (Pratt AST) y evaluación para Lockscreen Expression Engine.
 * Lógica pura de JavaScript sin dependencias de QML para pruebas headless y ejecución en runtime.
 */

var _astCache = new Map();
var _MAX_CACHE_SIZE = 2000;
var _warnedIdentifiers = new Set();
var _warnedSyntax = new Set();

var MAX_EXPR_LENGTH = 512;
var MAX_TOKENS = 256;
var MAX_AST_DEPTH = 32;

var _BLOCKED_IDENTIFIERS = {
    "__proto__": true,
    "prototype": true,
    "constructor": true,
    "parent": true,
    "children": true,
    "data": true,
    "resources": true,
    "anchors": true,
    "destroy": true,
    "stateRef": true,
    "hostItem": true,
    "tapSource": true,
    "driver": true,
    "player": true,
    "objectName": true
};

var _ALLOWED_QML_CTX_PROPS = {
    "baseValue": true,
    "isWidgetHovered": true,
    "isHovered": true,
    "isWidgetPressed": true,
    "isPressed": true,
    "screenName": true,
    "screenW": true,
    "screenH": true,
    "surfaceW": true,
    "surfaceH": true,
    "aspectRatio": true,
    "isPortrait": true,
    "isFocusedScreen": true
};

var _ALLOWED_ELEM_PROPS = {
    "x": true, "y": true, "width": true, "height": true,
    "contentWidth": true, "contentHeight": true,
    "scale": true, "scaleX": true, "scaleY": true, "uniformScale": true,
    "pivotX": true, "pivotY": true, "rotation": true,
    "opacity": true, "elementOpacity": true,
    "groupOffsetX": true, "groupOffsetY": true,
    "blurAmount": true, "blurMax": true, "glassTintOpacity": true,
    "liquidBezel": true, "liquidThickness": true, "liquidIor": true,
    "liquidDispersion": true, "liquidFrost": true, "liquidSaturation": true,
    "liquidRim": true, "liquidLightAngle": true, "liquidTintAmount": true
};

function _tx(i18n, key, fb, a1, a2) {
    var msg = (i18n && typeof i18n.t === "function") ? i18n.t("lockscreen.expr." + key, fb) : fb;
    if (a1 !== undefined) msg = msg.replace("%1", String(a1));
    if (a2 !== undefined) msg = msg.replace("%2", String(a2));
    return msg;
}

/**
 * Tokenizador léxico estricto con límites de seguridad y reporte de errores.
 */
function tokenize(str, i18n) {
    if (!str || typeof str !== "string") return [{ type: "eof", value: "" }];
    if (str.length > MAX_EXPR_LENGTH) {
        throw new Error(_tx(i18n, "expr_too_long", "Expression too long (max %1 characters)", MAX_EXPR_LENGTH));
    }
    var tokens = [];
    var len = str.length;
    var i = 0;

    while (i < len) {
        if (tokens.length >= MAX_TOKENS) {
            throw new Error(_tx(i18n, "too_many_tokens", "Too many tokens in expression (max %1)", MAX_TOKENS));
        }
        var c = str[i];

        // Espacios en blanco
        if (c === ' ' || c === '\t' || c === '\r' || c === '\n') {
            i++;
            continue;
        }

        // Cadenas entrecomilladas ("..." o '...')
        if (c === '"' || c === "'") {
            var quote = c;
            var start = i;
            i++;
            var sVal = "";
            var closed = false;
            while (i < len) {
                if (str[i] === quote) {
                    closed = true;
                    i++;
                    break;
                }
                if (str[i] === '\\' && i + 1 < len) {
                    i++;
                    sVal += str[i];
                } else {
                    sVal += str[i];
                }
                i++;
            }
            if (!closed) {
                throw new Error(_tx(i18n, "unterminated_str", "Unterminated string started at position %1", start));
            }
            tokens.push({ type: "str", value: sVal, raw: str.slice(start, i) });
            continue;
        }

        // Números (enteros, decimales y notación científica ej. 1e-3, 2.5e+2)
        if ((c >= '0' && c <= '9') || (c === '.' && i + 1 < len && str[i + 1] >= '0' && str[i + 1] <= '9')) {
            var numStart = i;
            var hasDot = (c === '.');
            i++;
            while (i < len) {
                var ch = str[i];
                if (ch >= '0' && ch <= '9') {
                    i++;
                } else if (ch === '.' && !hasDot) {
                    hasDot = true;
                    i++;
                } else {
                    break;
                }
            }
            if (i < len && (str[i] === 'e' || str[i] === 'E')) {
                var eIdx = i;
                i++;
                if (i < len && (str[i] === '+' || str[i] === '-')) {
                    i++;
                }
                var digitStart = i;
                while (i < len && str[i] >= '0' && str[i] <= '9') {
                    i++;
                }
                if (i === digitStart) {
                    i = eIdx;
                }
            }
            var numStr = str.slice(numStart, i);
            tokens.push({ type: "num", value: parseFloat(numStr), raw: numStr });
            continue;
        }

        // Identificadores y palabras clave ([A-Za-z_$][A-Za-z0-9_.$]*)
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c === '_' || c === '$') {
            var idStart = i;
            i++;
            while (i < len) {
                var idc = str[i];
                if ((idc >= 'a' && idc <= 'z') || (idc >= 'A' && idc <= 'Z') || (idc >= '0' && idc <= '9') || idc === '_' || idc === '$' || idc === '.') {
                    i++;
                } else {
                    break;
                }
            }
            var idStr = str.slice(idStart, i);
            if (idStr === "true") {
                tokens.push({ type: "bool", value: true, raw: idStr });
            } else if (idStr === "false") {
                tokens.push({ type: "bool", value: false, raw: idStr });
            } else {
                tokens.push({ type: "ident", value: idStr, raw: idStr });
            }
            continue;
        }

        // Operadores de dos caracteres
        if (i + 1 < len) {
            var two = str.slice(i, i + 2);
            if (two === "&&" || two === "||" || two === "==" || two === "!=" || two === "<=" || two === ">=") {
                tokens.push({ type: "op", value: two });
                i += 2;
                continue;
            }
        }

        // Operadores y delimitadores de un solo carácter
        if ("+-*/%!<>?:(),".indexOf(c) !== -1) {
            tokens.push({ type: c === '(' || c === ')' || c === ',' ? "punct" : "op", value: c });
            i++;
            continue;
        }

        throw new Error(_tx(i18n, "unexpected_char", "Unexpected character '%1' at position %2", c, i));
    }

    tokens.push({ type: "eof", value: "" });
    return tokens;
}

/**
 * Precedencia de operadores binarios / ternarios (Pratt Parser)
 */
var PRECEDENCE = {
    "?": 10,
    ":": 10,
    "||": 20,
    "&&": 30,
    "==": 40,
    "!=": 40,
    "<": 50,
    "<=": 50,
    ">": 50,
    ">=": 50,
    "+": 60,
    "-": 60,
    "*": 70,
    "/": 70,
    "%": 70
};

/**
 * Parser Pratt que devuelve { ast, error } con validación de profundidad y tokens sobrantes.
 */
function parseWithError(str, i18n) {
    if (!str || typeof str !== "string") return { ast: null, error: _tx(i18n, "empty_expr", "Empty expression") };
    var trimmed = str.trim();
    if (trimmed === "") return { ast: null, error: _tx(i18n, "empty_expr", "Empty expression") };

    var cached = _astCache.get(trimmed);
    if (cached !== undefined) {
        return { ast: cached, error: "" };
    }

    try {
        var tokens = tokenize(trimmed, i18n);
        var pos = 0;

        function peek() {
            return tokens[pos] || { type: "eof", value: "" };
        }

        function consume(expectedVal) {
            var t = tokens[pos] || { type: "eof", value: "" };
            if (expectedVal && t.value !== expectedVal) {
                throw new Error(_tx(i18n, "expected_token", "Expected '%1' and found '%2'", expectedVal, t.value || _tx(i18n, "end_of_expr", "end of expression")));
            }
            pos++;
            return t;
        }

        function parseExpression(precedence, depth) {
            if (depth > MAX_AST_DEPTH) {
                throw new Error(_tx(i18n, "max_depth", "Maximum expression depth exceeded (max %1)", MAX_AST_DEPTH));
            }
            var token = consume();
            var left = null;

            if (token.type === "num") {
                left = { type: "num", value: token.value };
            } else if (token.type === "str") {
                left = { type: "str", value: token.value };
            } else if (token.type === "bool") {
                left = { type: "bool", value: token.value };
            } else if (token.type === "ident") {
                if (_BLOCKED_IDENTIFIERS[token.value]) {
                    throw new Error(_tx(i18n, "restricted_id", "Restricted identifier: '%1'", token.value));
                }
                if (peek().value === "(") {
                    consume("(");
                    var args = [];
                    if (peek().value !== ")") {
                        while (true) {
                            args.push(parseExpression(0, depth + 1));
                            if (peek().value === ",") {
                                consume(",");
                            } else {
                                break;
                            }
                        }
                    }
                    consume(")");
                    left = { type: "call", name: token.value, args: args };
                } else {
                    left = { type: "ident", name: token.value };
                }
            } else if (token.type === "punct" && token.value === "(") {
                left = parseExpression(0, depth + 1);
                consume(")");
            } else if (token.type === "op" && (token.value === "!" || token.value === "-" || token.value === "+")) {
                var right = parseExpression(80, depth + 1);
                left = { type: "unary", op: token.value, expr: right };
            } else {
                throw new Error(_tx(i18n, "unexpected_token", "Unexpected token '%1'", token.value || token.type));
            }

            while (pos < tokens.length) {
                var nextToken = peek();
                if (nextToken.type === "eof" || nextToken.value === ")" || nextToken.value === "," || nextToken.value === ":") {
                    break;
                }

                var nextPrec = PRECEDENCE[nextToken.value] || 0;
                if (nextPrec <= precedence) {
                    break;
                }

                consume();

                if (nextToken.value === "?") {
                    var cons = parseExpression(0, depth + 1);
                    consume(":");
                    var alt = parseExpression(PRECEDENCE["?"] - 1, depth + 1);
                    left = { type: "ternary", cond: left, consequent: cons, alternate: alt };
                } else {
                    var rightNode = parseExpression(nextPrec, depth + 1);
                    left = { type: "binary", op: nextToken.value, left: left, right: rightNode };
                }
            }

            return left;
        }

        var ast = parseExpression(0, 0);
        var leftover = peek();
        if (leftover && leftover.type !== "eof") {
            throw new Error(_tx(i18n, "trailing_token", "Unexpected token after end of expression: '%1'", leftover.value || leftover.type));
        }
        if (_astCache.size >= _MAX_CACHE_SIZE) {
            _astCache.delete(_astCache.keys().next().value);
        }
        _astCache.set(trimmed, ast);
        return { ast: ast, error: "" };
    } catch (e) {
        return { ast: null, error: (e && e.message) ? e.message : _tx(i18n, "syntax_error", "Syntax error") };
    }
}

/**
 * Parser Pratt que genera un Árbol de Sintaxis Abstracta (AST) o null si es inválido.
 */
function parse(str) {
    if (!str || typeof str !== "string") return null;
    var trimmed = str.trim();
    if (trimmed === "") return null;

    var res = parseWithError(trimmed);
    if (!res.ast && res.error && !_warnedSyntax.has(trimmed)) {
        _warnedSyntax.add(trimmed);
        console.warn("[LockExprCore] Error de sintaxis en '" + trimmed + "':", res.error);
    }
    return res.ast;
}

/**
 * Contexto por defecto seguro (aísla objetos QML para evitar lectura de propiedades internas).
 */
function makeContext(rawCtx, engineRef) {
    var c = rawCtx || {};
    var scopeId = c.scopeId || (c.wrapper ? c.wrapper.scopeId : "@");
    var isQmlObj = Boolean(c && typeof c === "object" && (typeof c.destroy === "function" || typeof c.objectName === "string"));

    return {
        scopeId: scopeId,
        engineRef: engineRef || c.engineRef || null,
        rawCtx: c,
        get: function(name) {
            if (!name || typeof name !== "string" || _BLOCKED_IDENTIFIERS[name]) {
                return 0;
            }
            if (isQmlObj) {
                if (_ALLOWED_QML_CTX_PROPS[name] && c[name] !== undefined) {
                    return c[name];
                }
            } else if (c && typeof c === "object" && Object.prototype.hasOwnProperty.call(c, name)) {
                return c[name];
            }

            if (c.get && typeof c.get === "function") {
                var v = c.get(name);
                if (v !== undefined) return v;
            }
            if (name === "screenW" || name === "surfaceW") {
                if (c.screenW !== undefined && c.screenW > 0) return c.screenW;
                if (c.screenWidth !== undefined && c.screenWidth > 0) return c.screenWidth;
            }
            if (name === "screenH" || name === "surfaceH") {
                if (c.screenH !== undefined && c.screenH > 0) return c.screenH;
                if (c.screenHeight !== undefined && c.screenHeight > 0) return c.screenHeight;
            }
            if (name === "aspectRatio") {
                var swLocal = (c.screenW > 0 ? c.screenW : c.screenWidth) || (engineRef ? engineRef.screenW : 1920);
                var shLocal = (c.screenH > 0 ? c.screenH : c.screenHeight) || (engineRef ? engineRef.screenH : 1080);
                return shLocal > 0 ? (swLocal / shLocal) : 1.7778;
            }
            if (name === "isPortrait") {
                var swP = (c.screenW > 0 ? c.screenW : c.screenWidth) || (engineRef ? engineRef.screenW : 1920);
                var shP = (c.screenH > 0 ? c.screenH : c.screenHeight) || (engineRef ? engineRef.screenH : 1080);
                return (shP > swP) ? 1 : 0;
            }
            if (name === "isFocusedScreen" && c.isFocusedScreen !== undefined) {
                return c.isFocusedScreen ? 1 : 0;
            }
            if (engineRef) {
                if (name === "battery") return engineRef.batteryLevel ?? 85;
                if (name === "isPlaying" || name === "isAudioPlaying") return engineRef.isAudioPlaying ? 1 : 0;
                if (name === "hasMedia") return engineRef.hasMedia ? 1 : 0;
                if (name === "hasCover") return engineRef.hasCover ? 1 : 0;
                if (name === "isCharging") return engineRef.isCharging ? 1 : 0;
                if (name === "hasBattery") return engineRef.hasBattery ? 1 : 0;
                if (name === "isCapsLock") return engineRef.isCapsLock ? 1 : 0;
                if (name === "isWrongPassword") return engineRef.isWrongPassword ? 1 : 0;
                if (name === "hasPendingPowerAction") return engineRef.hasPendingPowerAction ? 1 : 0;
                if (name === "pendingPowerAction") return engineRef.pendingPowerAction || "";
                if (name === "pamMessage") return engineRef.pamMessage || "";
                if (name === "lockoutSeconds") return engineRef.lockoutSeconds || 0;
                if (name === "fingerprintAvailable") return engineRef.fingerprintAvailable ? 1 : 0;
                if (name === "fingerprintScanning") return engineRef.fingerprintScanning ? 1 : 0;
                if (name === "fingerprintState") return engineRef.fingerprintState || "idle";
                if (name === "keyboardLayout" || name === "keyboardLayoutShort") return engineRef.keyboardLayout || "";
                if (name === "keyboardLayoutFull") return engineRef.keyboardLayoutFull || "";
                if (name === "canDismissNotif") return (typeof LockscreenConfig === "undefined" || LockscreenConfig.allowNotifDismissOnLock) ? 1 : 0;
                if (name === "hasNotifImage") return 0;
                if (name === "hasNotifAppIcon") return 0;
                if (name === "notifUrgency") return 1;
                if (name === "notifIndex") return 0;
                if (name === "$WRONG_PASS" || name === "$CAPSLOCK" || name === "$PAM_MSG" || name === "$FAILLOCK" || name === "$POWER_ACTION" || name === "$FINGERPRINT" || name === "$KB_LAYOUT" || name === "$KB_LAYOUT_FULL" || name === "$CPU_TEMP" || name === "$GPU_TEMP" || name === "$NET_DOWN" || name === "$NET_UP" || name === "$WIFI_SSID") {
                    if (engineRef.resolveTextMacro) return engineRef.resolveTextMacro(name, c.textOverrides || null);
                }
                if (name === "t") return engineRef.t !== undefined ? engineRef.t : 0;
                if (name === "mediaProgress") return engineRef.mediaProgress !== undefined ? engineRef.mediaProgress : 0;
                if (name === "mediaPosition") return engineRef.mediaPosition !== undefined ? engineRef.mediaPosition : 0;
                if (name === "mediaLength") return engineRef.mediaLength !== undefined ? engineRef.mediaLength : 0;
                if (name === "isShuffle") return engineRef.isShuffle !== undefined ? engineRef.isShuffle : 0;
                if (name === "isLoop") return engineRef.isLoop !== undefined ? engineRef.isLoop : 0;
                if (name === "canNext") return engineRef.canNext ? 1 : 0;
                if (name === "canPrev") return engineRef.canPrev ? 1 : 0;
                if (name === "screenW") return engineRef.screenW !== undefined ? engineRef.screenW : 1920;
                if (name === "screenH") return engineRef.screenH !== undefined ? engineRef.screenH : 1080;
                if (name === "volume" || name === "audioVol") return engineRef.volume !== undefined ? engineRef.volume : 0.7;
                if (name === "hour") return engineRef.hour !== undefined ? engineRef.hour : 0;
                if (name === "minute") return engineRef.minute !== undefined ? engineRef.minute : 0;
                if (name === "second") return engineRef.second !== undefined ? engineRef.second : 0;
                if (name === "isMuted") return engineRef.isMuted ? 1 : 0;
                if (name === "isRecording") return engineRef.isRecording ? 1 : 0;
                if (name === "isMicActive") return engineRef.isMicActive ? 1 : 0;
                if (name === "notifCount") return engineRef.notifCount !== undefined ? engineRef.notifCount : 0;
                if (name === "isDnd") return engineRef.isDnd ? 1 : 0;
                if (name === "isNight") return engineRef.isNight ? 1 : 0;
                if (name === "dayProgress") return engineRef.dayProgress !== undefined ? engineRef.dayProgress : 0.5;
                if (name === "weatherTemp") return engineRef.weatherTemp !== undefined ? engineRef.weatherTemp : 0;
                if (name === "passwordLength") return engineRef.passwordLength !== undefined ? engineRef.passwordLength : 0;
                if (name === "isTypingPassword") return engineRef.isTypingPassword ? 1 : 0;
                if (name === "authState") return engineRef.authState !== undefined ? engineRef.authState : "idle";
                if (name === "cpuUsage") return engineRef.cpuUsage !== undefined ? engineRef.cpuUsage : 0;
                if (name === "ramUsage") return engineRef.ramUsage !== undefined ? engineRef.ramUsage : 0;
                if (name === "cpuTemp") return engineRef.cpuTemp !== undefined ? engineRef.cpuTemp : 0;
                if (name === "gpuTemp") return engineRef.gpuTemp !== undefined ? engineRef.gpuTemp : 0;
                if (name === "netDownKbps") return engineRef.netDownKbps !== undefined ? engineRef.netDownKbps : 0;
                if (name === "netUpKbps") return engineRef.netUpKbps !== undefined ? engineRef.netUpKbps : 0;
                if (name === "isWifiConnected") return engineRef.isWifiConnected ? 1 : 0;
                if (name === "wifiSignal") return engineRef.wifiSignal !== undefined ? engineRef.wifiSignal : 0;
                if (name === "wifiSsid") return engineRef.wifiSsid || "";
                if (name === "isVpnActive") return engineRef.isVpnActive ? 1 : 0;
                if (name === "audioPeak") {
                    if (typeof LockEnv !== "undefined" && !LockEnv.exprUsesAudioPeak && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureAudioPeakPrimed);
                    return engineRef.audioPeak !== undefined ? engineRef.audioPeak : 0;
                }
                if (name === "audioBands") {
                    if (typeof LockEnv !== "undefined" && !LockEnv.exprUsesAudioBands && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureAudioBandsPrimed);
                    return engineRef.audioBands || [];
                }

                if (engineRef.hasState && engineRef.hasState(name, scopeId)) {
                    return engineRef.getState(name, scopeId);
                }
            }
            if (typeof LockEnv !== "undefined") {
                if (name === "t") return LockEnv.t;
                if (name === "isPlaying" || name === "isAudioPlaying") return LockEnv.isAudioPlaying ? 1 : 0;
                if (name === "hasMedia") return LockEnv.hasMedia ? 1 : 0;
                if (name === "hasCover") return LockEnv.hasCover ? 1 : 0;
                if (name === "isCharging") return LockEnv.isCharging ? 1 : 0;
                if (name === "hasBattery") return LockEnv.hasBattery ? 1 : 0;
                if (name === "battery") return LockEnv.batteryPercentage;
                if (name === "isCapsLock") return LockEnv.capsLockActive ? 1 : 0;
                if (name === "isWrongPassword") return LockEnv.isWrongPassword ? 1 : 0;
                if (name === "hasPendingPowerAction") return LockEnv.hasPendingPowerAction ? 1 : 0;
                if (name === "pendingPowerAction") return LockEnv.pendingPowerAction || "";
                if (name === "pamMessage") return LockEnv.pamMessage || "";
                if (name === "lockoutSeconds") return LockEnv.lockoutSeconds || 0;
                if (name === "fingerprintAvailable") return LockEnv.fingerprintAvailable ? 1 : 0;
                if (name === "fingerprintScanning") return LockEnv.fingerprintScanning ? 1 : 0;
                if (name === "fingerprintState") return LockEnv.fingerprintState || "idle";
                if (name === "keyboardLayout" || name === "keyboardLayoutShort") return LockEnv.keyboardLayoutShort || "";
                if (name === "keyboardLayoutFull") return LockEnv.keyboardLayoutFull || "";
                if (name === "mediaProgress") return LockEnv.mediaProgress;
                if (name === "mediaPosition") return LockEnv.mediaPosition;
                if (name === "mediaLength") return LockEnv.mediaLength;
                if (name === "isShuffle") return LockEnv.isShuffle;
                if (name === "isLoop") return LockEnv.isLoop;
                if (name === "canNext") return LockEnv.canNext ? 1 : 0;
                if (name === "canPrev") return LockEnv.canPrev ? 1 : 0;
                if (name === "screenW") return LockEnv.screenW;
                if (name === "screenH") return LockEnv.screenH;
                if (name === "volume" || name === "audioVol") return LockEnv.volume;
                if (name === "hour") return LockEnv.hour;
                if (name === "minute") return LockEnv.minute;
                if (name === "second") return LockEnv.second;
                if (name === "isMuted") return LockEnv.isMuted ? 1 : 0;
                if (name === "isRecording") return LockEnv.isRecording ? 1 : 0;
                if (name === "isMicActive") return LockEnv.isMicActive ? 1 : 0;
                if (name === "notifCount") return LockEnv.notifCount;
                if (name === "isDnd") return LockEnv.isDnd ? 1 : 0;
                if (name === "isNight") return LockEnv.isNight ? 1 : 0;
                if (name === "dayProgress") return LockEnv.dayProgress;
                if (name === "weatherTemp") return LockEnv.weatherTemp;
                if (name === "passwordLength") return LockEnv.passwordLength;
                if (name === "isTypingPassword") return LockEnv.isTypingPassword ? 1 : 0;
                if (name === "authState") return LockEnv.authState;
                if (name === "cpuUsage") {
                    if (!LockEnv.exprUsesSysStats && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureSysStatsPrimed);
                    return LockEnv.cpuUsage;
                }
                if (name === "ramUsage") {
                    if (!LockEnv.exprUsesSysStats && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureSysStatsPrimed);
                    return LockEnv.ramUsage;
                }
                if (name === "cpuTemp") {
                    if (!LockEnv.exprUsesSysStats && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureSysStatsPrimed);
                    return LockEnv.cpuTemp;
                }
                if (name === "gpuTemp") {
                    if (!LockEnv.exprUsesSysStats && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureSysStatsPrimed);
                    return LockEnv.gpuTemp;
                }
                if (name === "netDownKbps") {
                    if (!LockEnv.exprUsesSysStats && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureSysStatsPrimed);
                    return LockEnv.netDownKbps;
                }
                if (name === "netUpKbps") {
                    if (!LockEnv.exprUsesSysStats && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureSysStatsPrimed);
                    return LockEnv.netUpKbps;
                }
                if (name === "isWifiConnected") return LockEnv.isWifiConnected ? 1 : 0;
                if (name === "wifiSignal") return LockEnv.wifiSignal;
                if (name === "wifiSsid") return LockEnv.wifiSsid || "";
                if (name === "isVpnActive") {
                    if (!LockEnv.exprUsesSysStats && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureSysStatsPrimed);
                    return LockEnv.isVpnActive ? 1 : 0;
                }
                if (name === "audioPeak") {
                    if (!LockEnv.exprUsesAudioPeak && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureAudioPeakPrimed);
                    return LockEnv.audioPeak;
                }
                if (name === "audioBands") {
                    if (!LockEnv.exprUsesAudioBands && typeof Qt !== "undefined" && Qt.callLater) Qt.callLater(LockEnv.ensureAudioBandsPrimed);
                    return LockEnv.audioBands;
                }
            }
            if (typeof LockClock !== "undefined" && name === "t") {
                return LockClock.t;
            }
            if (c.hasState && typeof c.hasState === "function" && c.hasState(name, scopeId)) {
                return c.getState(name, scopeId);
            }
            if (!isQmlObj && c.state && typeof c.state === "object" && Object.prototype.hasOwnProperty.call(c.state, name)) {
                return c.state[name];
            }
            if (typeof LockStateStore !== "undefined" && LockStateStore.has && LockStateStore.has(name, scopeId)) {
                return LockStateStore.get(name, scopeId);
            }
            if (name === "baseValue") return c.baseValue !== undefined ? c.baseValue : 0;
            if (name === "isHovered") return (c.isWidgetHovered ?? c.isHovered ?? false) ? 1 : 0;
            if (name === "isPressed") return (c.isWidgetPressed ?? c.isPressed ?? false) ? 1 : 0;
            if (name === "canDismissNotif") return (typeof LockscreenConfig === "undefined" || LockscreenConfig.allowNotifDismissOnLock) ? 1 : 0;
            if (name === "hasNotifImage" || name === "hasNotifAppIcon" || name === "notifIndex") return 0;
            if (name === "notifUrgency") return 1;
            if (name === "audioPeak" || name === "cpuTemp" || name === "gpuTemp" || name === "netDownKbps" || name === "netUpKbps" || name === "wifiSignal" || name === "isWifiConnected" || name === "isVpnActive") return 0;
            if (name === "wifiSsid") return "";
            if (name === "audioBands") return [];

            if (!_warnedIdentifiers.has(name)) {
                _warnedIdentifiers.add(name);
                console.warn("[LockExprCore] Identificador no reconocido:", name, "(asumiendo 0)");
            }
            return 0;
        },
        call: function(name, argNodes, node, selfCtx) {
            if (c.call && typeof c.call === "function") {
                return c.call(name, argNodes, node, selfCtx);
            }
            return evalDefaultFunction(name, argNodes, selfCtx);
        }
    };
}

function nodeToString(node) {
    if (!node) return "";
    switch (node.type) {
        case "num":
        case "bool":
            return String(node.value);
        case "str":
            return JSON.stringify(node.value);
        case "ident":
            return node.name;
        case "unary":
            return node.op + nodeToString(node.expr);
        case "binary":
            return nodeToString(node.left) + " " + node.op + " " + nodeToString(node.right);
        case "ternary":
            return nodeToString(node.cond) + " ? " + nodeToString(node.consequent) + " : " + nodeToString(node.alternate);
        case "call":
            return node.name + "(" + (node.args ? node.args.map(nodeToString).join(", ") : "") + ")";
        default:
            return "";
    }
}

/**
 * Evaluación de funciones built-in
 */
function evalDefaultFunction(name, argNodes, ctx) {
    var fn = name.toLowerCase();

    // Variable animada con resorte o easing (Fase 4 - anim)
    if (fn === "anim") {
        if (argNodes.length === 0) return 0;
        var condNode = argNodes[0];
        var condStr = nodeToString(condNode).trim();
        var motionStr = argNodes.length > 1 ? nodeToString(argNodes[1]).trim() : "spring";
        if ((motionStr.startsWith('"') && motionStr.endsWith('"')) || (motionStr.startsWith("'") && motionStr.endsWith("'"))) {
            motionStr = motionStr.slice(1, -1).trim();
        }
        var delayMs = argNodes.length > 2 ? Math.round(evaluate(argNodes[2], ctx)) : 0;
        var scopeId = ctx.scopeId || "@";
        var normMotion = motionStr.replace(/\s+/g, "");
        var key = scopeId + "|" + condStr + "|" + normMotion + "|" + delayMs;

        if (ctx && ctx.engineRef && typeof ctx.engineRef.getAnimSlotValue === "function") {
            var liveVal = ctx.engineRef.getAnimSlotValue(scopeId, condStr, normMotion, delayMs);
            if (liveVal !== undefined) return liveVal;
        }

        if (typeof LockAnimSlots !== "undefined" && LockAnimSlots.slotsByKey) {
            if (LockAnimSlots.slotsByKey[key]) return LockAnimSlots.slotsByKey[key].value;
            var unnormKey = scopeId + "|" + condStr + "|" + motionStr + "|" + delayMs;
            if (LockAnimSlots.slotsByKey[unnormKey]) return LockAnimSlots.slotsByKey[unnormKey].value;
        }

        // Si el slot no existe todavía (primer frame o runner unitario sin QML), devuelve el valor instantáneo de la condición (0/1)
        var condVal = Boolean(evaluate(condNode, ctx));
        return condVal ? 1.0 : 0.0;
    }

    // Interpolación física o suavizada directa: morph(cond, fromVal, toVal, [motion], [delayMs])
    if (fn === "morph") {
        if (argNodes.length < 3) return 0;
        var mCondNode = argNodes[0];
        var mCondStr = nodeToString(mCondNode).trim();
        var mMotionStr = argNodes.length > 3 ? nodeToString(argNodes[3]).trim() : "spring";
        if ((mMotionStr.startsWith('"') && mMotionStr.endsWith('"')) || (mMotionStr.startsWith("'") && mMotionStr.endsWith("'"))) {
            mMotionStr = mMotionStr.slice(1, -1).trim();
        }
        var mDelayMs = argNodes.length > 4 ? Math.round(evaluate(argNodes[4], ctx)) : 0;
        var mScopeId = ctx.scopeId || "@";
        var mNormMotion = mMotionStr.replace(/\s+/g, "");
        var mKey = mScopeId + "|" + mCondStr + "|" + mNormMotion + "|" + mDelayMs;

        var tVal = undefined;
        if (ctx && ctx.engineRef && typeof ctx.engineRef.getAnimSlotValue === "function") {
            tVal = ctx.engineRef.getAnimSlotValue(mScopeId, mCondStr, mNormMotion, mDelayMs);
        }
        if (tVal === undefined && typeof LockAnimSlots !== "undefined" && LockAnimSlots.slotsByKey) {
            if (LockAnimSlots.slotsByKey[mKey]) {
                tVal = LockAnimSlots.slotsByKey[mKey].value;
            } else {
                var mUnnormKey = mScopeId + "|" + mCondStr + "|" + mMotionStr + "|" + mDelayMs;
                if (LockAnimSlots.slotsByKey[mUnnormKey]) tVal = LockAnimSlots.slotsByKey[mUnnormKey].value;
            }
        }
        if (tVal === undefined) {
            var mCondVal = Boolean(evaluate(mCondNode, ctx));
            tVal = mCondVal ? 1.0 : 0.0;
        }

        var fromVal = evaluate(argNodes[1], ctx);
        var toVal = evaluate(argNodes[2], ctx);
        return fromVal + (toVal - fromVal) * tVal;
    }

    // Funciones de texto composable (strings)
    if (fn === "whentext") {
        if (argNodes.length < 2) return "";
        var wtCond = Boolean(evaluate(argNodes[0], ctx));
        var wtOut = wtCond ? evaluate(argNodes[1], ctx) : (argNodes.length >= 3 ? evaluate(argNodes[2], ctx) : "");
        return (wtOut === undefined || wtOut === null || wtOut === false) ? "" : String(wtOut);
    }
    if (fn === "join") {
        if (argNodes.length < 2) return "";
        var jSep = String(evaluate(argNodes[0], ctx) ?? "");
        var jParts = [];
        for (var ji = 1; ji < argNodes.length; ji++) {
            var jVal = evaluate(argNodes[ji], ctx);
            if (jVal !== undefined && jVal !== null && jVal !== false) {
                var jStr = String(jVal).trim();
                if (jStr !== "") jParts.push(jStr);
            }
        }
        return jParts.join(jSep);
    }
    if (fn === "firstnonempty") {
        for (var fi = 0; fi < argNodes.length; fi++) {
            var fVal = evaluate(argNodes[fi], ctx);
            if (fVal !== undefined && fVal !== null && fVal !== false) {
                var fStr = String(fVal).trim();
                if (fStr !== "") return fStr;
            }
        }
        return "";
    }
    if (fn === "plural") {
        var plCount = argNodes.length > 0 ? Number(evaluate(argNodes[0], ctx)) : 0;
        var plRaw = (plCount === 1) ? (argNodes.length > 1 ? evaluate(argNodes[1], ctx) : "") : (argNodes.length > 2 ? evaluate(argNodes[2], ctx) : "");
        return (plRaw === undefined || plRaw === null) ? "" : String(plRaw);
    }

    // Condicionales lazy: solo evalúan la rama requerida
    if (fn === "when" || fn === "if") {
        if (argNodes.length >= 2) {
            var condVal = Boolean(evaluate(argNodes[0], ctx));
            if (condVal) {
                return evaluate(argNodes[1], ctx);
            } else if (argNodes.length >= 3) {
                return evaluate(argNodes[2], ctx);
            }
            return 0;
        }
        return 0;
    }

    if (fn === "timesecond") {
        var smoothSec = argNodes.length > 0 ? Boolean(evaluate(argNodes[0], ctx)) : false;
        var s = 0, ms = 0;
        var sVal = (ctx && typeof ctx.get === "function") ? ctx.get("second") : (ctx && ctx.second !== undefined ? ctx.second : undefined);
        if (sVal !== undefined) {
            s = Number(sVal) || 0;
            if (smoothSec) {
                var msVal = (ctx && typeof ctx.get === "function") ? ctx.get("millisecond") : (ctx && ctx.millisecond !== undefined ? ctx.millisecond : undefined);
                ms = (msVal !== undefined) ? (Number(msVal) || 0) : 0;
            }
        } else if (typeof LockEnv !== "undefined") {
            s = LockEnv.second;
            ms = smoothSec ? (LockEnv.millisecond || 0) : 0;
        } else {
            var d = new Date();
            s = d.getSeconds();
            ms = smoothSec ? d.getMilliseconds() : 0;
        }
        return (s + ms / 1000.0) * 6.0;
    }

    if (fn === "timeminute") {
        var smoothMin = argNodes.length > 0 ? Boolean(evaluate(argNodes[0], ctx)) : false;
        var m = 0, s = 0;
        var mVal = (ctx && typeof ctx.get === "function") ? ctx.get("minute") : (ctx && ctx.minute !== undefined ? ctx.minute : undefined);
        if (mVal !== undefined) {
            m = Number(mVal) || 0;
            if (smoothMin) {
                var sVal = (ctx && typeof ctx.get === "function") ? ctx.get("second") : (ctx && ctx.second !== undefined ? ctx.second : undefined);
                s = (sVal !== undefined) ? (Number(sVal) || 0) : 0;
            }
        } else if (typeof LockEnv !== "undefined") {
            m = LockEnv.minute;
            s = smoothMin ? LockEnv.second : 0;
        } else {
            var d = new Date();
            m = d.getMinutes();
            s = smoothMin ? d.getSeconds() : 0;
        }
        return (m + s / 60.0) * 6.0;
    }

    if (fn === "timehour") {
        var smoothHr = argNodes.length > 0 ? Boolean(evaluate(argNodes[0], ctx)) : false;
        var h = 0, m = 0, s = 0;
        var hVal = (ctx && typeof ctx.get === "function") ? ctx.get("hour") : (ctx && ctx.hour !== undefined ? ctx.hour : undefined);
        if (hVal !== undefined) {
            h = Number(hVal) || 0;
            if (smoothHr) {
                var mVal = (ctx && typeof ctx.get === "function") ? ctx.get("minute") : (ctx && ctx.minute !== undefined ? ctx.minute : undefined);
                m = (mVal !== undefined) ? (Number(mVal) || 0) : 0;
                var sVal = (ctx && typeof ctx.get === "function") ? ctx.get("second") : (ctx && ctx.second !== undefined ? ctx.second : undefined);
                s = (sVal !== undefined) ? (Number(sVal) || 0) : 0;
            }
        } else if (typeof LockEnv !== "undefined") {
            h = LockEnv.hour;
            m = smoothHr ? LockEnv.minute : 0;
            s = smoothHr ? LockEnv.second : 0;
        } else {
            var d = new Date();
            h = d.getHours();
            m = smoothHr ? d.getMinutes() : 0;
            s = smoothHr ? d.getSeconds() : 0;
        }
        return ((h % 12) + m / 60.0 + s / 3600.0) * 30.0;
    }

    if (fn === "timehour24") {
        var smoothHr24 = argNodes.length > 0 ? Boolean(evaluate(argNodes[0], ctx)) : false;
        var h = 0, m = 0, s = 0;
        var hVal = (ctx && typeof ctx.get === "function") ? ctx.get("hour") : (ctx && ctx.hour !== undefined ? ctx.hour : undefined);
        if (hVal !== undefined) {
            h = Number(hVal) || 0;
            if (smoothHr24) {
                var mVal = (ctx && typeof ctx.get === "function") ? ctx.get("minute") : (ctx && ctx.minute !== undefined ? ctx.minute : undefined);
                m = (mVal !== undefined) ? (Number(mVal) || 0) : 0;
                var sVal = (ctx && typeof ctx.get === "function") ? ctx.get("second") : (ctx && ctx.second !== undefined ? ctx.second : undefined);
                s = (sVal !== undefined) ? (Number(sVal) || 0) : 0;
            }
        } else if (typeof LockEnv !== "undefined") {
            h = LockEnv.hour;
            m = smoothHr24 ? LockEnv.minute : 0;
            s = smoothHr24 ? LockEnv.second : 0;
        } else {
            var d = new Date();
            h = d.getHours();
            m = smoothHr24 ? d.getMinutes() : 0;
            s = smoothHr24 ? d.getSeconds() : 0;
        }
        return (h + m / 60.0 + s / 3600.0) * 15.0;
    }

    if (fn === "clamp") {
        var v = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var mn = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 0;
        var mx = argNodes.length > 2 ? evaluate(argNodes[2], ctx) : 1;
        return Math.max(mn, Math.min(mx, v));
    }

    if (fn === "lerp") {
        var a = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var b = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 1;
        var t = argNodes.length > 2 ? evaluate(argNodes[2], ctx) : 0.5;
        return a + (b - a) * t;
    }

    if (fn === "map") {
        var val = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var inMin = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 0;
        var inMax = argNodes.length > 2 ? evaluate(argNodes[2], ctx) : 100;
        var outMin = argNodes.length > 3 ? evaluate(argNodes[3], ctx) : 0;
        var outMax = argNodes.length > 4 ? evaluate(argNodes[4], ctx) : 1;
        if (inMax === inMin) return outMin;
        return outMin + (outMax - outMin) * ((val - inMin) / (inMax - inMin));
    }

    if (fn === "min") {
        var a = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var b = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 0;
        return Math.min(a, b);
    }

    if (fn === "max") {
        var a = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var b = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 0;
        return Math.max(a, b);
    }

    if (fn === "abs") {
        return Math.abs(argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0);
    }

    if (fn === "round") {
        return Math.round(argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0);
    }

    if (fn === "sin") {
        var freq = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var amp = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 1;
        return Math.sin(freq) * amp;
    }

    if (fn === "cos") {
        var cFreq = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var cAmp = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 1;
        return Math.cos(cFreq) * cAmp;
    }

    if (fn === "random") {
        var rMin = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var rMax = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 1;
        return rMin + Math.random() * (rMax - rMin);
    }

    // Funciones matemáticas adicionales de la Fase 5
    if (fn === "floor") return Math.floor(argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0);
    if (fn === "ceil") return Math.ceil(argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0);
    if (fn === "sqrt") return Math.sqrt(argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0);
    if (fn === "sign") return Math.sign(argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0);
    if (fn === "pow") {
        var b = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var e = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 1;
        return Math.pow(b, e);
    }
    if (fn === "mod") {
        var ma = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var mb = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 1;
        return mb !== 0 ? (ma % mb) : 0;
    }
    if (fn === "step") {
        var edge = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var x = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 0;
        return x < edge ? 0 : 1;
    }
    if (fn === "smoothstep" || fn === "smooth") {
        var e0 = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var e1 = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 1;
        var x = argNodes.length > 2 ? evaluate(argNodes[2], ctx) : 0;
        if (e1 === e0) return x >= e0 ? 1 : 0;
        var t = Math.max(0, Math.min(1, (x - e0) / (e1 - e0)));
        return t * t * (3 - 2 * t);
    }
    if (fn === "remapclamp") {
        var rcVal = argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
        var rcInMin = argNodes.length > 1 ? evaluate(argNodes[1], ctx) : 0;
        var rcInMax = argNodes.length > 2 ? evaluate(argNodes[2], ctx) : 100;
        var rcOutMin = argNodes.length > 3 ? evaluate(argNodes[3], ctx) : 0;
        var rcOutMax = argNodes.length > 4 ? evaluate(argNodes[4], ctx) : 1;
        if (rcInMax === rcInMin) return rcOutMin;
        var rcRatio = Math.max(0, Math.min(1, (rcVal - rcInMin) / (rcInMax - rcInMin)));
        return rcOutMin + (rcOutMax - rcOutMin) * rcRatio;
    }
    if (fn === "saw") {
        var swT = argNodes.length > 0 ? Number(evaluate(argNodes[0], ctx)) || 0 : 0;
        var swPer = argNodes.length > 1 ? Number(evaluate(argNodes[1], ctx)) : 1.0;
        if (!(swPer > 0)) swPer = 1.0;
        var swMin = argNodes.length > 2 ? Number(evaluate(argNodes[2], ctx)) || 0 : 0.0;
        var swMax = argNodes.length > 3 ? Number(evaluate(argNodes[3], ctx)) : 1.0;
        if (isNaN(swMax)) swMax = 1.0;
        var swFrac = ((swT / swPer) % 1 + 1) % 1;
        return swMin + (swMax - swMin) * swFrac;
    }
    if (fn === "triangle") {
        var trT = argNodes.length > 0 ? Number(evaluate(argNodes[0], ctx)) || 0 : 0;
        var trPer = argNodes.length > 1 ? Number(evaluate(argNodes[1], ctx)) : 1.0;
        if (!(trPer > 0)) trPer = 1.0;
        var trMin = argNodes.length > 2 ? Number(evaluate(argNodes[2], ctx)) || 0 : 0.0;
        var trMax = argNodes.length > 3 ? Number(evaluate(argNodes[3], ctx)) : 1.0;
        if (isNaN(trMax)) trMax = 1.0;
        var trFrac = ((trT / trPer) % 1 + 1) % 1;
        var trWave = trFrac < 0.5 ? (trFrac * 2.0) : (2.0 - trFrac * 2.0);
        return trMin + (trMax - trMin) * trWave;
    }
    if (fn === "pingpong") {
        var ppT = argNodes.length > 0 ? Number(evaluate(argNodes[0], ctx)) || 0 : 0;
        var ppLen = argNodes.length > 1 ? Number(evaluate(argNodes[1], ctx)) : 1.0;
        if (!(ppLen > 0)) return 0;
        var ppDouble = ppLen * 2.0;
        var ppMod = ((ppT % ppDouble) + ppDouble) % ppDouble;
        return ppMod <= ppLen ? ppMod : (ppDouble - ppMod);
    }
    if (fn === "stagger") {
        var stIdx = argNodes.length > 0 ? Number(evaluate(argNodes[0], ctx)) || 0 : 0;
        var stDelay = argNodes.length > 1 ? Number(evaluate(argNodes[1], ctx)) || 0 : 0.1;
        var stDur = argNodes.length > 2 ? Number(evaluate(argNodes[2], ctx)) : 0.3;
        var stTotal = argNodes.length > 3 ? Number(evaluate(argNodes[3], ctx)) || 0 : 0;
        var stStart = stIdx * stDelay;
        if (!(stDur > 0)) return stTotal >= stStart ? 1.0 : 0.0;
        return Math.max(0.0, Math.min(1.0, (stTotal - stStart) / stDur));
    }
    if (fn === "state") {
        var stateName = argNodes.length > 0 ? (argNodes[0].name || String(evaluate(argNodes[0], ctx))) : "";
        return ctx.get(stateName);
    }
    if (fn === "ease") {
        if (argNodes.length < 2) return 0;
        var a0 = argNodes[0];
        var a1 = argNodes[1];
        var easeName = "linear";
        var tVal = 0;
        if (typeof a0.value === "string" || a0.type === "ident" || a0.type === "str") {
            easeName = a0.value || a0.name || "linear";
            tVal = evaluate(a1, ctx);
        } else if (typeof a1.value === "string" || a1.type === "ident" || a1.type === "str") {
            easeName = a1.value || a1.name || "linear";
            tVal = evaluate(a0, ctx);
        } else {
            var v0 = evaluate(a0, ctx);
            if (typeof v0 === "string") {
                easeName = v0;
                tVal = evaluate(a1, ctx);
            } else {
                tVal = v0;
                var v1 = evaluate(a1, ctx);
                easeName = typeof v1 === "string" ? v1 : "linear";
            }
        }
        return evaluateEase(easeName, tVal);
    }
    if (fn === "audioband") {
        var bIdx = argNodes.length > 0 ? Math.max(0, Math.min(15, Math.floor(Number(evaluate(argNodes[0], ctx)) || 0))) : 0;
        var bMin = argNodes.length > 1 ? Number(evaluate(argNodes[1], ctx)) : 0.0;
        var bMax = argNodes.length > 2 ? Number(evaluate(argNodes[2], ctx)) : 1.0;
        if (isNaN(bMin)) bMin = 0.0;
        if (isNaN(bMax)) bMax = 1.0;
        if (typeof LockEnv !== "undefined") {
            if (!LockEnv.exprUsesAudioBands && typeof Qt !== "undefined" && Qt.callLater) {
                Qt.callLater(LockEnv.ensureAudioBandsPrimed);
            }
            return LockEnv.audioBand(bIdx, bMin, bMax);
        }
        var rawBands = (ctx && typeof ctx.get === "function") ? ctx.get("audioBands") : null;
        if (Array.isArray(rawBands) && bIdx < rawBands.length) {
            var rv = Math.max(0.0, Math.min(1.0, Number(rawBands[bIdx]) || 0.0));
            return bMin + (bMax - bMin) * rv;
        }
        var rawPk = (ctx && typeof ctx.get === "function") ? Math.max(0.0, Math.min(1.0, Number(ctx.get("audioPeak")) || 0.0)) : 0.0;
        return bMin + (bMax - bMin) * rawPk;
    }

    if (fn === "prop") {
        if (argNodes.length < 2) return 0;
        var pAlias = argNodes[0].name || String(argNodes[0].value || evaluate(argNodes[0], ctx));
        var pName = argNodes[1].name || String(argNodes[1].value || evaluate(argNodes[1], ctx));
        if (_BLOCKED_IDENTIFIERS[pAlias] || _BLOCKED_IDENTIFIERS[pName]) return 0;
        if (ctx && ctx.engineRef && typeof ctx.engineRef.readElementProp === "function") {
            var sName = (ctx.rawCtx && ctx.rawCtx.screenName) ? ctx.rawCtx.screenName : (ctx.screenName || "");
            var liveProp = ctx.engineRef.readElementProp(pAlias, pName, sName);
            if (liveProp !== undefined) return liveProp;
        }
        if (typeof LockElementRegistry !== "undefined") {
            var regScreen = (ctx && ctx.rawCtx && ctx.rawCtx.screenName) ? ctx.rawCtx.screenName : (ctx && ctx.screenName ? ctx.screenName : "");
            return LockElementRegistry.readProp(pAlias, pName, regScreen);
        }
        if (ctx && ctx.getProp && typeof ctx.getProp === "function") {
            return ctx.getProp(pAlias, pName);
        }
        if (ctx && ctx.get && typeof ctx.get === "function") {
            var eObj = ctx.get(pAlias);
            if (eObj && typeof eObj === "object" && Object.prototype.hasOwnProperty.call(eObj, pName)) {
                return eObj[pName];
            }
        }
        var raw = ctx ? ctx.rawCtx : null;
        if (raw && typeof raw === "object" && Object.prototype.hasOwnProperty.call(raw, pAlias)) {
            var rObj = raw[pAlias];
            if (rObj && typeof rObj === "object" && Object.prototype.hasOwnProperty.call(rObj, pName)) {
                return rObj[pName];
            }
        }
        return 0;
    }

    // Si la función no es pura de cálculo instantáneo (ej. anim, follow, spin, toggle, hover)
    // devolver 0 o el primer argumento
    return argNodes.length > 0 ? evaluate(argNodes[0], ctx) : 0;
}

function evaluateFnCall(name, argNodes, ctx) {
    return evalDefaultFunction(name, argNodes, ctx);
}

function evaluateEase(easingName, t) {
    var name = (easingName || "linear").toLowerCase().replace(/[^a-z]/g, "");
    var x = Math.max(0, Math.min(1, Number(t) || 0));

    if (name === "linear") return x;
    if (name === "inquad") return x * x;
    if (name === "outquad") return 1 - (1 - x) * (1 - x);
    if (name === "inoutquad") return x < 0.5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2;

    if (name === "incubic") return x * x * x;
    if (name === "outcubic") return 1 - Math.pow(1 - x, 3);
    if (name === "inoutcubic") return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;

    if (name === "inquart") return x * x * x * x;
    if (name === "outquart") return 1 - Math.pow(1 - x, 4);
    if (name === "inoutquart") return x < 0.5 ? 8 * x * x * x * x : 1 - Math.pow(-2 * x + 2, 4) / 2;

    if (name === "inquint") return x * x * x * x * x;
    if (name === "outquint") return 1 - Math.pow(1 - x, 5);
    if (name === "inoutquint") return x < 0.5 ? 16 * x * x * x * x * x : 1 - Math.pow(-2 * x + 2, 5) / 2;

    if (name === "insine") return 1 - Math.cos((x * Math.PI) / 2);
    if (name === "outsine") return Math.sin((x * Math.PI) / 2);
    if (name === "inoutsine") return -(Math.cos(Math.PI * x) - 1) / 2;

    if (name === "inexpo") return x === 0 ? 0 : Math.pow(2, 10 * x - 10);
    if (name === "outexpo") return x === 1 ? 1 : 1 - Math.pow(2, -10 * x);
    if (name === "inoutexpo") return x === 0 ? 0 : x === 1 ? 1 : x < 0.5 ? Math.pow(2, 20 * x - 10) / 2 : (2 - Math.pow(2, -20 * x + 10)) / 2;

    if (name === "incirc") return 1 - Math.sqrt(1 - Math.pow(x, 2));
    if (name === "outcirc") return Math.sqrt(1 - Math.pow(x - 1, 2));
    if (name === "inoutcirc") return x < 0.5 ? (1 - Math.sqrt(1 - Math.pow(2 * x, 2))) / 2 : (Math.sqrt(1 - Math.pow(-2 * x + 2, 2)) + 1) / 2;

    if (name === "inback") {
        var c1 = 1.70158;
        var c3 = c1 + 1;
        return c3 * x * x * x - c1 * x * x;
    }
    if (name === "outback") {
        var c1 = 1.70158;
        var c3 = c1 + 1;
        return 1 + c3 * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2);
    }
    if (name === "inoutback") {
        var c1 = 1.70158;
        var c2 = c1 * 1.525;
        return x < 0.5
            ? (Math.pow(2 * x, 2) * ((c2 + 1) * 2 * x - c2)) / 2
            : (Math.pow(2 * x - 2, 2) * ((c2 + 1) * (x * 2 - 2) + c2) + 2) / 2;
    }

    if (name === "outbounce") {
        var n1 = 7.5625;
        var d1 = 2.75;
        if (x < 1 / d1) {
            return n1 * x * x;
        } else if (x < 2 / d1) {
            return n1 * (x -= 1.5 / d1) * x + 0.75;
        } else if (x < 2.5 / d1) {
            return n1 * (x -= 2.25 / d1) * x + 0.9375;
        } else {
            return n1 * (x -= 2.625 / d1) * x + 0.984375;
        }
    }
    if (name === "inbounce") {
        return 1 - evaluateEase("outbounce", 1 - x);
    }
    if (name === "inoutbounce") {
        return x < 0.5
            ? (1 - evaluateEase("outbounce", 1 - 2 * x)) / 2
            : (1 + evaluateEase("outbounce", 2 * x - 1)) / 2;
    }

    return x;
}

/**
 * Evaluación de un nodo del AST contra un contexto
 */
function evaluate(ast, ctx) {
    if (!ast) return 0;
    var resolvedCtx = ctx && typeof ctx.get === "function" ? ctx : makeContext(ctx);

    switch (ast.type) {
        case "num":
            return ast.value;
        case "str":
            return ast.value;
        case "bool":
            return ast.value;
        case "ident":
            return resolvedCtx.get(ast.name);
        case "unary":
            var inner = evaluate(ast.expr, resolvedCtx);
            if (ast.op === "!") return !inner;
            if (ast.op === "-") return -inner;
            if (ast.op === "+") return +inner;
            return inner;
        case "binary":
            if (ast.op === "&&") {
                var lv = evaluate(ast.left, resolvedCtx);
                return lv ? Boolean(evaluate(ast.right, resolvedCtx)) : false;
            }
            if (ast.op === "||") {
                var lv2 = evaluate(ast.left, resolvedCtx);
                return lv2 ? true : Boolean(evaluate(ast.right, resolvedCtx));
            }
            var l = evaluate(ast.left, resolvedCtx);
            var r = evaluate(ast.right, resolvedCtx);
            switch (ast.op) {
                case "+": return l + r;
                case "-": return l - r;
                case "*": return l * r;
                case "/": return r !== 0 ? l / r : 0;
                case "%": return r !== 0 ? l % r : 0;
                case "==": return l == r;
                case "!=": return l != r;
                case "<": return l < r;
                case "<=": return l <= r;
                case ">": return l > r;
                case ">=": return l >= r;
                default: return 0;
            }
        case "ternary":
            var cond = evaluate(ast.cond, resolvedCtx);
            return cond ? evaluate(ast.consequent, resolvedCtx) : evaluate(ast.alternate, resolvedCtx);
        case "call":
            return resolvedCtx.call(ast.name, ast.args, ast, resolvedCtx);
        default:
            return 0;
    }
}

/**
 * Comprueba si la cadena es un atajo CAD relativo
 */
function isCadExpr(str) {
    if (!str || typeof str !== "string") return false;
    var s = str.trim();
    if (/^(\+=|-=|\*=|\/=|[-+*\/])\s*[\d.]+$/.test(s)) return true;
    return false;
}

/**
 * Evalúa operaciones CAD relativas
 */
function evalCad(str, currentVal, from, to) {
    if (!str || typeof str !== "string") return currentVal;
    var s = str.trim();

    if (/^\+=\s*([\d.]+)$/.test(s)) {
        var n = parseFloat(s.replace("+=", ""));
        return isNaN(n) ? currentVal : (currentVal + n);
    }
    if (/^-=\s*([\d.]+)$/.test(s)) {
        var n = parseFloat(s.replace("-=", ""));
        return isNaN(n) ? currentVal : (currentVal - n);
    }
    if (/^\*=\s*([\d.]+)$/.test(s)) {
        var n = parseFloat(s.replace("*=", ""));
        return isNaN(n) ? currentVal : (currentVal * n);
    }
    if (/^\/=\s*([\d.]+)$/.test(s)) {
        var n = parseFloat(s.replace("/=", ""));
        return (!isNaN(n) && n !== 0) ? (currentVal / n) : currentVal;
    }

    if (s.startsWith("+")) {
        var n = parseFloat(s.substring(1));
        return isNaN(n) ? currentVal : (currentVal + n);
    }
    if (s.startsWith("*")) {
        var n = parseFloat(s.substring(1));
        return isNaN(n) ? currentVal : (currentVal * n);
    }
    if (s.startsWith("/")) {
        var n = parseFloat(s.substring(1));
        return (!isNaN(n) && n !== 0) ? (currentVal / n) : currentVal;
    }
    if (s.startsWith("-")) {
        var n = parseFloat(s.substring(1));
        return isNaN(n) ? currentVal : (currentVal - n);
    }

    return currentVal;
}

/**
 * Interfaz pública principal: evalúa cualquier nodo o expresión numérica
 */
function evalNode(nodeOrStr, contextObj, engineRef) {
    if (typeof nodeOrStr === "number") return nodeOrStr;
    if (!nodeOrStr || typeof nodeOrStr !== "string") return 0;
    var s = nodeOrStr.trim();
    if (s === "") return 0;

    // Atajos CAD explícitos relativos
    if (isCadExpr(s)) {
        var curVal = (contextObj && contextObj.baseValue !== undefined) ? contextObj.baseValue : 0;
        return evalCad(s, curVal);
    }

    var ast = parse(s);
    if (!ast) {
        var n = parseFloat(s);
        return (!isNaN(n) && isFinite(n)) ? n : 0;
    }

    var ctx = makeContext(contextObj, engineRef);
    var res = evaluate(ast, ctx);
    return (typeof res === "number") ? res : (Number(res) || 0);
}

/**
 * Evalúa cualquier expresión devolviendo su valor sin coerción numérica (string | number | boolean).
 */
function evalValue(nodeOrStr, contextObj, engineRef) {
    if (typeof nodeOrStr === "number" || typeof nodeOrStr === "boolean") return nodeOrStr;
    if (!nodeOrStr || typeof nodeOrStr !== "string") return "";
    var s = nodeOrStr.trim();
    if (s === "") return "";

    var ast = parse(s);
    if (!ast) return s;

    var ctx = makeContext(contextObj, engineRef);
    var res = evaluate(ast, ctx);
    return (res === undefined || res === null) ? "" : res;
}

/**
 * Interfaz pública principal: evalúa condiciones booleanas
 */
function evalCondition(condStr, contextObj, engineRef) {
    if (!condStr || typeof condStr !== "string") return false;
    var s = condStr.trim();
    if (s === "") return false;
    if (s === "true" || s === "1") return true;
    if (s === "false" || s === "0") return false;

    var ast = parse(s);
    if (!ast) return false;

    var ctx = makeContext(contextObj, engineRef);
    return Boolean(evaluate(ast, ctx));
}
