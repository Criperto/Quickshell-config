.pragma library

// SpellLogic.js — Lógica pura para corrección ortográfica en Quickshell
// Tokenización Unicode, filtros heurísticos, protocolo Hunspell y cálculo geométrico.

/**
 * Normaliza un código de idioma (ej. "es_AR.UTF-8", "es-ar", "es_ar" -> "es_AR").
 */
function normalizeLocale(loc) {
    if (!loc || typeof loc !== "string") return "";
    var clean = loc.trim().split(".")[0].split("@")[0];
    clean = clean.replace(/-/g, "_");
    var parts = clean.split("_");
    if (parts.length === 1) {
        return parts[0].toLowerCase();
    }
    return parts[0].toLowerCase() + "_" + parts[1].toUpperCase();
}

/**
 * Resuelve la lista de idiomas prioritarios.
 * @param {string} systemLocale - Ej: "es_AR.UTF-8"
 * @param {Object} config - { languageSource: "auto"|"custom", languages: string|Array }
 * @param {Array<string>} availableDicts - Lista de diccionarios instalados (ej. ["es_AR", "en_US"])
 * @returns {Array<string>} Lista ordenada de códigos de idioma válidos
 */
function resolveEffectiveLanguages(systemLocale, config, availableDicts) {
    var available = Array.isArray(availableDicts) ? availableDicts.map(normalizeLocale) : [];
    var cfg = config || {};
    var resolved = [];

    if (cfg.languageSource === "custom" && cfg.languages) {
        var list = Array.isArray(cfg.languages) ? cfg.languages : String(cfg.languages).split(",");
        for (var i = 0; i < list.length; i++) {
            var item = normalizeLocale(list[i]);
            if (item && resolved.indexOf(item) === -1) {
                // Si hay lista de disponibles, verificar disponibilidad; si no, permitirlo
                if (available.length === 0 || available.indexOf(item) !== -1) {
                    resolved.push(item);
                }
            }
        }
    }

    if (resolved.length === 0) {
        var sys = normalizeLocale(systemLocale);
        if (sys) {
            if (available.length === 0 || available.indexOf(sys) !== -1) {
                resolved.push(sys);
            } else {
                // Intentar coincidencia de idioma base (ej: "es" si "es_AR" no está, o "es_ES")
                var baseLang = sys.split("_")[0];
                for (var j = 0; j < available.length; j++) {
                    if (available[j].split("_")[0] === baseLang) {
                        resolved.push(available[j]);
                        break;
                    }
                }
            }
        }
    }

    // Fallback a disponibles o "es_AR"
    if (resolved.length === 0 && available.length > 0) {
        resolved.push(available[0]);
    } else if (resolved.length === 0) {
        resolved.push("es_AR");
    }

    return resolved;
}

/**
 * Tokeniza un texto extrayendo palabras y sus posiciones [start, end].
 * Soporta caracteres alfabéticos Unicode y apóstrofes internos.
 * @param {string} text
 * @param {Object} [options]
 * @returns {Array<{word: string, start: int, end: int}>}
 */
