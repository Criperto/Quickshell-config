.pragma library

/**
 * PresetSanitizer.js
 * Validación estricta de nombres de presets (prevención de Path Traversal / inyección)
 * y sanitización estructural de árboles de objetos del Lockscreen.
 */

var CURRENT_SCHEMA_VERSION = 2;

var BUILTIN_NAMES = {
    "default": true,
    "default_liquidglass": true,
    "default_classic": true
};

var RESERVED_NAMES = {
    "default": true,
    "default_liquidglass": true,
    "default_classic": true,
    "active": true
};

var _VALID_SCALE_MODES = { "fitMin": true, "height": true, "width": true, "none": true };
var _VALID_POS_MODES = { "ratio": true, "anchor": true };
var _VALID_NOTIF_FLOWS = { "top_to_bottom": true, "bottom_to_top": true, "left_to_right": true, "right_to_left": true };
var _VALID_NOTIF_STACKS = { "list": true, "cascade": true };
var _VALID_NOTIF_DISMISS = { "swipe": true, "button": true, "both": true, "none": true };
var _VALID_NOTIF_PRIVACY = { "inherit": true, "full": true, "hide_body": true, "count_only": true };
var _VALID_NOTIF_IMG_ROLES = { "appIcon": true, "image": true };

var KNOWN_TYPES = {
    "group": true, "shape": true, "clock": true, "date": true, "custom_text": true,
    "weather_temp": true, "weather_icon": true, "wallpaper_mask": true,
    "password_input": true, "password_submit": true, "auth_feedback": true,
    "power_button": true, "power_shutdown": true, "power_reboot": true, "power_suspend": true, "power_logout": true,
    "media": true, "media_art": true, "media_title": true, "media_artist": true,
    "media_position": true, "media_duration": true, "media_lyrics": true,
    "media_prev": true, "media_play_pause": true, "media_next": true, "media_shuffle": true, "media_loop": true,
    "media_button": true,
    "progress_widget": true, "status_pill": true, "user_avatar": true, "battery": true,
    "notif_badge": true, "notif_list": true, "notif_icon": true
};

function _clampNum(val, minV, maxV, fallback) {
    var n = Number(val);
    if (!isFinite(n)) return fallback;
    return Math.max(minV, Math.min(maxV, n));
}

var _RE_VALID_NAME = /^[A-Za-z0-9_\-áéíóúÁÉÍÓÚñÑüÜ]{1,64}$/;

/**
 * Verifica que el nombre del preset sea un identificador de archivo seguro
 * (sin '/', '\', '..', espacios, ni metacaracteres de shell).
 */
function isValidPresetName(name) {
    if (typeof name !== "string") return false;
    var s = name.trim();
    if (s === "" || s.length > 64) return false;
    if (s.indexOf("..") !== -1 || s.indexOf("/") !== -1 || s.indexOf("\\") !== -1) return false;
    if (s.charAt(0) === "." || s.charAt(0) === "-") return false;
    return _RE_VALID_NAME.test(s);
}

function isBuiltinPresetName(name) {
    if (typeof name !== "string") return false;
    return BUILTIN_NAMES[name.trim()] === true;
}

function isReservedPresetName(name) {
    if (typeof name !== "string") return false;
    return RESERVED_NAMES[name.trim()] === true;
}

function sanitizePresetName(name) {
    if (typeof name !== "string") return "";
    var clean = name.trim()
        .replace(/\.\.+/g, "_")
        .replace(/[^A-Za-z0-9_\-áéíóúÁÉÍÓÚñÑüÜ]+/g, "_")
        .replace(/^[_\-.]+|[_\-.]+$/g, "");
    if (clean.length > 64) {
        clean = clean.slice(0, 64).replace(/[_\-.]+$/g, "");
    }
    return isValidPresetName(clean) ? clean : "";
}

/**
 * Valida una lista de objetos de preset descartando entradas inválidas
 * y rompiendo ciclos en groupId.
 */
