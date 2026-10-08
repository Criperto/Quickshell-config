// EditorLogic.js — Funciones puras para edición Markdown (Fase 3)
.pragma library

/**
 * Determina la información de la línea en una posición dada.
 */
function getLineInfo(text, pos) {
    var str = text || "";
    var len = str.length;
    var p = Math.max(0, Math.min(pos, len));
    var lineStart = p;
    while (lineStart > 0 && str[lineStart - 1] !== "\n") {
        lineStart--;
    }
    var lineEnd = p;
    while (lineEnd < len && str[lineEnd] !== "\n" && str[lineEnd] !== "\r") {
        lineEnd++;
    }
    var lineText = str.substring(lineStart, lineEnd);
    return {
        start: lineStart,
        end: lineEnd,
        text: lineText,
        cursorOffset: p - lineStart
    };
}

/**
 * Verifica si el formato inline está activo en el cursor o selección.
 */
function isInlineFormatActive(text, selStart, selEnd, marker, closeMarker) {
    if (!text || !marker) return false;
    var s = Math.min(selStart, selEnd);
    var e = Math.max(selStart, selEnd);
    var openM = marker;
    var closeM = closeMarker || marker;
    var oLen = openM.length;
    var cLen = closeM.length;

    // Caso 1: Hay selección de texto
    if (s !== e) {
        // Marcador inmediatamente afuera: **seleccion**
        if (s >= oLen && e + cLen <= text.length) {
            if (text.substring(s - oLen, s) === openM && text.substring(e, e + cLen) === closeM) {
                return true;
            }
        }
        // Marcador adentro: **seleccion**
        if (e - s >= oLen + cLen) {
            if (text.substring(s, s + oLen) === openM && text.substring(e - cLen, e) === closeM) {
                return true;
            }
        }
    } else {
        // Caso 2: Cursor sin selección. Buscar en la palabra actual o límites cercanos
        var line = getLineInfo(text, s);
        var before = text.substring(line.start, s);
        var after = text.substring(s, line.end);
        var countBefore = (before.match(new RegExp(escapeRegex(openM), "g")) || []).length;
        var countAfter = (after.match(new RegExp(escapeRegex(closeM), "g")) || []).length;
        if (countBefore % 2 === 1 && countAfter % 2 === 1) {
            return true;
        }
    }
    return false;
}

/**
 * Calcula las operaciones de inserción/remoción para alternar formato inline (negrita, cursiva, código, etc.).
 * Retorna { action: "remove" | "add", ops: [...] }
 */
function getInlineToggleOps(text, selStart, selEnd, marker, closeMarker) {
    var str = text || "";
    var s = Math.min(selStart, selEnd);
    var e = Math.max(selStart, selEnd);
    var openM = marker;
    var closeM = closeMarker || marker;
    var oLen = openM.length;
    var cLen = closeM.length;

    if (s === e) {
        // Si no hay selección, expandir a la palabra bajo el cursor
        var wordStart = s;
        while (wordStart > 0 && /[\wáéíóúñÁÉÍÓÚÑ]/.test(str[wordStart - 1])) wordStart--;
        var wordEnd = e;
        while (wordEnd < str.length && /[\wáéíóúñÁÉÍÓÚÑ]/.test(str[wordEnd])) wordEnd++;
        if (wordStart !== wordEnd) {
            s = wordStart;
            e = wordEnd;
        }
    }

    // 1. Verificar si está envuelto por fuera: [s - oLen, s] === openM && [e, e + cLen] === closeM
    if (s >= oLen && e + cLen <= str.length) {
        if (str.substring(s - oLen, s) === openM && str.substring(e, e + cLen) === closeM) {
            return {
                action: "remove",
                // Remover primero el sufijo para no alterar el offset del prefijo
                ops: [
                    { type: "remove", start: e, end: e + cLen },
                    { type: "remove", start: s - oLen, end: s }
                ],
                newSelStart: s - oLen,
                newSelEnd: e - oLen
            };
        }
    }

    // 2. Verificar si está envuelto por dentro: [s, s + oLen] === openM && [e - cLen, e] === closeM
    if (e - s >= oLen + cLen) {
        if (str.substring(s, s + oLen) === openM && str.substring(e - cLen, e) === closeM) {
            return {
                action: "remove",
                ops: [
                    { type: "remove", start: e - cLen, end: e },
                    { type: "remove", start: s, end: s + oLen }
                ],
                newSelStart: s,
                newSelEnd: e - oLen - cLen
            };
        }
    }

    // 3. No está envuelto: agregar marcadores
    return {
        action: "add",
        // Insertar primero el sufijo para que la inserción del prefijo no altere la posición del sufijo
        ops: [
            { type: "insert", pos: e, text: closeM },
            { type: "insert", pos: s, text: openM }
        ],
        newSelStart: s + oLen,
        newSelEnd: e + oLen
    };
}