function tokenize(text, options) {
    if (!text || typeof text !== "string") return [];

    var opts = options || {};
    var ignoreUppercase = opts.ignoreUppercase !== false;
    var ignoreWithDigits = opts.ignoreWithDigits !== false;
    var ignoreCamelCase = opts.ignoreCamelCase !== false;
    var ignoreSnakeCase = opts.ignoreSnakeCase !== false;
    var minWordLength = typeof opts.minWordLength === "number" ? opts.minWordLength : 2;

    // Máscara temporal para URLs y emails si se pide ignorar
    var cleanText = text;
    var urlEmailRanges = [];
    var urlEmailRegex = /(https?:\/\/[^\s]+|www\.[^\s]+|[\w.+-]+@[\w-]+\.[\w.-]+)/g;
    var match;
    while ((match = urlEmailRegex.exec(cleanText)) !== null) {
        urlEmailRanges.push({ start: match.index, end: match.index + match[0].length });
    }

    // Regex para palabras con apóstrofes internos compatible con Qt Quick QJSEngine/V4 y Node.js
    var wordRegex = /[a-zA-Z\u00C0-\u024F\u0400-\u04FF]+(?:['’][a-zA-Z\u00C0-\u024F\u0400-\u04FF]+)*/g;
    var tokens = [];

    while ((match = wordRegex.exec(text)) !== null) {
        var word = match[0];
        var start = match.index;
        var end = start + word.length;

        // Comprobar si solapa con URL o email
        var inIgnoredRange = false;
        for (var i = 0; i < urlEmailRanges.length; i++) {
            if (start >= urlEmailRanges[i].start && end <= urlEmailRanges[i].end) {
                inIgnoredRange = true;
                break;
            }
        }
        if (inIgnoredRange) continue;

        // Verificar longitud mínima
        if (word.length < minWordLength) continue;

        // Verificar si contiene números o caracteres adyacentes a dígitos (ej: "h1", "v2")
        if (ignoreWithDigits) {
            var charBefore = start > 0 ? text.charAt(start - 1) : "";
            var charAfter = end < text.length ? text.charAt(end) : "";
            if (/\d/.test(charBefore) || /\d/.test(charAfter)) {
                continue;
            }
        }

        // Ignorar todo en MAYÚSCULAS (ej. "NASA", "HTML", "CPU")
        if (ignoreUppercase && word.length > 1 && word === word.toUpperCase() && word !== word.toLowerCase()) {
            continue;
        }

        // Ignorar snake_case si está unido por guión bajo
        if (ignoreSnakeCase) {
            var prevChar = start > 0 ? text.charAt(start - 1) : "";
            var nextChar = end < text.length ? text.charAt(end) : "";
            if (prevChar === "_" || nextChar === "_") {
                continue;
            }
        }

        // Ignorar camelCase (ej: "miVariable", "blockId")
        if (ignoreCamelCase && word.length > 2) {
            // Contiene una minúscula seguida inmediatamente por mayúscula
            if (/[a-z\u00E0-\u00FD\u0430-\u044F][A-Z\u00C0-\u00DD\u0410-\u042F]/.test(word)) {
                continue;
            }
        }

        tokens.push({
            word: word,
            start: start,
            end: end
        });
    }

    return tokens;
}

/**
 * Parsea la respuesta del protocolo interactivo hunspell -a.
 * Protocolo hunspell:
 *   * = OK
 *   + <derivado> = OK
 *   - <compuesto> = OK
 *   & <palabra> <conteo> <offset>: <sug1>, <sug2>, ... = Error con sugerencias
 *   # <palabra> <offset> = Error sin sugerencias
 * @param {string} hunspellOutput - Salida para una o más palabras (separadas por líneas vacías)
 * @returns {Array<{word: string, ok: boolean, suggestions: Array<string>}>}
 */
function parseHunspellResponse(hunspellOutput) {
    if (!hunspellOutput || typeof hunspellOutput !== "string") return [];

    var lines = hunspellOutput.split("\n");
    var results = [];

    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (line === "" || line.startsWith("@(#)")) {
            // Encabezado de versión o separador entre palabras
            continue;
        }

        var prefix = line.charAt(0);
        if (prefix === "*" || prefix === "+" || prefix === "-") {
            results.push({
                word: "",
                ok: true,
                suggestions: []
            });
        } else if (prefix === "#") {
            var partsHash = line.split(/\s+/);
            var badWordHash = partsHash[1] || "";
            results.push({
                word: badWordHash,
                ok: false,
                suggestions: []
            });
        } else if (prefix === "&") {
            var colonIdx = line.indexOf(":");
            var header = colonIdx !== -1 ? line.substring(0, colonIdx) : line;
            var sugsStr = colonIdx !== -1 ? line.substring(colonIdx + 1) : "";

            var headerParts = header.split(/\s+/);
            var badWordAmp = headerParts[1] || "";

            var sugs = sugsStr.split(",").map(function(s) {
                return s.trim();
            }).filter(function(s) {
                return s.length > 0;
            });

            results.push({
                word: badWordAmp,
                ok: false,
                suggestions: sugs
            });
        }
    }

    return results;
}

/**
 * Calcula segmentos de línea continua para dibujar la onda ondulada debajo de una palabra.
 * Soporta palabras que se quiebran en múltiples líneas.
 * @param {Function} positionToRectFn - Función (pos) => { x, y, width, height } de TextEdit
 * @param {int} start - Índice de inicio en el texto
 * @param {int} end - Índice de fin en el texto
 * @returns {Array<{x: real, y: real, width: real, height: real}>}
 */
function calculateWaveSegments(positionToRectFn, start, end) {
    if (typeof positionToRectFn !== "function" || start >= end || start < 0) {
        return [];
    }

    var rStart = positionToRectFn(start);
    var rEnd = positionToRectFn(end);
    if (!rStart || !rEnd) return [];

    // Si start y end están en la misma línea (mismo Y dentro de una tolerancia)
    if (Math.abs(rStart.y - rEnd.y) < 4) {
        return [{
            x: rStart.x,
            y: rStart.y + (rStart.height || 16),
            width: Math.max(2, rEnd.x - rStart.x),
            height: rStart.height || 16
        }];
    }

    // Si la palabra salta de línea (wrap en el medio de una palabra larga o guionado),
    // recorrer caracter por caracter y agrupar por Y
    var segments = [];
    var curSegment = null;

    for (var pos = start; pos <= end; pos++) {
        var r = positionToRectFn(pos);
        if (!r) continue;

        if (!curSegment) {
            curSegment = {
                startX: r.x,
                endX: r.x,
                y: r.y + (r.height || 16),
                height: r.height || 16
            };
        } else if (Math.abs(r.y + (r.height || 16) - curSegment.y) < 4) {
            curSegment.endX = r.x;
        } else {
            // Salto de línea detectado
            if (curSegment.endX > curSegment.startX) {
                segments.push({
                    x: curSegment.startX,
                    y: curSegment.y,
                    width: curSegment.endX - curSegment.startX,
                    height: curSegment.height
                });
            }
            curSegment = {
                startX: r.x,
                endX: r.x,
                y: r.y + (r.height || 16),
                height: r.height || 16
            };
        }
    }

    if (curSegment && curSegment.endX > curSegment.startX) {
        segments.push({
            x: curSegment.startX,
            y: curSegment.y,
            width: curSegment.endX - curSegment.startX,
            height: curSegment.height
        });
    }

    return segments;
}

/**
 * Busca si una posición de cursor está dentro de un rango de error.
 * @param {Array<{start: int, end: int, word: string, suggestions: Array<string>}>} ranges
 * @param {int} cursorPosition
 * @returns {Object|null}
 */
function findRangeAt(ranges, cursorPosition) {
    if (!Array.isArray(ranges) || cursorPosition < 0) return null;
    for (var i = 0; i < ranges.length; i++) {
        var r = ranges[i];
        if (r && cursorPosition >= r.start && cursorPosition <= r.end) {
            return r;
        }
    }
    return null;
}

/**
 * Ajusta la capitalización de una sugerencia según la palabra original.
 * Ej: "kasa" -> "casa", pero "Kasa" -> "Casa", "KASA" -> "CASA".
 */
function matchCapitalization(original, suggestion) {
    if (!original || !suggestion) return suggestion;
    if (original === original.toUpperCase()) {
        return suggestion.toUpperCase();
    }
    var firstUpper = original.charAt(0) === original.charAt(0).toUpperCase() &&
                     original.charAt(0) !== original.charAt(0).toLowerCase();
    if (firstUpper) {
        return suggestion.charAt(0).toUpperCase() + suggestion.slice(1);
    }
    return suggestion;
}