function sanitizeObjects(list, warningsOut) {
    if (!Array.isArray(list)) return [];
    var warns = Array.isArray(warningsOut) ? warningsOut : null;
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var o = list[i];
        if (o && typeof o === "object" && typeof o.id === "string" && o.id !== "") {
            out.push(o);
        } else {
            var wmsg = "Invalid object skipped at index " + i;
            if (warns) warns.push(wmsg);
            console.warn("[PresetSanitizer]", wmsg);
        }
    }
    var byId = {};
    for (var a = 0; a < out.length; a++) {
        byId[out[a].id] = out[a];
    }
    for (var j = 0; j < out.length; j++) {
        var obj = out[j];
        if (obj.type !== undefined && !KNOWN_TYPES[obj.type]) {
            var utMsg = "Unknown widget type '" + obj.type + "' on '" + obj.id + "'";
            if (warns) warns.push(utMsg);
            console.warn("[PresetSanitizer]", utMsg);
        }
        if (obj.posX_ratio !== undefined) obj.posX_ratio = _clampNum(obj.posX_ratio, -2.0, 3.0, 0.5);
        if (obj.posY_ratio !== undefined) obj.posY_ratio = _clampNum(obj.posY_ratio, -2.0, 3.0, 0.5);
        if (obj.baseWidth !== undefined) obj.baseWidth = _clampNum(obj.baseWidth, 2.0, 8000.0, 120.0);
        if (obj.baseHeight !== undefined) obj.baseHeight = _clampNum(obj.baseHeight, 2.0, 8000.0, 40.0);
        if (obj.scaleX !== undefined) obj.scaleX = _clampNum(obj.scaleX, 0.01, 25.0, 1.0);
        if (obj.scaleY !== undefined) obj.scaleY = _clampNum(obj.scaleY, 0.01, 25.0, 1.0);
        if (obj.uniformScale !== undefined) obj.uniformScale = _clampNum(obj.uniformScale, 0.01, 25.0, 1.0);
        if (obj.elementOpacity !== undefined) obj.elementOpacity = _clampNum(obj.elementOpacity, 0.0, 1.0, 1.0);
        if (obj.fillAlpha !== undefined) obj.fillAlpha = _clampNum(obj.fillAlpha, 0.0, 1.0, 1.0);
        if (obj.baseFontSize !== undefined) obj.baseFontSize = _clampNum(obj.baseFontSize, 4.0, 500.0, 16.0);
        if (obj.radiusUniform !== undefined) obj.radiusUniform = _clampNum(obj.radiusUniform, 0.0, 500.0, 16.0);
        if (obj.strokeWidth !== undefined) obj.strokeWidth = _clampNum(obj.strokeWidth, 0.0, 100.0, 1.5);
        if (obj.blurAmount !== undefined) obj.blurAmount = _clampNum(obj.blurAmount, 0.0, 1.0, 0.85);
        if (obj.blurMax !== undefined) obj.blurMax = _clampNum(obj.blurMax, 0.0, 128.0, 48.0);
        if (obj.rotation !== undefined) obj.rotation = _clampNum(obj.rotation, -3600.0, 3600.0, 0.0);
        if (obj.scaleMode !== undefined && !_VALID_SCALE_MODES[obj.scaleMode]) {
            obj.scaleMode = "fitMin";
        }
        if (obj.positionMode !== undefined && !_VALID_POS_MODES[obj.positionMode]) {
            obj.positionMode = "ratio";
        }
        if (obj.anchorX !== undefined) {
            var ax = Number(obj.anchorX);
            obj.anchorX = isFinite(ax) ? Math.max(0.0, Math.min(1.0, ax)) : 0.5;
        }
        if (obj.anchorY !== undefined) {
            var ay = Number(obj.anchorY);
            obj.anchorY = isFinite(ay) ? Math.max(0.0, Math.min(1.0, ay)) : 0.5;
        }
        if (obj.anchorOffsetX !== undefined) {
            var aox = Number(obj.anchorOffsetX);
            obj.anchorOffsetX = isFinite(aox) ? aox : 0.0;
        }
        if (obj.anchorOffsetY !== undefined) {
            var aoy = Number(obj.anchorOffsetY);
            obj.anchorOffsetY = isFinite(aoy) ? aoy : 0.0;
        }
        if (obj.flowDirection !== undefined && !_VALID_NOTIF_FLOWS[obj.flowDirection]) {
            obj.flowDirection = "top_to_bottom";
        }
        if (obj.stackEffect !== undefined && !_VALID_NOTIF_STACKS[obj.stackEffect]) {
            obj.stackEffect = "list";
        }
        if (obj.dismissMode !== undefined && !_VALID_NOTIF_DISMISS[obj.dismissMode]) {
            obj.dismissMode = "swipe";
        }
        if (obj.privacyOverride !== undefined && !_VALID_NOTIF_PRIVACY[obj.privacyOverride]) {
            obj.privacyOverride = "inherit";
        }
        if (obj.notifImageRole !== undefined && !_VALID_NOTIF_IMG_ROLES[obj.notifImageRole]) {
            obj.notifImageRole = "appIcon";
        }
        if (obj.maxItems !== undefined) {
            var mi = Number(obj.maxItems);
            obj.maxItems = isFinite(mi) ? Math.max(0, Math.min(100, Math.round(mi))) : 10;
        }
        if (obj.swipeThreshold !== undefined) {
            var st = Number(obj.swipeThreshold);
            obj.swipeThreshold = isFinite(st) ? Math.max(0.1, Math.min(0.85, st)) : 0.35;
        }
        if (obj.cardSpacing !== undefined) {
            var cs = Number(obj.cardSpacing);
            obj.cardSpacing = isFinite(cs) ? Math.max(0, Math.min(200, cs)) : 10;
        }

        var seen = {};
        var cur = out[j];
        seen[cur.id] = true;
        var hops = 0;
        while (cur.groupId && byId[cur.groupId] && hops++ < 256) {
            if (seen[cur.groupId]) {
                console.warn("[PresetSanitizer] ciclo de grupos en", out[j].id, "-> groupId vaciado");
                out[j].groupId = "";
                break;
            }
            seen[cur.groupId] = true;
            cur = byId[cur.groupId];
        }
    }
    return out;
}

/**
 * Normaliza la estructura raíz de un preset (v1 o v2) preservando su apariencia.
 */
function migratePreset(preset, warningsOut) {
    if (!preset || typeof preset !== "object") return preset;
    var ver = Number(preset.schemaVersion);
    if (!isFinite(ver) || ver < 1) ver = 1;
    preset.schemaVersion = ver;
    var rw = Number(preset.refWidth);
    var rh = Number(preset.refHeight);
    preset.refWidth = (isFinite(rw) && rw > 0) ? Math.round(rw) : 1920;
    preset.refHeight = (isFinite(rh) && rh > 0) ? Math.round(rh) : 1080;
    if (Array.isArray(preset.objects)) {
        preset.objects = sanitizeObjects(preset.objects, warningsOut);
    }
    return preset;
}