/**
 * Calcula operaciones para alternar prefijo de línea (encabezados, listas, citas).
 */
function getLinePrefixOps(text, cursorPos, prefix) {
    var str = text || "";
    var line = getLineInfo(str, cursorPos);
    var lineText = line.text;

    // Encabezados (#, ##, ###)
    if (/^#{1,6}\s/.test(prefix)) {
        var existingHeading = lineText.match(/^(\s*)(#{1,6}\s*)/);
        if (existingHeading) {
            var headLen = existingHeading[0].length;
            if (existingHeading[2].trim() === prefix.trim()) {
                // Mismo encabezado: remover
                return {
                    ops: [{ type: "remove", start: line.start, end: line.start + headLen }],
                    newCursor: Math.max(line.start, cursorPos - headLen)
                };
            } else {
                // Reemplazar por el nuevo encabezado
                return {
                    ops: [
                        { type: "remove", start: line.start, end: line.start + headLen },
                        { type: "insert", pos: line.start, text: prefix }
                    ],
                    newCursor: line.start + prefix.length + Math.max(0, cursorPos - line.start - headLen)
                };
            }
        } else {
            // No tenía encabezado: insertar al inicio
            return {
                ops: [{ type: "insert", pos: line.start, text: prefix }],
                newCursor: cursorPos + prefix.length
            };
        }
    }

    // Listas y citas: si ya empieza con el prefijo, remover; si no, agregar
    if (lineText.startsWith(prefix)) {
        return {
            ops: [{ type: "remove", start: line.start, end: line.start + prefix.length }],
            newCursor: Math.max(line.start, cursorPos - prefix.length)
        };
    } else {
        return {
            ops: [{ type: "insert", pos: line.start, text: prefix }],
            newCursor: cursorPos + prefix.length
        };
    }
}

/**
 * Manejo inteligente de Enter (continuación de listas, salida si está vacía).
 */
function getSmartEnter(text, cursorPos) {
    var str = text || "";
    var line = getLineInfo(str, cursorPos);
    var lineBefore = str.substring(line.start, cursorPos);
    var lineAfter = str.substring(cursorPos, line.end);

    // Solo si el cursor está al final de la línea (o solo hay espacios después)
    if (lineAfter.trim() !== "") return null;

    function isBlank(s) {
        return !s || s.replace(/[\s\u200B\uFEFF]/g, "") === "";
    }

    // 1. Checklist: - [ ] o - [x]
    var checkMatch = lineBefore.match(/^(\s*)(-\s*\[[ xX]\]\s+)(.*)$/);
    if (checkMatch) {
        if (isBlank(checkMatch[3])) {
            // Salir de la lista (remover prefijo vacío)
            return {
                action: "exit_list",
                ops: [{ type: "remove", start: line.start, end: line.end }],
                newCursor: line.start
            };
        } else {
            var checkPrefix = "\n" + checkMatch[1] + "- [ ] ";
            return {
                action: "continue_list",
                ops: [{ type: "insert", pos: cursorPos, text: checkPrefix }],
                newCursor: cursorPos + checkPrefix.length
            };
        }
    }

    // 2. Viñetas: - o * o + (exigir \s+ tras el marcador para evitar falsos positivos como -5 o *texto*)
    var bulletMatch = lineBefore.match(/^(\s*)([-*+])\s+(.*)$/);
    if (bulletMatch) {
        if (isBlank(bulletMatch[3])) {
            return {
                action: "exit_list",
                ops: [{ type: "remove", start: line.start, end: line.end }],
                newCursor: line.start
            };
        } else {
            var marker = bulletMatch[2];
            var nextPrefix = "\n" + bulletMatch[1] + marker + " ";
            return {
                action: "continue_list",
                ops: [{ type: "insert", pos: cursorPos, text: nextPrefix }],
                newCursor: cursorPos + nextPrefix.length
            };
        }
    }

    // 3. Lista numerada: 1. o 1) (exigir \s+ para evitar falsos positivos como 3.14)
    var numMatch = lineBefore.match(/^(\s*)(\d+)([\.\)])\s+(.*)$/);
    if (numMatch) {
        if (isBlank(numMatch[4])) {
            return {
                action: "exit_list",
                ops: [{ type: "remove", start: line.start, end: line.end }],
                newCursor: line.start
            };
        } else {
            var nextNum = parseInt(numMatch[2], 10) + 1;
            var delim = numMatch[3];
            var numPrefix = "\n" + numMatch[1] + nextNum + delim + " ";
            return {
                action: "continue_list",
                ops: [{ type: "insert", pos: cursorPos, text: numPrefix }],
                newCursor: cursorPos + numPrefix.length
            };
        }
    }

    // 4. Cita: >
    var quoteMatch = lineBefore.match(/^(\s*>+\s+)(.*)$/);
    if (quoteMatch) {
        if (isBlank(quoteMatch[2])) {
            return {
                action: "exit_list",
                ops: [{ type: "remove", start: line.start, end: line.end }],
                newCursor: line.start
            };
        } else {
            return {
                action: "continue_list",
                ops: [{ type: "insert", pos: cursorPos, text: "\n> " }],
                newCursor: cursorPos + 3
            };
        }
    }

    return null;
}

/**
 * Backspace en ítem de lista vacío: elimina el prefijo para salir de la lista.
 */
function getSmartBackspace(text, cursorPos) {
    var str = text || "";
    var line = getLineInfo(str, cursorPos);
    var lineBefore = str.substring(line.start, cursorPos);

    function isBlank(s) {
        return !s || s.replace(/[\s\u200B\uFEFF]/g, "") === "";
    }

    var listMatch = lineBefore.match(/^(\s*[-*+]\s*|\s*\d+[\.\)]\s*|\s*-\s*\[[ xX]\]\s*|\s*>+\s*)(.*)$/);
    if (listMatch && isBlank(listMatch[2])) {
        return {
            ops: [{ type: "remove", start: line.start, end: line.end }],
            newCursor: line.start
        };
    }
    return null;
}

