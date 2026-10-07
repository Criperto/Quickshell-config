// NoteEditorModal.qml — Vista y editor integrado de notas (estilo normal, sin división, sin oscurecer fondo)
import "."
import quickshell 1.0
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "MarkdownParser.js" as MD

Item {
    id: root

    property var noteData: null
    property string loadedSlug: ""
    property bool isPinned: false
    property bool dirty: false
    property bool isLoading: false
    property bool isSaving: false
    property bool isExpanded: true

    signal closeRequested()
    signal saveRequested(var data, var callback)
    signal deleteRequested(string slug)
    signal pasteImageRequested(string slug, var callback)

    // ── Normalización bidireccional de Markdown (preserva <u> y <s> simultáneos) ──
    function normalizeForQt(md) {
        if (!md || typeof md !== "string") return "";
        var s = md;
        // 1. Tachado: Qt requiere <s> para renderizar visualmente con text-decoration: line-through
        s = s.replace(/~~(.*?)~~/g, "<s>$1</s>");
        // 2. Subrayado: Si Qt exportó _word_ como subrayado, asegurar que pase como <u>word</u>
        s = s.replace(/(?<!\w)_([^_]+)_(?!\w)/g, "<u>$1</u>");
        return s;
    }

    function normalizeForDisk(md) {
        if (!md || typeof md !== "string") return "";
        var s = md;
        // 1. Convertir _word_ de Qt a <u>word</u> para Markdown estándar (elimina ambigüedad con cursiva)
        s = s.replace(/(?<!\w)_([^_]+)_(?!\w)/g, "<u>$1</u>");
        // 2. Convertir <s>word</s> de vuelta a ~~word~~ para compatibilidad con CommonMark estándar
        s = s.replace(/<s>(.*?)<\/s>/g, "~~$1~~");
        // 3. Limpiar barras espurias que Qt pudiera haber escapado en listas/encabezados
        s = s.replace(/^(\s*)\\([*#>-])/gm, "$1$2");
        s = s.replace(/^(\s*)\\(\d+\.)/gm, "$1$2");
        s = s.replace(/^(\s*)\\+--/gm, "$1-");
        return s;
    }

    // ── Sanitización de Markdown entrante y saliente ─────────────────────────
    function sanitizeIncomingBody(body) {
        if (!body || typeof body !== "string") return "";
        var lines = body.split("\n");
        var cleaned = [];
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i];
            // 1. Remover backticks que envuelven accidentalmente toda una línea que contiene viñetas o listas
            var backtickMatch = l.match(/^`\s*(\\*)([*#>-].*?)`$/);
            if (backtickMatch) {
                l = backtickMatch[2];
            } else {
                var fullBacktick = l.match(/^`\s*(.*?)\s*`$/);
                if (fullBacktick && (fullBacktick[1].indexOf("\\") !== -1 || fullBacktick[1].match(/^[*#>-]/))) {
                    l = fullBacktick[1];
                }
            }
            // 2. Des-escapar barras acumuladas antes de disparadores de Markdown
            l = l.replace(/\\+([*#>-])/g, "$1");
            l = l.replace(/\\+--/g, "-");
            l = l.replace(/\\+\[/g, "[");
            l = l.replace(/^(\s*)\\([*#>-])/g, "$1$2");
            l = l.replace(/^(\s*)\\(\d+\.)/g, "$1$2");
            cleaned.push(l);
        }
        return normalizeForQt(cleaned.join("\n"));
    }

    function cleanBodyToPersist(text) {
        return normalizeForDisk(text);
    }

    // ── Guardado desacoplado en segundo plano (NotesService) ──────────────
    function markDirty() {
        if (root.isLoading || !root.loadedSlug) return;
        root.dirty = true;
        var newTitle = titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título");
        var bodyText = cleanBodyToPersist(contentEditor.text);
        var currentData = {
            title: newTitle,
            subtitle: "",
            content: bodyText,
            body: bodyText,
            pinned: root.isPinned
        };
        NotesService.queueSave(root.loadedSlug, currentData);
    }

    Component.onDestruction: {
        if (root.dirty && root.loadedSlug) {
            root.performSave();
        } else {
            NotesService.flushPendingSave();
        }
    }

    onVisibleChanged: {
        if (!visible && root.dirty && root.loadedSlug) {
            root.performSave();
        }
    }

    // ── Sincronización al cambiar la nota activa ───────────────────────────
    onNoteDataChanged: {
        if (!root.noteData) {
            if (root.dirty && root.loadedSlug) {
                root.performSave();
            }
            root.loadedSlug = "";
            return;
        }

        var incomingSlug = root.noteData.slug || root.noteData.id || "";

        // Si teníamos cambios sin guardar de una nota anterior, persistirlos antes de cambiar
        if (root.dirty && root.loadedSlug && root.loadedSlug !== incomingSlug) {
            console.log("[NoteEditorModal] Persistiendo nota previa antes de abrir nueva:", root.loadedSlug);
            root.performSave();
        }

        // Solo recargar si es una nota distinta que se abre
        if (root.loadedSlug !== incomingSlug) {
            console.log("[NoteEditorModal] Abriendo nueva nota:", incomingSlug, "Título:", root.noteData.title);
            root.loadedSlug = incomingSlug;
            root.isLoading = true;

            titleInput.text = root.noteData.title || "";

            var cleanBody = sanitizeIncomingBody(MD.getCleanBody(root.noteData));
            contentEditor.text = cleanBody;

            root.isPinned = !!root.noteData.pinned;
            root.dirty = false;
            root.isLoading = false;

            contentEditor.forceActiveFocus();
            contentEditor.cursorPosition = contentEditor.text.length;
        } else if (!root.dirty && !contentEditor.activeFocus && !titleInput.activeFocus) {
            // Misma nota pero vino una actualización externa y el usuario no está escribiendo
            console.log("[NoteEditorModal] Sincronización pasiva de nota:", incomingSlug);
            root.isLoading = true;
            titleInput.text = root.noteData.title || "";
            contentEditor.text = sanitizeIncomingBody(MD.getCleanBody(root.noteData));
            root.isPinned = !!root.noteData.pinned;
            root.isLoading = false;
        }
    }

    function performSave(callback) {
        if (!root.loadedSlug) {
            if (typeof callback === "function") callback();
            return;
        }
        root.isSaving = true;

        var newTitle = titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título");
        var bodyText = cleanBodyToPersist(contentEditor.text);
        var currentData = {
            title: newTitle,
            subtitle: "",
            content: bodyText,
            body: bodyText,
            pinned: root.isPinned
        };

        console.log("[NoteEditorModal - performSave] Forzando persistencia directa a disco para:", root.loadedSlug);
        NotesService.queueSave(root.loadedSlug, currentData);
        NotesService.flushPendingSave();

        var newSlug = MD.slugify(newTitle);
        if (newSlug && newSlug.length > 0) {
            root.loadedSlug = newSlug;
        }

        root.dirty = false;
        root.isSaving = false;
        if (typeof callback === "function") callback();
    }

    function requestClose() {
        console.log("[NoteEditorModal - requestClose] Solicitado cierre, dirty:", root.dirty);
        if (root.dirty) {
            root.performSave();
        } else {
            NotesService.flushPendingSave();
        }
        root.closeRequested();
    }

    // ── Mapeo de texto visual (QTextDocument) al texto fuente Markdown ────
    function mapVtToMd(vt, md, vt_offset) {
        var vt_i = 0, md_i = 0;
        while (vt_i < vt_offset && md_i < md.length && vt_i < vt.length) {
            if (vt[vt_i] === md[md_i]) {
                vt_i++; md_i++;
            } else if ((vt[vt_i] === "\n" || vt[vt_i] === "\r") && (md[md_i] === "\n" || md[md_i] === "\r")) {
                vt_i++;
                while (md_i < md.length && (md[md_i] === "\n" || md[md_i] === "\r")) md_i++;
            } else {
                md_i++;
            }
        }
        if (vt_offset < vt.length) {
            while (md_i < md.length && md[md_i] !== vt[vt_offset]) md_i++;
        }
        return md_i;
    }

    // ── Detección y toggle de formato inline con soporte para combinaciones ──
    //
    // En vez de inspeccionar el markdown fuente en la posición mapeada del cursor
    // (que falla con `***` bold+italic), buscamos el texto seleccionado directamente
    // en el markdown y analizamos cuáles marcadores lo rodean, manejando así
    // todas las combinaciones: ***text***, ~~**text**~~, ~~***text***~~, etc.

    // Retorna { before, after } — los marcadores que rodean `sel` en `md`
    // buscando cerca de `mdHint`. Ej: "~~**hola**~~" → { before:"~~**", after:"**~~" }
    function _getWrappingMarkers(md, sel, mdHint) {
        var searchFrom = Math.max(0, mdHint - 25);
        var chunk = md.substring(searchFrom, Math.min(md.length, mdHint + sel.length + 30));
        var localIdx = chunk.indexOf(sel);
        if (localIdx === -1) return null;
        var mdSelStart = searchFrom + localIdx;
        var mdSelEnd   = mdSelStart + sel.length;

        var beforeChunk = md.substring(Math.max(0, mdSelStart - 20), mdSelStart);
        var afterChunk  = md.substring(mdSelEnd, Math.min(md.length, mdSelEnd + 20));

        return { before: beforeChunk, after: afterChunk, mdSelStart: mdSelStart };
    }

    // Detecta si la selección actual tiene el formato `prefix` activo.
    // Funciona con formatos combinados (***text***, ~~**text**~~, <u>text</u>, etc.)
    function isFormatActive(prefix) {
        if (contentEditor.selectionStart === contentEditor.selectionEnd) return false;
        var sel = contentEditor.selectedText;
        if (!sel) return false;
        var vt = contentEditor.getText(0, contentEditor.length);
        var md = normalizeForQt(contentEditor.text);
        var mdHint = mapVtToMd(vt, md, contentEditor.selectionStart);
        var wrap = _getWrappingMarkers(md, sel, mdHint);
        if (!wrap) return false;
        var b = wrap.before;
        var a = wrap.after;

        if (prefix === "**") {
            return b.indexOf("**") !== -1;
        } else if (prefix === "*") {
            // Italic: contar asteriscos — impar significa italic está activo (1 o 3)
            var stars = 0;
            for (var k = 0; k < b.length; k++) { if (b[k] === "*") stars++; }
            return (stars % 2) === 1;
        } else if (prefix === "~~" || prefix === "<s>") {
            return b.indexOf("~~") !== -1 || b.indexOf("<s>") !== -1 || b.indexOf("<del>") !== -1;
        } else if (prefix === "<u>") {
            return b.indexOf("<u>") !== -1 || b.indexOf("<ins>") !== -1;
        } else if (prefix === "`") {
            return b.indexOf("`") !== -1;
        }
        return false;
    }

    readonly property bool isBoldActive: contentEditor.selectionStart !== contentEditor.selectionEnd && isFormatActive("**")
    readonly property bool isItalicActive: contentEditor.selectionStart !== contentEditor.selectionEnd && isFormatActive("*")
    readonly property bool isUnderlineActive: contentEditor.selectionStart !== contentEditor.selectionEnd && isFormatActive("<u>")
    readonly property bool isStrikeActive: contentEditor.selectionStart !== contentEditor.selectionEnd && isFormatActive("~~")
    readonly property bool isCodeActive: contentEditor.selectionStart !== contentEditor.selectionEnd && isFormatActive("`")

    // ── Alternar formato inline — soporta combinaciones ───────────────────
    // Agrega o quita SOLO el marcador solicitado, preservando los otros.
    // Ej: `***texto***` + toggle Bold → `*texto*`  (queda italic)
    //     `*texto*`     + toggle Bold → `***texto***` (bold + italic)
    function toggleInlineFormat(prefix, suffix) {
        if (contentEditor.selectionStart === contentEditor.selectionEnd) return;
        var sel = contentEditor.selectedText;
        if (!sel) return;

        var vt      = contentEditor.getText(0, contentEditor.length);
        var rawMd   = contentEditor.text;
        var md      = normalizeForQt(rawMd);
        var vtStart = contentEditor.selectionStart;
        var vtEnd   = contentEditor.selectionEnd;
        var mdHint  = mapVtToMd(vt, md, vtStart);
        var wrap    = _getWrappingMarkers(md, sel, mdHint);

        if (!wrap) {
            // Fallback: insert/remove simple sin markers existentes
            var p = prefix;
            var s = suffix;
            if (prefix === "~~") { p = "<s>"; s = "</s>"; }
            contentEditor.remove(vtStart, vtEnd);
            contentEditor.insert(vtStart, p + sel + s);
            contentEditor.select(vtStart, vtStart + sel.length);
            contentEditor.forceActiveFocus();
            return;
        }

        var active     = isFormatActive(prefix);
        var mdSelStart = wrap.mdSelStart;
        var mdSelEnd   = mdSelStart + sel.length;
        var beforeStr  = md.substring(0, mdSelStart);
        var afterStr   = md.substring(mdSelEnd);

        if (active) {
            // Quitar solo el marcador de este formato
            var targetPrefix = prefix;
            var targetSuffix = suffix;
            if (prefix === "~~" || prefix === "<s>") {
                if (beforeStr.indexOf("<s>") !== -1) { targetPrefix = "<s>"; targetSuffix = "</s>"; }
                else if (beforeStr.indexOf("~~") !== -1) { targetPrefix = "~~"; targetSuffix = "~~"; }
            }
            var pIdx = beforeStr.lastIndexOf(targetPrefix);
            if (pIdx !== -1) {
                beforeStr = beforeStr.substring(0, pIdx) + beforeStr.substring(pIdx + targetPrefix.length);
            }
            var sIdx = afterStr.indexOf(targetSuffix);
            if (sIdx !== -1) {
                afterStr = afterStr.substring(0, sIdx) + afterStr.substring(sIdx + targetSuffix.length);
            }
            contentEditor.text = normalizeForQt(beforeStr + sel + afterStr);
        } else {
            // Añadir al exterior
            // Para tachado, usar <s>sel</s> para que Qt lo renderice visualmente
            var applyPrefix = prefix;
            var applySuffix = suffix;
            if (prefix === "~~") {
                applyPrefix = "<s>";
                applySuffix = "</s>";
            }
            contentEditor.text = normalizeForQt(beforeStr + applyPrefix + sel + applySuffix + afterStr);
        }

        // Reposicionar selección visual (vtStart no cambia porque sel no cambia)
        contentEditor.select(vtStart, vtStart + sel.length);
        contentEditor.forceActiveFocus();
    }

    // ── Inserción de snippets (sin placeholders ficticios si no hay selección) ─
    function insertSnippet(prefix, suffix) {
        var start = contentEditor.selectionStart;
        var end = contentEditor.selectionEnd;

        if (start !== end) {
            var selected = contentEditor.selectedText;
            var replacement = prefix + selected + suffix;
            contentEditor.remove(start, end);
            contentEditor.insert(start, replacement);
            contentEditor.select(start + prefix.length, start + prefix.length + selected.length);
        } else {
            // Si no hay selección, insertar únicamente la sintaxis (ej. checkbox o bloque)
            var insertStr = prefix + suffix;
            if (insertStr.length > 0) {
                contentEditor.insert(start, insertStr);
                contentEditor.cursorPosition = start + prefix.length;
            }
        }
        contentEditor.forceActiveFocus();
    }

    // ── Inserción / alternancia de prefijos de bloque (H1, H2, H3, Viñetas, Citas, etc.) ──
    function insertLinePrefix(prefix) {
        var sep = String.fromCharCode(0x2029);
        var vt = contentEditor.getText(0, contentEditor.length);
        var pos = contentEditor.cursorPosition;

        var vStart = vt.lastIndexOf(sep, pos - 1);
        vStart = (vStart === -1) ? 0 : vStart + 1;
        var vEnd = vt.indexOf(sep, pos);
        if (vEnd === -1) vEnd = vt.length;

        var lineText = vt.substring(vStart, vEnd).trim();
        var md = contentEditor.text;

        if (lineText.length === 0) {
            contentEditor.insert(pos, prefix.trim() + " \u200B");
            contentEditor.forceActiveFocus();
            return;
        }

        var idx = md.indexOf(lineText);
        if (idx !== -1) {
            var rawLineStart = md.lastIndexOf("\n", idx - 1);
            rawLineStart = (rawLineStart === -1) ? 0 : rawLineStart + 1;
            var rawLineEnd = md.indexOf("\n", idx);
            if (rawLineEnd === -1) rawLineEnd = md.length;

            var rawLine = md.substring(rawLineStart, rawLineEnd);
            var prefixRegex = /^(#{1,6}\s+|-\s*\[[ x]\]\s+|[-*+]\s+|\d+\.\s+|>+\s*)/;
            var match = rawLine.match(prefixRegex);
            var newRawLine = rawLine;

            if (match) {
                var curP = match[0];
                if (curP.trim() === prefix.trim()) {
                    newRawLine = rawLine.substring(curP.length);
                } else {
                    newRawLine = prefix + rawLine.substring(curP.length);
                }
            } else {
                newRawLine = prefix + rawLine;
            }

            var newMd = md.substring(0, rawLineStart) + newRawLine + md.substring(rawLineEnd);
            contentEditor.text = newMd;
            contentEditor.cursorPosition = Math.min(pos + prefix.length, contentEditor.length);
        } else {
            contentEditor.insert(vStart, prefix);
        }
        contentEditor.forceActiveFocus();
    }

    // ── Autoformato dinámico al escribir (WYSIWYG: Espacio y caracteres) ──────
    function _handleSmartSpace(event) {
        var sep = String.fromCharCode(0x2029);
        var vt = contentEditor.getText(0, contentEditor.length);
        var pos = contentEditor.cursorPosition;
        var vStart = vt.lastIndexOf(sep, pos - 1);
        vStart = (vStart === -1) ? 0 : vStart + 1;
        var lineBefore = vt.substring(vStart, pos);

        // 1. Encabezados: #, ##, ###, ####, #####, ###### + Espacio
        var hMatch = lineBefore.match(/^(#{1,6})$/);
        if (hMatch) {
            event.accepted = true;
            contentEditor.remove(vStart, pos);
            root.insertLinePrefix(hMatch[1] + " ");
            return true;
        }

        // 2. Viñetas: * o - o + + Espacio -> convertir a viñeta '* ' (Google Docs style)
        if (lineBefore === "*" || lineBefore === "-" || lineBefore === "+") {
            event.accepted = true;
            contentEditor.remove(vStart, pos);
            root.insertLinePrefix("* ");
            return true;
        }

        // 3. Listas numeradas: 1. o \d+\. + Espacio
        var numMatch = lineBefore.match(/^(\d+)\.$/);
        if (numMatch) {
            event.accepted = true;
            contentEditor.remove(vStart, pos);
            root.insertLinePrefix(numMatch[1] + ". ");
            return true;
        }

        // 4. Checklists: [] o - [] o - [ ] + Espacio
        if (lineBefore === "[]" || lineBefore === "- []" || lineBefore === "- [ ]") {
            event.accepted = true;
            contentEditor.remove(vStart, pos);
            root.insertLinePrefix("- [ ] ");
            return true;
        }

        // 5. Cita: > o >> + Espacio
        if (lineBefore === ">" || lineBefore === ">>") {
            event.accepted = true;
            contentEditor.remove(vStart, pos);
            root.insertLinePrefix("> ");
            return true;
        }

        return false;
    }

    function _handleSmartTyping(event) {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return false;

        // Soporte Google Docs: Backspace en ítem de lista vacío elimina el viñetado
        if (event.key === Qt.Key_Backspace) {
            var sepBs = String.fromCharCode(0x2029);
            var vtBs = contentEditor.getText(0, contentEditor.length);
            var posBs = contentEditor.cursorPosition;
            var vStartBs = vtBs.lastIndexOf(sepBs, posBs - 1);
            vStartBs = (vStartBs === -1) ? 0 : vStartBs + 1;
            var vEndBs = vtBs.indexOf(sepBs, posBs);
            if (vEndBs === -1) vEndBs = vtBs.length;
            var lineBeforeBs = vtBs.substring(vStartBs, posBs);

            function isBlank(str) { return !str || str.replace(/[\s\u200B\uFEFF]/g, "") === ""; }

            var listMatchBs = lineBeforeBs.match(/^(\s*[-*+]\s*|\s*\d+\.\s*|\s*-\s*\[[ x]\]\s*|\s*>+\s*)(.*)$/);
            if (listMatchBs && isBlank(listMatchBs[2])) {
                event.accepted = true;
                contentEditor.remove(vStartBs, vEndBs);
                return true;
            }
            return false;
        }

        if (event.key === Qt.Key_Delete || event.key === Qt.Key_Escape ||
            event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Up || event.key === Qt.Key_Down ||
            event.key === Qt.Key_Shift || event.key === Qt.Key_Control || event.key === Qt.Key_Alt) {
            return false;
        }

        if (event.key === Qt.Key_Space) {
            return _handleSmartSpace(event);
        }

        var sep = String.fromCharCode(0x2029);
        var vt = contentEditor.getText(0, contentEditor.length);
        var pos = contentEditor.cursorPosition;
        var vStart = vt.lastIndexOf(sep, pos - 1);
        vStart = (vStart === -1) ? 0 : vStart + 1;
        var lineBefore = vt.substring(vStart, pos);

        // Si la línea tiene únicamente hashes (#{1,6}) y se escribe un caracter que no es '#'
        var hMatch = lineBefore.match(/^(#{1,6})$/);
        if (hMatch && event.key !== Qt.Key_NumberSign && event.text !== "#") {
            contentEditor.remove(vStart, pos);
            root.insertLinePrefix(hMatch[1] + " ");
            return false;
        }

        // Si la línea tiene únicamente '*' o '-' y se escribe un caracter que no es '*' ni '-'
        if ((lineBefore === "*" || lineBefore === "-") && event.key !== Qt.Key_Asterisk && event.text !== "*" && event.key !== Qt.Key_Minus && event.text !== "-") {
            contentEditor.remove(vStart, pos);
            root.insertLinePrefix("* ");
            return false;
        }

        return false;
    }

    // ── insertTable ───────────────────────────────────────────────────────────
    function insertTable() {
        var tpl = "\n| Columna 1 | Columna 2 | Columna 3 |\n| --- | --- | --- |\n|  |  |  |\n";
        contentEditor.insert(contentEditor.cursorPosition, tpl);
        contentEditor.forceActiveFocus();
    }

    // ── insertLink ────────────────────────────────────────────────────────────
    function insertLink() {
        var sel = contentEditor.selectedText;
        if (sel) {
            var s = contentEditor.selectionStart;
            var e = contentEditor.selectionEnd;
            contentEditor.remove(s, e);
            contentEditor.insert(s, "[" + sel + "](url)");
        } else {
            contentEditor.insert(contentEditor.cursorPosition, "[texto](url)");
        }
        contentEditor.forceActiveFocus();
    }

    // ── _openImagePicker ──────────────────────────────────────────────────────
    function _openImagePicker() {
        imagePickerProc.startDetached();
    }

    // ── _insertImageTag ───────────────────────────────────────────────────────
    function _insertImageTag(src, alt) {
        var tag = "![" + alt + "](" + src + ")";
        contentEditor.insert(contentEditor.cursorPosition, "\n" + tag + "\n");
        contentEditor.forceActiveFocus();
    }

    // ── Smart Enter: continuación automática de listas y salida con doble enter (Google Docs style) ─
    function _handleSmartEnter() {
        var sep = String.fromCharCode(0x2029);
        var vt = contentEditor.getText(0, contentEditor.length);
        var pos = contentEditor.cursorPosition;

        var vStart = vt.lastIndexOf(sep, pos - 1);
        vStart = (vStart === -1) ? 0 : vStart + 1;
        var vEnd = vt.indexOf(sep, pos);
        if (vEnd === -1) vEnd = vt.length;

        var lineBeforeCursor = vt.substring(vStart, pos);
        var lineAfterCursor = vt.substring(pos, vEnd);

        if (lineAfterCursor.trim() !== "") return false;

        function isEmptyText(str) {
            if (!str) return true;
            return str.replace(/[\s\u200B\uFEFF]/g, "") === "";
        }

        // 0. Si la línea actual empieza con encabezado Markdown no formateado
        var headingLineMatch = lineBeforeCursor.match(/^(\s*)(#{1,6})\s+(.*)$/);
        if (headingLineMatch) {
            root.insertLinePrefix(headingLineMatch[2] + " ");
            contentEditor.insert(contentEditor.cursorPosition, "\n");
            return true;
        }

        // 1. Checklist
        var checkMatch = lineBeforeCursor.match(/^(\s*-\s*\[[ x]\]\s*)(.*)$/);
        if (checkMatch) {
            if (isEmptyText(checkMatch[2])) {
                contentEditor.remove(vStart, vEnd);
                return true;
            } else {
                contentEditor.insert(pos, "\n- [ ] ");
                contentEditor.cursorPosition = pos + 7;
                return true;
            }
        }

        // 2. Viñetas (Google Docs: continuas con '* ' y salir si está vacío)
        var bulletMatch = lineBeforeCursor.match(/^(\s*[-*+]\s*)(.*)$/);
        if (bulletMatch) {
            if (isEmptyText(bulletMatch[2])) {
                contentEditor.remove(vStart, vEnd);
                return true;
            } else {
                contentEditor.insert(pos, "\n* ");
                contentEditor.cursorPosition = pos + 3;
                return true;
            }
        }

        // 3. Numeradas
        var numMatch = lineBeforeCursor.match(/^(\s*)(\d+)\.\s*(.*)$/);
        if (numMatch) {
            if (isEmptyText(numMatch[3])) {
                contentEditor.remove(vStart, vEnd);
                return true;
            } else {
                var nextNum = parseInt(numMatch[2]) + 1;
                var nextPrefix = "\n" + numMatch[1] + nextNum + ". ";
                contentEditor.insert(pos, nextPrefix);
                contentEditor.cursorPosition = pos + nextPrefix.length;
                return true;
            }
        }

        // 4. Cita
        var quoteMatch = lineBeforeCursor.match(/^(\s*>+\s*)(.*)$/);
        if (quoteMatch) {
            if (isEmptyText(quoteMatch[2])) {
                contentEditor.remove(vStart, vEnd);
                return true;
            } else {
                contentEditor.insert(pos, "\n" + quoteMatch[1]);
                contentEditor.cursorPosition = pos + 1 + quoteMatch[1].length;
                return true;
            }
        }

        // 5. Salida de bloque de lista nativo si la línea visual está completamente vacía
        if (isEmptyText(lineBeforeCursor)) {
            var rawMd = contentEditor.text;
            var mdHint = mapVtToMd(vt, rawMd, vStart);
            var mdStart = rawMd.lastIndexOf("\n", mdHint - 1);
            mdStart = (mdStart === -1) ? 0 : mdStart + 1;
            var mdEnd = rawMd.indexOf("\n", mdHint);
            if (mdEnd === -1) mdEnd = rawMd.length;
            var mdLine = rawMd.substring(mdStart, mdEnd).trim();
            if (mdLine.match(/^([-*+]|\d+\.|>)\s*$/)) {
                var newMd = rawMd.substring(0, mdStart) + rawMd.substring(mdEnd);
                contentEditor.text = normalizeForQt(newMd);
                contentEditor.cursorPosition = Math.min(vStart, contentEditor.length);
                return true;
            }
        }

        return false;
    }

    // Atajos de teclado en el editor
    Keys.onPressed: (event) => {
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_K) {
            root.insertLink();
            event.accepted = true;
            return;
        }
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_U) {
            root.toggleInlineFormat("<u>", "</u>");
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Escape) {
            event.accepted = true;
            root.requestClose();
        } else if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) {
            event.accepted = true;
            root.performSave();
        } else if (event.key === Qt.Key_B && (event.modifiers & Qt.ControlModifier)) {
            event.accepted = true;
            root.toggleInlineFormat("**", "**");
        } else if (event.key === Qt.Key_I && (event.modifiers & Qt.ControlModifier)) {
            event.accepted = true;
            root.toggleInlineFormat("*", "*");
        }
    }

    // ── Contenedor principal de la nota: transparencia nativa de la ventana ──
    Item {
        id: modalContainer
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            // ── Barra superior (Volver, Título, Subtítulo, Fijar, Borrar, Guardado) ──
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                // Botón volver / cerrar
                Rectangle {
                    width: 34
                    height: 34
                    radius: 10
                    color: backBtnMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                    opacity: root.isExpanded ? 1.0 : 0.0
                    visible: opacity > 0.0

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 140 }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: backBtnMa.containsMouse ? Theme.text : Theme.muted
                            Behavior on colorizationColor {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 140 }
                            }
                        }
                    }

                    MouseArea {
                        id: backBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            console.log("[NoteEditorModal] Clic en botón cerrar");
                            root.requestClose();
                        }
                    }
                }

                // Título y subtítulo directamente editables
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    TextInput {
                        id: titleInput
                        Layout.fillWidth: true
                        color: Theme.text
                        font.family: Theme.fontFamilyDisplay
                        font.pixelSize: Theme.fontSizeTitleLarge
                        font.bold: true
                        selectByMouse: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                        selectedTextColor: Theme.text
                        cursorDelegate: Component {
                            Rectangle {
                                visible: parent.cursorVisible && parent.activeFocus
                                width: 2.5
                                radius: 1.25
                                color: Theme.accent
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("notes.editor.title_placeholder", "Título de la nota...")
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.3)
                            font: parent.font
                            visible: !parent.text && !parent.activeFocus
                        }

                        onTextChanged: {
                            if (!root.isLoading && root.loadedSlug !== "") {
                                console.log("[NoteEditorModal - title] Título modificado:", text);
                                root.markDirty();
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    titleInput.forceActiveFocus();
                                    editorContextMenu.open(parent);
                                }
                            }
                        }
                    }

                    // Nombre de archivo .md real en lugar de subtítulo editable redundante
                    Text {
                        id: fileNameLabel
                        Layout.fillWidth: true
                        text: {
                            var slug = root.loadedSlug || (root.noteData ? (root.noteData.slug || root.noteData.id) : "");
                            return slug ? (slug + ".md") : "";
                        }
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption
                        elide: Text.ElideRight
                        opacity: root.isExpanded ? 0.75 : 0.0
                        visible: opacity > 0.0 && text.length > 0

                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }
                    }
                }

                // Botón Fijar
                Rectangle {
                    width: 34
                    height: 34
                    radius: 10
                    opacity: root.isExpanded ? 1.0 : 0.0
                    visible: opacity > 0.0
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    color: root.isPinned
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        : (pinBtnMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 140 }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: Theme.iconsPath + "push-pin.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.isPinned
                                ? Theme.accent
                                : (pinBtnMa.containsMouse ? Theme.accent : Theme.muted)
                            Behavior on colorizationColor {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 140 }
                            }
                        }
                    }

                    MouseArea {
                        id: pinBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.isPinned = !root.isPinned;
                            console.log("[NoteEditorModal - pin] Alternado pin en nota, fijada:", root.isPinned);
                            root.performSave();
                        }
                    }
                }

                // Botón Borrar
                Rectangle {
                    width: 34
                    height: 34
                    radius: 10
                    opacity: root.isExpanded ? 1.0 : 0.0
                    visible: opacity > 0.0
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    color: delBtnMa.containsMouse ? Qt.rgba(1, 0.2, 0.2, 0.22) : "transparent"

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 140 }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: Theme.iconsPath + "delete.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: delBtnMa.containsMouse ? "#ff5555" : Theme.muted
                            Behavior on colorizationColor {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 140 }
                            }
                        }
                    }

                    MouseArea {
                        id: delBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var slugToDelete = root.loadedSlug || (root.noteData ? (root.noteData.slug || root.noteData.id) : "");
                            console.log("[NoteEditorModal - delete] Clic en borrar nota, cancelando auto-save y borrando:", slugToDelete);
                            if (NotesService._pendingSlug === slugToDelete) {
                                NotesService._pendingSave = null;
                                NotesService._pendingSlug = "";
                            }
                            root.dirty = false;
                            root.deleteRequested(slugToDelete);
                        }
                    }
                }

                // Indicador de estado de guardado
                Rectangle {
                    height: 30
                    radius: 15
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                    Layout.preferredWidth: saveStatusRow.implicitWidth + 20
                    opacity: root.isExpanded ? 1.0 : 0.0
                    visible: opacity > 0.0
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        id: saveStatusRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            color: root.dirty ? Theme.warning : Theme.success
                        }

                        Text {
                            text: root.dirty
                                ? I18n.t("notes.editor.saving", "Editando...")
                                : I18n.t("notes.editor.saved", "Guardado")
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeCaption
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.performSave()
                    }
                }
            }

            // ── Barra de herramientas de formato Markdown ─────────────────
            Rectangle {
                Layout.fillWidth: true
                height: 42
                radius: 10
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
                opacity: root.isExpanded ? 1.0 : 0.0
                visible: opacity > 0.0

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                Flickable {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    contentWidth: toolbarRow.implicitWidth
                    clip: true
                    flickableDirection: Flickable.HorizontalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentWidth > width

                    RowLayout {
                        id: toolbarRow
                        height: parent.height
                        spacing: 2

                        // 1. Bold
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: root.isBoldActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28) : (bMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "format-bold.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: root.isBoldActive ? Theme.accent : (bMa.containsMouse ? Theme.accent : Theme.text) } }
                            EditorToolTip { label: "Negrita"; shortcut: "Ctrl+B"; show: bMa.containsMouse }
                            MouseArea { id: bMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleInlineFormat("**", "**") }
                        }
                        // 2. Italic
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: root.isItalicActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28) : (iMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "format-italic.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: root.isItalicActive ? Theme.accent : (iMa.containsMouse ? Theme.accent : Theme.text) } }
                            EditorToolTip { label: "Cursiva"; shortcut: "Ctrl+I"; show: iMa.containsMouse }
                            MouseArea { id: iMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleInlineFormat("*", "*") }
                        }
                        // 3. Underline (Subrayado)
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: root.isUnderlineActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28) : (uMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text {
                                anchors.centerIn: parent
                                text: "U"
                                font.underline: true
                                font.bold: true
                                font.pixelSize: 13
                                font.family: Theme.fontFamily
                                color: root.isUnderlineActive ? Theme.accent : (uMa.containsMouse ? Theme.accent : Theme.text)
                            }
                            EditorToolTip { label: "Subrayado"; shortcut: "Ctrl+U"; show: uMa.containsMouse }
                            MouseArea { id: uMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleInlineFormat("<u>", "</u>") }
                        }
                        // 4. Strike (Tachado)
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: root.isStrikeActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28) : (sMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "format-strikethrough.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: root.isStrikeActive ? Theme.accent : (sMa.containsMouse ? Theme.accent : Theme.text) } }
                            EditorToolTip { label: "Tachado"; shortcut: ""; show: sMa.containsMouse }
                            MouseArea { id: sMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleInlineFormat("~~", "~~") }
                        }
                        // 5. Code inline
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: root.isCodeActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28) : (cMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "code.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: root.isCodeActive ? Theme.accent : (cMa.containsMouse ? Theme.accent : Theme.text) } }
                            EditorToolTip { label: "Código inline"; shortcut: "Ctrl+`"; show: cMa.containsMouse }
                            MouseArea { id: cMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleInlineFormat("`", "`") }
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 5. H1
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: h1Ma.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text { anchors.centerIn: parent; text: "H1"; font.bold: true; color: h1Ma.containsMouse ? Theme.accent : Theme.text; font.pixelSize: 13 }
                            EditorToolTip { label: "Encabezado 1"; shortcut: ""; show: h1Ma.containsMouse }
                            MouseArea { id: h1Ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertLinePrefix("# ") }
                        }
                        // 6. H2
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: h2Ma.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text { anchors.centerIn: parent; text: "H2"; font.bold: true; color: h2Ma.containsMouse ? Theme.accent : Theme.text; font.pixelSize: 13 }
                            EditorToolTip { label: "Encabezado 2"; shortcut: ""; show: h2Ma.containsMouse }
                            MouseArea { id: h2Ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertLinePrefix("## ") }
                        }
                        // 7. H3
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: h3Ma.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text { anchors.centerIn: parent; text: "H3"; font.bold: true; color: h3Ma.containsMouse ? Theme.accent : Theme.text; font.pixelSize: 13 }
                            EditorToolTip { label: "Encabezado 3"; shortcut: ""; show: h3Ma.containsMouse }
                            MouseArea { id: h3Ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertLinePrefix("### ") }
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 8. Bullet list
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: blMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text { anchors.centerIn: parent; text: "•"; font.bold: true; color: blMa.containsMouse ? Theme.accent : Theme.text; font.pixelSize: 16 }
                            EditorToolTip { label: "Lista de viñetas"; shortcut: ""; show: blMa.containsMouse }
                            MouseArea { id: blMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertLinePrefix("- ") }
                        }
                        // 9. Numbered list
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: nlMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text { anchors.centerIn: parent; text: "1."; font.bold: true; color: nlMa.containsMouse ? Theme.accent : Theme.text; font.pixelSize: 13 }
                            EditorToolTip { label: "Lista numerada"; shortcut: ""; show: nlMa.containsMouse }
                            MouseArea { id: nlMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertLinePrefix("1. ") }
                        }
                        // 10. Checklist
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: chkMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "checklist.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: chkMa.containsMouse ? Theme.accent : Theme.text } }
                            EditorToolTip { label: "Lista de tareas"; shortcut: ""; show: chkMa.containsMouse }
                            MouseArea { id: chkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertLinePrefix("- [ ] ") }
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 11. Blockquote
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: bqMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text { anchors.centerIn: parent; text: ">"; font.bold: true; color: bqMa.containsMouse ? Theme.accent : Theme.text; font.pixelSize: 16 }
                            EditorToolTip { label: "Cita"; shortcut: ""; show: bqMa.containsMouse }
                            MouseArea { id: bqMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertLinePrefix("> ") }
                        }
                        // 12. Code block
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: cbMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "code-blocks.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: cbMa.containsMouse ? Theme.accent : Theme.text } }
                            EditorToolTip { label: "Bloque de código"; shortcut: ""; show: cbMa.containsMouse }
                            MouseArea { id: cbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertSnippet("\n```\n", "\n```\n") }
                        }
                        // 13. Table
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: tbMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "table.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: tbMa.containsMouse ? Theme.accent : Theme.text } }
                            EditorToolTip { label: "Tabla"; shortcut: ""; show: tbMa.containsMouse }
                            MouseArea { id: tbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertTable() }
                        }
                        // 14. HR
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: hrMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "horizontal-rule.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: hrMa.containsMouse ? Theme.accent : Theme.text } }
                            EditorToolTip { label: "Línea divisoria"; shortcut: ""; show: hrMa.containsMouse }
                            MouseArea { id: hrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertSnippet("\n\n---\n\n", "") }
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 15. Image
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: imgMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "image.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: imgMa.containsMouse ? Theme.accent : Theme.text } }
                            EditorToolTip { label: "Insertar imagen"; shortcut: ""; show: imgMa.containsMouse }
                            MouseArea { id: imgMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root._openImagePicker() }
                        }
                        // 16. Link
                        Rectangle {
                            width: 30; height: 30; radius: 8
                            color: lkMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Image { anchors.centerIn: parent; width: 16; height: 16; source: Theme.iconsPath + "link.svg"; sourceSize: Qt.size(16, 16); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: lkMa.containsMouse ? Theme.accent : Theme.text } }
                            EditorToolTip { label: "Insertar enlace"; shortcut: "Ctrl+K"; show: lkMa.containsMouse }
                            MouseArea { id: lkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.insertLink() }
                        }
                    }
                }
            }

            // Línea divisoria
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                opacity: root.isExpanded ? 1.0 : 0.0
                visible: opacity > 0.0

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }

            // ── Área de edición principal (Vista normal unificada y editable) ─────
            Flickable {
                id: editFlickable
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                opacity: root.isExpanded ? 1.0 : 0.0

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }

                contentWidth: width
                contentHeight: Math.max(height, contentEditor.paintedHeight + 100)

                function ensureVisible(r) {
                    if (contentY >= r.y)
                        contentY = r.y;
                    else if (contentY + height <= r.y + r.height + 40)
                        contentY = r.y + r.height + 40 - height;
                }

                // Clic en cualquier área libre del lienzo enfoca el editor de texto
                MouseArea {
                    anchors.fill: parent
                    z: -1
                    onClicked: {
                        contentEditor.forceActiveFocus();
                        contentEditor.cursorPosition = contentEditor.text.length;
                    }
                }

                TextEdit {
                    id: contentEditor
                    width: editFlickable.width - 24
                    height: Math.max(editFlickable.height - 24, paintedHeight)
                    x: 12
                    y: 12
                    focus: true
                    textFormat: TextEdit.MarkdownText
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody + 1
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                    selectedTextColor: Theme.text
                    cursorDelegate: Component {
                        Rectangle {
                            visible: parent.cursorVisible && parent.activeFocus
                            width: 2.5
                            radius: 1.25
                            color: Theme.accent
                        }
                    }

                    Keys.onPressed: (event) => {
                        if (root._handleSmartTyping(event)) {
                            event.accepted = true;
                        }
                    }

                    Keys.onReturnPressed: (event) => {
                        if (!(event.modifiers & Qt.ShiftModifier) && root._handleSmartEnter()) {
                            event.accepted = true;
                        } else {
                            event.accepted = false;
                        }
                    }
                    Keys.onEnterPressed: (event) => {
                        if (!(event.modifiers & Qt.ShiftModifier) && root._handleSmartEnter()) {
                            event.accepted = true;
                        } else {
                            event.accepted = false;
                        }
                    }

                    onCursorRectangleChanged: editFlickable.ensureVisible(cursorRectangle)

                    onTextChanged: {
                        if (!root.isLoading && root.loadedSlug !== "") {
                            console.log("[NoteEditorModal - type] Contenido editado en nota", root.loadedSlug, "(longitud:", text.length, "caracteres)");
                            root.markDirty();
                        }
                    }

                    // Placeholder
                    Text {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        text: I18n.t("notes.editor.placeholder", "Escribe aquí tu nota...")
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.28)
                        font: parent.font
                        visible: !parent.text && !parent.activeFocus
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        propagateComposedEvents: true
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton) {
                                contentEditor.forceActiveFocus();
                                editorContextMenu.open(parent);
                            }
                        }
                    }
                }
            }
        }
    }

    // Menú contextual para el editor (Regla 9 .instrucciones.md)
    ContextMenu {
        id: editorContextMenu
    }

    // Proceso para seleccionar imagen vía xdg-desktop-portal
    Process {
        id: imagePickerProc
        command: ["python3",
                  "/home/tomas/.config/quickshell/scripts/portal-filepicker.py",
                  "--title", "Seleccionar imagen",
                  "--filter", "Imágenes:*.png:*.jpg:*.jpeg:*.webp:*.gif:*.bmp:*.svg"]

        stdout: SplitParser {
            onRead: (line) => {
                var src = line.trim();
                if (src !== "") {
                    var parts = src.split("/");
                    var filename = parts[parts.length - 1];
                    root._insertImageTag(src, filename);
                }
            }
        }
    }
}
