.pragma library

/**
 * PresetSanitizer.js
 * Validación estricta de nombres de presets (prevención de Path Traversal / inyección)
 * y sanitización estructural de árboles de objetos del Lockscreen.
 */

var RESERVED_NAMES = {
    "default": true,
    "default_liquidglass": true,
    "active": true
};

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
function sanitizeObjects(list) {
    if (!Array.isArray(list)) return [];
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var o = list[i];
        if (o && typeof o === "object" && typeof o.id === "string" && o.id !== "") {
            out.push(o);
        } else {
            console.warn("[PresetSanitizer] objeto inválido descartado en índice", i);
        }
    }
    var byId = {};
    for (var a = 0; a < out.length; a++) {
        byId[out[a].id] = out[a];
    }
    for (var j = 0; j < out.length; j++) {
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
