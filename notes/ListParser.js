.pragma library

// ListParser.js — Parser y serializador de listas y tareas Markdown
// Soporta viñetas (- * +), numeradas (1. 1)), casillas de tareas (- [ ] - [x]), y sangría anidada.

function parseList(raw) {
    if (!raw || typeof raw !== "string") return [];
    var lines = raw.split("\n");
    var items = [];

    for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        // Línea con marcador de lista de tareas o viñeta estándar
        var taskMatch = line.match(/^([ \t]*)([-*+]|\d+[.)])[ \t]*\[([ xX]?)\][ \t]*(.*)$/);
        if (taskMatch) {
            var isChecked = (taskMatch[3].toLowerCase() === "x");
            items.push({
                indent: taskMatch[1],
                marker: taskMatch[2],
                spacing: " ",
                isTask: true,
                checked: isChecked,
                text: taskMatch[4] || "",
                lineIndex: i
            });
        } else {
            var m = line.match(/^([ \t]*)([-*+]|\d+[.)])([ \t]+)(.*)$/);
            if (m) {
                items.push({
                    indent: m[1],
                    marker: m[2],
                    spacing: m[3],
                    isTask: false,
                    checked: false,
                    text: m[4] || "",
                    lineIndex: i
                });
            } else if (items.length > 0) {
                // Línea de continuación sangrada
                items[items.length - 1].text += "\n" + line;
            } else {
                // Línea sin marcador inicial (fallback)
                items.push({
                    indent: "",
                    marker: "-",
                    spacing: " ",
                    isTask: false,
                    checked: false,
                    text: line,
                    lineIndex: i
                });
            }
        }
    }

    return items;
}

function serializeList(items) {
    if (!items || !Array.isArray(items)) return "";
    var lines = [];
    for (var i = 0; i < items.length; i++) {
        var it = items[i];
        var taskStr = it.isTask ? ("[" + (it.checked ? "x" : " ") + "] ") : "";
        var sp = it.spacing || " ";
        var line = (it.indent || "") + (it.marker || "-") + sp + taskStr + (it.text || "");
        lines.push(line);
    }
    return lines.join("\n");
}

// Alterna la casilla de tarea del ítem N en el texto crudo sin alterar nada más
function toggleTask(raw, itemIndex) {
    if (!raw || typeof raw !== "string") return raw;
    var lines = raw.split("\n");
    var taskCount = 0;

    for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        var m = line.match(/^([ \t]*(?:[-*+]|\d+[.)])[ \t]+\[)([ xX])(\][ \t]+.*)$/);
        if (m) {
            if (taskCount === itemIndex) {
                var newChar = (m[2].toLowerCase() === "x") ? " " : "x";
                lines[i] = m[1] + newChar + m[3];
                return lines.join("\n");
            }
            taskCount++;
        }
    }

    return raw;
}

// Atajo de tarea al escribir dentro de un ítem de lista: "[]", "[ ]", "[x]" al inicio del texto del ítem.
// Convierte apenas se cierra el corchete (no exige espacio después), igual que el viejo "- []" en un párrafo.
// Devuelve { checked, rest } o null. 'rest' es el texto que siguió al atajo (sin el espacio opcional).
function detectTaskShorthand(text) {
    if (typeof text !== "string") return null;
    var m = text.match(/^\s*\[( |x|X)?\] ?([\s\S]*)$/);
    if (!m) return null;
    if (m[2].charAt(0) === "(") return null;          // [x](url) pegado: es un enlace, no una tarea
    return { checked: (m[1] || "").toLowerCase() === "x", rest: m[2] };
}