/**
 * Auto-cierre de pares (paréntesis, corchetes, comillas, backticks).
 * Nota: No auto-cerrar '*' porque choca con negrita y viñetas.
 */
function getPairAutoClose(char) {
    var pairs = {
        "(": ")",
        "[": "]",
        "{": "}",
        "`": "`",
        "\"": "\""
    };
    return pairs[char] || null;
}

/**
 * Manejo de indentación de línea con Tab (indentar) o Shift+Tab (des-indentar).
 */
function getIndentOps(text, cursorPos, isUnindent) {
    var str = text || "";
    var line = getLineInfo(str, cursorPos);
    var lineText = line.text;

    if (isUnindent) {
        if (lineText.startsWith("  ")) {
            return {
                ops: [{ type: "remove", start: line.start, end: line.start + 2 }],
                newCursor: Math.max(line.start, cursorPos - 2)
            };
        } else if (lineText.startsWith(" ") || lineText.startsWith("\t")) {
            return {
                ops: [{ type: "remove", start: line.start, end: line.start + 1 }],
                newCursor: Math.max(line.start, cursorPos - 1)
            };
        }
        return null;
    } else {
        return {
            ops: [{ type: "insert", pos: line.start, text: "  " }],
            newCursor: cursorPos + 2
        };
    }
}

/**
 * Alterna el estado de un checkbox en la línea actual (- [ ] <-> - [x]).
 */
function getToggleCheckboxOps(text, cursorPos) {
    var str = text || "";
    var line = getLineInfo(str, cursorPos);
    var match = line.text.match(/^(\s*-\s*\[)([ xX])(\]\s*)/);
    if (!match) return null;

    var prefixLen = match[1].length;
    var boxCharPos = line.start + prefixLen;
    var currentChar = match[2];
    var newChar = (currentChar === " ") ? "x" : " ";

    return {
        ops: [
            { type: "remove", start: boxCharPos, end: boxCharPos + 1 },
            { type: "insert", pos: boxCharPos, text: newChar }
        ],
        newCursor: cursorPos
    };
}

function escapeRegex(str) {
    return str.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}
