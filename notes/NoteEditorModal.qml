// NoteEditorModal.qml — Vista y editor de notas basado en bloques
import "."
import quickshell 1.0
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "MarkdownParser.js" as MD
import "Inline.js" as Inline

Item {
    id: root

    property var noteData: null
    property string loadedSlug: ""
    property bool isPinned: false
    property bool dirty: false
    property bool isLoading: false
    property bool isSaving: false
    property bool isExpanded: true

    property string _originalTitle: ""
    property string _originalBody: ""
    property string _currentBody: ""
    property bool _originalPinned: false
    property bool hasConflict: false
    property string conflictContent: ""

    property bool isSourceMode: false
    property bool isFindActive: false
    property string findQuery: ""
    property int findMatchIndex: 0
    property int findTotalMatches: 0
    property var _findMatchesList: []
    property bool _matchEverNavigated: false

    signal closeRequested()
    signal saveRequested(var data, var callback)
    signal deleteRequested(string slug)
    signal pasteImageRequested(string slug, var callback)
    onPasteImageRequested: (slug, callback) => {
        NotesService.pasteImage(slug, callback);
    }

    // ── Guardado desacoplado en segundo plano (NotesService) ──────────────
    Timer {
        id: autoSaveTimer
        interval: 500 // 500ms después de escribir para respuesta ágil
        repeat: false
        onTriggered: {
            if (root.dirty && root.loadedSlug) {
                if (NotesService.debug) console.log("[NoteEditorModal] Auto-guardado de 500ms ejecutándose:", root.loadedSlug);
                root.performSave();
            }
        }
    }

    function markDirty() {
        if (root.isLoading || !root.loadedSlug) return;
        var curTitle = (typeof titleInput !== "undefined" && titleInput) ? titleInput.text.trim() : root._originalTitle;
        var curMd = root.isSourceMode ? (sourceCodeEditor ? sourceCodeEditor.text : root._currentBody) : (blockEditor ? blockEditor.getMarkdown() : root._currentBody);
        var hasChanges = (curMd !== root._originalBody || curTitle !== root._originalTitle || root.isPinned !== root._originalPinned);
        if (!hasChanges) {
            root.dirty = false;
            autoSaveTimer.stop();
            return;
        }
        root.dirty = true;
        autoSaveTimer.restart();
    }

    Component.onDestruction: {
        if (root.loadedSlug) {
            if (root.isSourceMode) {
                root._currentBody = sourceCodeEditor ? sourceCodeEditor.text : root._currentBody;
            } else {
                if (blockEditor.activeBlockBid !== -1) {
                    blockEditor.confirmActiveBlock();
                }
                root._currentBody = blockEditor.getMarkdown();
            }
            var newTitle = titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título");
            if (root.dirty || root._currentBody !== root._originalBody || newTitle !== root._originalTitle) {
                root.performSave();
            } else {
                NotesService.flushPendingSave();
            }
        }
    }

    onVisibleChanged: {
        if (!visible && root.loadedSlug) {
            if (root.isSourceMode) {
                root._currentBody = sourceCodeEditor ? sourceCodeEditor.text : root._currentBody;
            } else {
                if (blockEditor.activeBlockBid !== -1) {
                    blockEditor.confirmActiveBlock();
                }
                root._currentBody = blockEditor.getMarkdown();
            }
            var newTitle = titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título");
            if (root.dirty || root._currentBody !== root._originalBody || newTitle !== root._originalTitle) {
                root.performSave();
            }
        }
    }

    // ── Sincronización al cambiar la nota activa ───────────────────────────
    onNoteDataChanged: {
        if (!root.noteData) {
            root.loadedSlug = "";
            return;
        }

        var incomingSlug = root.noteData.slug || root.noteData.id || "";

        // Si es la misma nota ya cargada en este editor
        if (root.loadedSlug && root.loadedSlug === incomingSlug) {
            var incomingClean = MD.getCleanBody(root.noteData);
            if (incomingClean !== root._originalBody) {
                var currentEditorMd = root.isSourceMode
                    ? (sourceCodeEditor ? sourceCodeEditor.text : root._currentBody)
                    : (blockEditor ? blockEditor.getMarkdown() : root._currentBody);

                // Si el texto entrante coincide con lo que el usuario ya tiene en pantalla,
                // solo sincronizamos metadata sin resetear el editor ni perder foco/cursor
                if (incomingClean === currentEditorMd) {
                    if (NotesService.debug) console.log("[StateDebug:Editor] incomingClean coincide con el editor actual, sincronizando sin recargar bloques:", incomingSlug);
                    root._originalBody = incomingClean;
                    root._originalTitle = root.noteData.title || "";
                    if (titleInput.text !== root._originalTitle) titleInput.text = root._originalTitle;
                    root.isPinned = !!root.noteData.pinned;
                    return;
                }

                var hasLocalChanges = root.dirty || (currentEditorMd !== root._originalBody);
                if (!hasLocalChanges) {
                    if (NotesService.debug) console.log("[StateDebug:Editor] Recarga externa aceptada (sin cambios locales) para:", incomingSlug);
                    var savedContentY = blockEditor ? blockEditor.contentY : 0;
                    var savedBid = blockEditor ? blockEditor.activeBlockBid : -1;
                    root._originalBody = incomingClean;
                    root._currentBody = incomingClean;
                    root._originalTitle = root.noteData.title || "";
                    titleInput.text = root._originalTitle;
                    root.isPinned = !!root.noteData.pinned;
                    if (root.isSourceMode && sourceCodeEditor) {
                        sourceCodeEditor.text = incomingClean;
                    } else if (blockEditor) {
                        blockEditor.loadMarkdown(incomingClean);
                        Qt.callLater(() => {
                            if (blockEditor) {
                                blockEditor.contentY = savedContentY;
                                if (savedBid !== -1) blockEditor.activeBlockBid = savedBid;
                            }
                        });
                    }
                } else {
                    if (NotesService.debug) console.warn("[StateDebug:Editor] Conflicto de contenido detectado para:", incomingSlug);
                    root.hasConflict = true;
                    root.conflictContent = root.noteData.content || root.noteData.body || incomingClean;
                    NotesService.saveState = "conflict";
                }
            } else {
                var newT = root.noteData.title || "";
                if (newT !== root._originalTitle) {
                    root._originalTitle = newT;
                    if (titleInput.text !== newT) titleInput.text = newT;
                }
                root.isPinned = !!root.noteData.pinned;
            }
            return;
        }

        if (root.loadedSlug && root.dirty) {
            if (NotesService.debug) console.log("[StateDebug:Editor] Persistiendo nota previa antes de abrir nueva:", root.loadedSlug);
            root.performSave();
        }

        if (NotesService.debug) console.log("[StateDebug:Editor] Abriendo nueva nota:", incomingSlug, "Título:", root.noteData.title);
        root.loadedSlug = incomingSlug;
        root.isLoading = true;

        var titleStr = root.noteData.title || "";
        titleInput.text = titleStr;

        var cleanBody = MD.getCleanBody(root.noteData);
        root._originalTitle = titleStr;
        root._originalBody = cleanBody;
        root._currentBody = cleanBody;
        root.isPinned = !!root.noteData.pinned;
        root._originalPinned = root.isPinned;
        root.dirty = false;
        root.isLoading = false;
        root.isSourceMode = false;
        root.closeFind();
        blockEditor.loadMarkdown(cleanBody);
    }

    function _confirmTitleRename() {
        if (!root.loadedSlug || root.isLoading) return;
        var newTitle = titleInput.text.trim();
        if (newTitle === "" || newTitle === root._originalTitle) return;

        NotesService.renameNote(root.loadedSlug, newTitle, function(newSlug) {
            root.loadedSlug = newSlug;
            root._originalTitle = newTitle;
        });
    }

    function performSave(callback, force) {
        if (!root.loadedSlug) {
            if (typeof callback === "function") callback();
            return;
        }

        if (!force && root.hasConflict) {
            if (typeof callback === "function") callback();
            return;
        }

        if (root.isSourceMode) {
            root._currentBody = sourceCodeEditor ? sourceCodeEditor.text : root._currentBody;
        } else {
            root._currentBody = blockEditor ? blockEditor.getMarkdown() : root._currentBody;
        }

        var newTitle = titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título");
        var bodyText = root._currentBody;

        var hasChanges = (bodyText !== root._originalBody || newTitle !== root._originalTitle || root.isPinned !== root._originalPinned);
        if (!force && !hasChanges) {
            root.dirty = false;
            if (typeof callback === "function") callback();
            return;
        }

        root.isSaving = true;
        var currentData = {
            title: newTitle,
            subtitle: "",
            content: bodyText,
            body: bodyText,
            pinned: root.isPinned
        };

        if (NotesService.debug) console.log("[StateDebug:Editor] performSave enviando a NotesService:", root.loadedSlug, "caracteres:", bodyText.length);
        NotesService.queueSave(root.loadedSlug, currentData);
        NotesService.flushPendingSave();

        root._originalTitle = newTitle;
        root._originalBody = bodyText;
        root._originalPinned = root.isPinned;
        root.dirty = false;
        root.isSaving = false;
        if (typeof callback === "function") callback();
    }

    function requestClose() {
        autoSaveTimer.stop();
        if (root.isSourceMode) {
            root._currentBody = sourceCodeEditor ? sourceCodeEditor.text : root._currentBody;
        } else {
            if (blockEditor.activeBlockBid !== -1) {
                blockEditor.confirmActiveBlock();
            }
            root._currentBody = blockEditor.getMarkdown();
        }
        root.performSave();
        NotesService.flushPendingSave();
        root.closeRequested();
    }

    // ── Manejo de imágenes (Portal y Copia) ──────────────────────────────────
    function _openImagePicker() {
        imagePickerProc.running = true;
    }

    function _copyAndInsertImage(src) {
        if (!src) return;
        var parts = src.split("/");
        var filename = parts[parts.length - 1];
        var ext = filename.indexOf(".") !== -1 ? filename.substring(filename.lastIndexOf(".")) : ".png";
        var baseSlug = root.loadedSlug || (root.noteData ? (root.noteData.slug || root.noteData.id) : "nota");

        var d = new Date();
        var pad = function(n) { return n < 10 ? "0" + n : "" + n; };
        var timeStr = "" + d.getFullYear() + pad(d.getMonth() + 1) + pad(d.getDate()) + "_" + pad(d.getHours()) + pad(d.getMinutes()) + pad(d.getSeconds());

        var imgFilename = "img_" + timeStr + ext;
        var noteAssetsDir = NotesService.notesDir + "/assets/" + baseSlug;
        var destPath = noteAssetsDir + "/" + imgFilename;
        var relPath = "assets/" + baseSlug + "/" + imgFilename;

        mkdirImageProc.pendingSrc = src;
        mkdirImageProc.pendingDest = destPath;
        mkdirImageProc.pendingRelTag = relPath;
        mkdirImageProc.pendingAlt = filename;
        mkdirImageProc.command = ["mkdir", "-p", noteAssetsDir];
        mkdirImageProc.running = true;
    }

    function _confirmWebImageUrl() {
        var url = webUrlInput.text.trim();
        if (url.startsWith("http://") || url.startsWith("https://")) {
            blockEditor.insertImageBlock(url, "imagen");
            webUrlBar.visible = false;
            webUrlInput.text = "";
        }
    }

    // ── Modo Código Fuente (F5) ──────────────────────────────────────────────
    function toggleSourceMode() {
        if (!root.isSourceMode) {
            if (blockEditor.activeBlockBid !== -1) {
                blockEditor.confirmActiveBlock();
            }
            var fullMd = blockEditor.getMarkdown();
            sourceCodeEditor.text = fullMd;
            root._currentBody = fullMd;
            root.isSourceMode = true;
            Qt.callLater(() => {
                sourceCodeEditor.forceActiveFocus();
            });
        } else {
            var currentText = sourceCodeEditor.text;
            blockEditor.loadMarkdown(currentText);
            root._currentBody = currentText;
            root.markDirty();
            root.isSourceMode = false;
            Qt.callLater(() => {
                blockEditor.forceActiveFocus();
            });
        }
    }

    function _wrapSourceSelection(before, after) {
        if (!sourceCodeEditor) return;
        var s = sourceCodeEditor.selectionStart;
        var e = sourceCodeEditor.selectionEnd;
        if (s !== e) {
            var sel = sourceCodeEditor.selectedText;
            sourceCodeEditor.remove(s, e);
            sourceCodeEditor.insert(s, before + sel + after);
        } else {
            var pos = sourceCodeEditor.cursorPosition;
            sourceCodeEditor.insert(pos, before + after);
            sourceCodeEditor.cursorPosition = pos + before.length;
        }
        sourceCodeEditor.forceActiveFocus();
    }

    function _prefixSourceLine(prefix) {
        if (!sourceCodeEditor) return;
        var pos = sourceCodeEditor.cursorPosition;
        var txt = sourceCodeEditor.text;
        var lineStart = pos;
        while (lineStart > 0 && txt[lineStart - 1] !== "\n") lineStart--;
        sourceCodeEditor.insert(lineStart, prefix);
        sourceCodeEditor.forceActiveFocus();
    }

    function applyFormatOrAction(action) {
        if (root.isSourceMode) {
            if (action === "bold") _wrapSourceSelection("**", "**");
            else if (action === "italic") _wrapSourceSelection("*", "*");
            else if (action === "underline") _wrapSourceSelection("<u>", "</u>");
            else if (action === "strike") _wrapSourceSelection("~~", "~~");
            else if (action === "highlight") _wrapSourceSelection("==", "==");
            else if (action === "inline_code") _wrapSourceSelection("`", "`");
            else if (action === "h1") _prefixSourceLine("# ");
            else if (action === "h2") _prefixSourceLine("## ");
            else if (action === "h3") _prefixSourceLine("### ");
            else if (action === "bullet_list") _prefixSourceLine("- ");
            else if (action === "ordered_list") _prefixSourceLine("1. ");
            else if (action === "task_list") _prefixSourceLine("- [ ] ");
            else if (action === "quote") _prefixSourceLine("> ");
            else if (action === "code_block") _wrapSourceSelection("```\n", "\n```");
            else if (action === "hr") { sourceCodeEditor.insert(sourceCodeEditor.cursorPosition, "\n\n---\n\n"); }
            else if (action === "table") { sourceCodeEditor.insert(sourceCodeEditor.cursorPosition, "\n| Columna 1 | Columna 2 |\n| --- | --- |\n|  |  |\n"); }
            else if (action === "link") _wrapSourceSelection("[", "](url)");
        } else {
            blockEditor.applyAction(action);
        }
    }

    property int sourceFormatSeq: 0

    function isFormatActive(actionId) {
        if (root.isSourceMode) {
            var _ = root.sourceFormatSeq;
            if (!sourceCodeEditor) return false;
            var txt = sourceCodeEditor.text || "";
            var s = sourceCodeEditor.selectionStart;
            var e = sourceCodeEditor.selectionEnd;
            var cur = sourceCodeEditor.cursorPosition;

            // Formatos inline
            if (actionId === "bold" || actionId === "italic" || actionId === "underline" || actionId === "strike" || actionId === "highlight" || actionId === "inline_code" || actionId === "link") {
                var det = Inline.detectFormats(txt, s, e, cur);
                return !!det[actionId];
            }

            // Formatos de bloque / línea
            var pos = cur;
            var lineStart = pos;
            while (lineStart > 0 && txt[lineStart - 1] !== "\n") lineStart--;
            var lineEnd = pos;
            while (lineEnd < txt.length && txt[lineEnd] !== "\n") lineEnd++;
            var line = txt.substring(lineStart, lineEnd);

            if (actionId === "h1") return /^# [^\n]*/.test(line);
            if (actionId === "h2") return /^## [^\n]*/.test(line);
            if (actionId === "h3") return /^### [^\n]*/.test(line);
            if (actionId === "bullet_list") return /^\s*[-*+] (?!\[[ xX]\])/.test(line);
            if (actionId === "ordered_list") return /^\s*\d+[\.\)] /.test(line);
            if (actionId === "task_list") return /^\s*[-*+]\s*\[[ xX]\] /.test(line);
            if (actionId === "quote") return /^\s*> /.test(line);
            if (actionId === "code_block") {
                var beforeCursor = txt.substring(0, pos);
                var fenceCount = (beforeCursor.match(/^```/gm) || []).length;
                return (fenceCount % 2) === 1;
            }
            return false;
        }

        if (blockEditor && typeof blockEditor.isFormatActive === "function") {
            return blockEditor.isFormatActive(actionId);
        }
        return false;
    }

    // ── Buscar en la nota (F3) ───────────────────────────────────────────────
    function openFind() {
        root.isFindActive = true;
        root._matchEverNavigated = false;
        Qt.callLater(() => {
            findInput.forceActiveFocus();
            findInput.selectAll();
            root._updateFindMatches();
        });
    }

    function closeFind() {
        root.isFindActive = false;
        root._matchEverNavigated = false;
        root.findQuery = "";
        root._findMatchesList = [];
        root.findTotalMatches = 0;
        root.findMatchIndex = 0;
        if (root.isSourceMode) {
            sourceCodeEditor.forceActiveFocus();
        } else {
            if (root.activeBlockBid !== -1) {
                blockEditor.safeFocusDelegate(root.activeBlockBid);
            } else {
                blockEditor.forceActiveFocus();
            }
        }
    }

    function _updateFindMatches() {
        var q = (root.findQuery || "").trim().toLowerCase();
        if (!q) {
            root._findMatchesList = [];
            root.findTotalMatches = 0;
            root.findMatchIndex = 0;
            return;
        }
        var matches = [];
        if (root.isSourceMode) {
            var text = (sourceCodeEditor ? sourceCodeEditor.text : "").toLowerCase();
            var pos = 0;
            while ((pos = text.indexOf(q, pos)) !== -1) {
                matches.push({ pos: pos, len: q.length });
                pos += Math.max(1, q.length);
            }
        } else {
            var count = blockEditor ? blockEditor.blocksCount : 0;
            for (var i = 0; i < count; i++) {
                var b = blockEditor.getBlockAt(i);
                if (b && b.raw) {
                    var bRaw = b.raw.toLowerCase();
                    var bPos = 0;
                    while ((bPos = bRaw.indexOf(q, bPos)) !== -1) {
                        matches.push({ blockIndex: i, bid: b.bid, pos: bPos, len: q.length });
                        bPos += Math.max(1, q.length);
                    }
                }
            }
        }
        root._findMatchesList = matches;
        root.findTotalMatches = matches.length;
        if (root.findMatchIndex >= matches.length) {
            root.findMatchIndex = 0;
        }
        // NOTA: NO invocar _highlightCurrentMatch() aquí para no mover el cursor, no robar foco ni disparar guardado mientras se escribe la búsqueda.
    }

    function _findNext() {
        if (root._findMatchesList.length === 0) return;
        if (!root._matchEverNavigated) {
            root._matchEverNavigated = true;
        } else {
            root.findMatchIndex = (root.findMatchIndex + 1) % root._findMatchesList.length;
        }
        root._highlightCurrentMatch();
    }

    function _findPrev() {
        if (root._findMatchesList.length === 0) return;
        if (!root._matchEverNavigated) {
            root._matchEverNavigated = true;
            root.findMatchIndex = root._findMatchesList.length - 1;
        } else {
            root.findMatchIndex = (root.findMatchIndex - 1 + root._findMatchesList.length) % root._findMatchesList.length;
        }
        root._highlightCurrentMatch();
    }

    function _highlightCurrentMatch() {
        if (root._findMatchesList.length === 0) return;
        var m = root._findMatchesList[root.findMatchIndex];
        if (root.isSourceMode) {
            sourceCodeEditor.select(m.pos, m.pos + m.len);
            sourceCodeEditor.cursorPosition = m.pos + m.len;
            if (root.isFindActive) {
                findInput.forceActiveFocus();
            }
        } else {
            if (typeof blockEditor.scrollToBid === "function") {
                blockEditor.scrollToBid(m.bid);
            }
            if (blockEditor.activeBlockBid === m.bid) {
                var te = blockEditor._getTextEditForBid(m.bid);
                if (te) {
                    te.select(m.pos, m.pos + m.len);
                    te.cursorPosition = m.pos + m.len;
                }
            }
            if (root.isFindActive) {
                findInput.forceActiveFocus();
            }
        }
    }

    // ── Atajos de teclado en el editor (Fase 1: tabla unificada de atajos) ─────
    Keys.onPressed: (event) => {
        var isCtrl = !!(event.modifiers & Qt.ControlModifier);
        var isShift = !!(event.modifiers & Qt.ShiftModifier);
        var isAlt = !!(event.modifiers & Qt.AltModifier);

        // Escape: Si el popup de imagen está abierto, lo cierra; si la barra de búsqueda está activa, la cierra; si hay bloque en edición, confirma; si no, cierra la nota
        if (event.key === Qt.Key_Escape) {
            event.accepted = true;
            if (imageMenuPopup.isOpen) {
                imageMenuPopup.isOpen = false;
            } else if (root.isFindActive) {
                root.closeFind();
            } else if (!root.isSourceMode && blockEditor.activeBlockBid !== -1) {
                blockEditor.confirmActiveBlock();
            } else {
                root.requestClose();
            }
            return;
        }

        // Atajos con Ctrl + Shift
        if (isCtrl && isShift && !isAlt) {
            if (event.key === Qt.Key_Plus) {
                EditorMetrics.zoomIn();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Z) {
                if (root.isSourceMode && sourceCodeEditor) sourceCodeEditor.redo();
                else blockEditor.redo();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_X) {
                root.applyFormatOrAction("strike");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_8) {
                root.applyFormatOrAction("bullet_list");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_7) {
                root.applyFormatOrAction("ordered_list");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_9) {
                root.applyFormatOrAction("task_list");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Q) {
                root.applyFormatOrAction("quote");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_E) {
                root.applyFormatOrAction("code_block");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_T) {
                root.applyFormatOrAction("table");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_H) {
                root.applyFormatOrAction("hr");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_I) {
                root._openImagePicker();
                event.accepted = true;
                return;
            }
        }

        // Atajos con Ctrl + Alt
        if (isCtrl && isAlt && !isShift) {
            if (event.key === Qt.Key_1) {
                root.applyFormatOrAction("h1");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_2) {
                root.applyFormatOrAction("h2");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_3) {
                root.applyFormatOrAction("h3");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_4) {
                root.applyFormatOrAction("h4");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_5) {
                root.applyFormatOrAction("h5");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_6) {
                root.applyFormatOrAction("h6");
                event.accepted = true;
                return;
            }
        }

        // Atajos con Ctrl solo
        if (isCtrl && !isShift && !isAlt) {
            if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
                EditorMetrics.zoomIn();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Minus) {
                EditorMetrics.zoomOut();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_0) {
                EditorMetrics.zoomReset();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_S) {
                event.accepted = true;
                root.performSave(null, true);
                return;
            }
            if (event.key === Qt.Key_W) {
                event.accepted = true;
                root.requestClose();
                return;
            }
            if (event.key === Qt.Key_F) {
                event.accepted = true;
                root.openFind();
                return;
            }
            if (event.key === Qt.Key_Slash || event.key === Qt.Key_Question || event.text === "/") {
                event.accepted = true;
                root.toggleSourceMode();
                return;
            }
            if (event.key === Qt.Key_Z) {
                if (root.isSourceMode && sourceCodeEditor) sourceCodeEditor.undo();
                else blockEditor.undo();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Y) {
                if (root.isSourceMode && sourceCodeEditor) sourceCodeEditor.redo();
                else blockEditor.redo();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_B) {
                root.applyFormatOrAction("bold");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_I) {
                root.applyFormatOrAction("italic");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_U) {
                root.applyFormatOrAction("underline");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_H) {
                root.applyFormatOrAction("highlight");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_K) {
                root.applyFormatOrAction("link");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_E || event.key === Qt.Key_QuoteLeft) {
                root.applyFormatOrAction("inline_code");
                event.accepted = true;
                return;
            }
        }
    }

    // ── Contenedor principal de la nota ──────────────────────────────────────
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
                        onEntered: tooltipLayer.showTooltip(parent, I18n.t("notes.editor.action.close", "Cerrar editor"), "Esc")
                        onExited: tooltipLayer.hideTooltip()
                        onClicked: {
                            tooltipLayer.hideTooltip();
                            root.requestClose();
                        }
                    }
                }

                // Título y nombre de archivo .md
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
                                if (titleInput.text.trim() !== root._originalTitle) {
                                    root.markDirty();
                                }
                            }
                        }

                        onAccepted: root._confirmTitleRename()
                        onActiveFocusChanged: if (!activeFocus) root._confirmTitleRename()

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
                    }
                }

                // Botón Fijar
                Rectangle {
                    width: 34
                    height: 34
                    radius: 10
                    opacity: root.isExpanded ? 1.0 : 0.0
                    visible: opacity > 0.0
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
                        }
                    }

                    MouseArea {
                        id: pinBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: tooltipLayer.showTooltip(parent, root.isPinned ? I18n.t("notes.editor.action.unpin", "Desfijar nota") : I18n.t("notes.editor.action.pin", "Fijar nota"), "")
                        onExited: tooltipLayer.hideTooltip()
                        onClicked: {
                            tooltipLayer.hideTooltip();
                            root.isPinned = !root.isPinned;
                            root.performSave(null, true);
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
                            colorizationColor: delBtnMa.containsMouse ? Theme.danger : Theme.muted
                        }
                    }

                    MouseArea {
                        id: delBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: tooltipLayer.showTooltip(parent, I18n.t("notes.editor.action.delete", "Eliminar nota"), "")
                        onExited: tooltipLayer.hideTooltip()
                        onClicked: {
                            tooltipLayer.hideTooltip();
                            var slugToDelete = root.loadedSlug || (root.noteData ? (root.noteData.slug || root.noteData.id) : "");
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

                    RowLayout {
                        id: saveStatusRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            color: {
                                if (NotesService.saveState === "error") return Theme.danger;
                                if (NotesService.saveState === "conflict" || root.hasConflict) return Theme.warning;
                                if (NotesService.saveState === "saving") return Theme.accent;
                                if (root.dirty) return Theme.warning;
                                return Theme.success;
                            }
                        }

                        Text {
                            text: {
                                if (NotesService.saveState === "error") return I18n.t("notes.editor.error", "Error al guardar");
                                if (NotesService.saveState === "conflict" || root.hasConflict) return I18n.t("notes.editor.conflict", "Conflicto");
                                if (NotesService.saveState === "saving") return I18n.t("notes.editor.saving", "Guardando...");
                                if (root.dirty) return I18n.t("notes.editor.editing", "Sin guardar");
                                return I18n.t("notes.editor.saved", "Guardado");
                            }
                            color: {
                                if (NotesService.saveState === "error") return Theme.danger;
                                if (NotesService.saveState === "conflict" || root.hasConflict) return Theme.warning;
                                return Theme.muted;
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeCaption
                        }
                    }

                    MouseArea {
                        id: saveStatusMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: tooltipLayer.showTooltip(parent, I18n.t("notes.editor.action.save", "Guardar nota"), "Ctrl+S")
                        onExited: tooltipLayer.hideTooltip()
                        onClicked: {
                            tooltipLayer.hideTooltip();
                            if (NotesService.saveState === "error") {
                                NotesService.flushPendingSave();
                            } else {
                                root.performSave(null, true);
                            }
                        }
                    }
                }
            }

            // Banner de conflicto externo
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: root.hasConflict ? 38 : 0
                visible: root.hasConflict
                clip: true
                radius: 8
                color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.15)
                border.color: Theme.warning
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("notes.editor.conflict_detected", "El archivo fue modificado externamente.")
                        color: Theme.warning
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption
                        font.bold: true
                    }

                    // Opción 1: Recargar disco
                    Rectangle {
                        width: 110; height: 26; radius: 6
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("notes.editor.reload_disk", "Recargar disco")
                            color: Theme.text
                            font.pixelSize: Theme.fontSizeCaption - 1
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var clean = MD.getCleanBody({ body: root.conflictContent });
                                root._originalBody = clean;
                                root._currentBody = clean;
                                blockEditor.loadMarkdown(clean);
                                root.dirty = false;
                                root.hasConflict = false;
                                NotesService.saveState = "saved";
                            }
                        }
                    }

                    // Opción 2: Conservar ambas
                    Rectangle {
                        width: 120; height: 26; radius: 6
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2)
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("notes.editor.keep_both", "Conservar ambas")
                            color: Theme.accent
                            font.pixelSize: Theme.fontSizeCaption - 1
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var now = new Date();
                                var pad = n => n < 10 ? "0" + n : "" + n;
                                var dateStr = now.getFullYear() + "" + pad(now.getMonth() + 1) + pad(now.getDate()) + "_" + pad(now.getHours()) + pad(now.getMinutes()) + pad(now.getSeconds());
                                var conflictSlug = root.loadedSlug + ".conflict-" + dateStr;
                                var conflictTitle = (root.noteData ? root.noteData.title : "Nota") + " (Conflicto " + dateStr + ")";
                                NotesService.saveNote({
                                    slug: conflictSlug,
                                    title: conflictTitle,
                                    content: root.conflictContent,
                                    body: root.conflictContent
                                }, function() {
                                    root.hasConflict = false;
                                    root.dirty = true;
                                    root.performSave(null, true);
                                });
                            }
                        }
                    }

                    // Opción 3: Sobrescribir
                    Rectangle {
                        width: 100; height: 26; radius: 6
                        color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.2)
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("notes.editor.overwrite_disk", "Sobrescribir")
                            color: Theme.danger
                            font.pixelSize: Theme.fontSizeCaption - 1
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.hasConflict = false;
                                root.dirty = true;
                                root.performSave(null, true);
                            }
                        }
                    }
                }
            }

            // ── Barra de herramientas de formato Markdown ─────────────────
            Rectangle {
                id: toolbarRect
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
                    onContentXChanged: tooltipLayer.hideTooltip()

                    RowLayout {
                        id: toolbarRow
                        height: parent.height
                        spacing: 2

                        // 1. Negrita
                        ToolbarButton {
                            actionId: "bold"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "format-bold.svg"
                            active: root.isFormatActive("bold")
                            onClicked: root.applyFormatOrAction("bold")
                        }

                        // 2. Cursiva
                        ToolbarButton {
                            actionId: "italic"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "format-italic.svg"
                            active: root.isFormatActive("italic")
                            onClicked: root.applyFormatOrAction("italic")
                        }

                        // 3. Subrayado
                        ToolbarButton {
                            actionId: "underline"
                            tooltipLayer: tooltipLayer
                            textLabel: "U"
                            underlineText: true
                            active: root.isFormatActive("underline")
                            onClicked: root.applyFormatOrAction("underline")
                        }

                        // 4. Tachado
                        ToolbarButton {
                            actionId: "strike"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "format-strikethrough.svg"
                            active: root.isFormatActive("strike")
                            onClicked: root.applyFormatOrAction("strike")
                        }

                        // 5. Resaltado
                        ToolbarButton {
                            actionId: "highlight"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "format-highlight.svg"
                            active: root.isFormatActive("highlight")
                            onClicked: root.applyFormatOrAction("highlight")
                        }

                        // 6. Código inline
                        ToolbarButton {
                            actionId: "inline_code"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "code.svg"
                            active: root.isFormatActive("inline_code")
                            onClicked: root.applyFormatOrAction("inline_code")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 6. H1
                        ToolbarButton {
                            actionId: "h1"
                            tooltipLayer: tooltipLayer
                            textLabel: "H1"
                            active: root.isFormatActive("h1")
                            onClicked: root.applyFormatOrAction("h1")
                        }

                        // 7. H2
                        ToolbarButton {
                            actionId: "h2"
                            tooltipLayer: tooltipLayer
                            textLabel: "H2"
                            active: root.isFormatActive("h2")
                            onClicked: root.applyFormatOrAction("h2")
                        }

                        // 8. H3
                        ToolbarButton {
                            actionId: "h3"
                            tooltipLayer: tooltipLayer
                            textLabel: "H3"
                            active: root.isFormatActive("h3")
                            onClicked: root.applyFormatOrAction("h3")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 9. Bullet list
                        ToolbarButton {
                            actionId: "bullet_list"
                            tooltipLayer: tooltipLayer
                            textLabel: "•"
                            active: root.isFormatActive("bullet_list")
                            onClicked: root.applyFormatOrAction("bullet_list")
                        }

                        // 10. Numbered list
                        ToolbarButton {
                            actionId: "ordered_list"
                            tooltipLayer: tooltipLayer
                            textLabel: "1."
                            active: root.isFormatActive("ordered_list")
                            onClicked: root.applyFormatOrAction("ordered_list")
                        }

                        // 11. Checklist
                        ToolbarButton {
                            actionId: "task_list"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "checklist.svg"
                            active: root.isFormatActive("task_list")
                            onClicked: root.applyFormatOrAction("task_list")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 12. Blockquote
                        ToolbarButton {
                            actionId: "quote"
                            tooltipLayer: tooltipLayer
                            textLabel: ">"
                            active: root.isFormatActive("quote")
                            onClicked: root.applyFormatOrAction("quote")
                        }

                        // 13. Code block
                        ToolbarButton {
                            actionId: "code_block"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "code-blocks.svg"
                            active: root.isFormatActive("code_block")
                            onClicked: root.applyFormatOrAction("code_block")
                        }

                        // 14. Table
                        ToolbarButton {
                            actionId: "table"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "table.svg"
                            active: root.isFormatActive("table")
                            onClicked: root.applyFormatOrAction("table")
                        }

                        // 15. HR
                        ToolbarButton {
                            actionId: "hr"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "horizontal-rule.svg"
                            onClicked: root.applyFormatOrAction("hr")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 16. Image
                        ToolbarButton {
                            id: imgToolbarBtn
                            actionId: "image"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "image.svg"
                            onClicked: imageMenuPopup.isOpen = !imageMenuPopup.isOpen
                        }

                        // 17. Link
                        ToolbarButton {
                            actionId: "link"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "link.svg"
                            active: root.isFormatActive("link")
                            onClicked: root.applyFormatOrAction("link")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 18. Buscar en la nota (F3)
                        ToolbarButton {
                            actionId: "find"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "search.svg"
                            active: root.isFindActive
                            onClicked: {
                                if (root.isFindActive) root.closeFind();
                                else root.openFind();
                            }
                        }

                        // 19. Modo código fuente (F5)
                        ToolbarButton {
                            actionId: "source_mode"
                            tooltipLayer: tooltipLayer
                            textLabel: "</>"
                            active: root.isSourceMode
                            onClicked: root.toggleSourceMode()
                        }
                    }
                }
            }

            // Barra para ingresar URL de imagen web (Fase 8)
            Rectangle {
                id: webUrlBar
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 40 : 0
                visible: false
                clip: true
                radius: 8
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                border.color: Theme.accent
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Image {
                        width: 16; height: 16
                        source: Theme.iconsPath + "link.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    TextInput {
                        id: webUrlInput
                        Layout.fillWidth: true
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody
                        selectByMouse: true
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.surface

                        Text {
                            anchors.fill: parent
                            text: I18n.t("notes.image_url_placeholder", "Pegar URL de imagen (https://...)")
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.4)
                            font: parent.font
                            visible: !parent.text && !parent.activeFocus
                        }

                        Keys.onReturnPressed: root._confirmWebImageUrl()
                        Keys.onEnterPressed: root._confirmWebImageUrl()
                        Keys.onEscapePressed: {
                            webUrlBar.visible = false;
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    webUrlInput.forceActiveFocus();
                                    editorContextMenu.open(parent);
                                }
                            }
                        }
                    }

                    // Botón confirmar
                    Rectangle {
                        width: 28; height: 28; radius: 6
                        color: confirmWebMa.containsMouse ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                        Text {
                            anchors.centerIn: parent
                            text: "✓"
                            font.pixelSize: 14
                            font.bold: true
                            color: confirmWebMa.containsMouse ? Theme.surface : Theme.text
                        }
                        MouseArea {
                            id: confirmWebMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._confirmWebImageUrl()
                        }
                    }

                    // Botón cancelar
                    Rectangle {
                        width: 28; height: 28; radius: 6
                        color: cancelWebMa.containsMouse ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.2) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "close.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: cancelWebMa.containsMouse ? Theme.danger : Theme.muted
                            }
                        }
                        MouseArea {
                            id: cancelWebMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { webUrlBar.visible = false; }
                        }
                    }
                }
            }

            // ── Barra de búsqueda dentro de la nota (F3) ──────────────────
            Rectangle {
                id: findBar
                Layout.fillWidth: true
                Layout.preferredHeight: root.isFindActive ? 38 : 0
                visible: root.isFindActive || Layout.preferredHeight > 1
                clip: true
                opacity: root.isFindActive ? 1.0 : 0.0

                Behavior on Layout.preferredHeight {
                    SpringAnimation {
                        spring: 5.5
                        damping: 0.78
                        mass: 1.0
                        epsilon: 0.25
                    }
                }
                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                border.width: 1
                radius: 8

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Image {
                        width: 14; height: 14
                        source: Theme.iconsPath + "search.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.muted
                        }
                    }

                    TextInput {
                        id: findInput
                        Layout.fillWidth: true
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody - 1
                        color: Theme.text
                        selectByMouse: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                        selectedTextColor: Theme.text
                        clip: true

                        cursorDelegate: Component {
                            Rectangle {
                                visible: parent.cursorVisible && parent.activeFocus
                                width: 2.5
                                radius: 1.25
                                color: Theme.accent
                            }
                        }

                        Text {
                            anchors.fill: parent
                            text: I18n.t("notes.editor.find_placeholder", "Buscar en la nota...")
                            color: Theme.muted
                            font: findInput.font
                            visible: !findInput.text && !findInput.activeFocus
                            verticalAlignment: Text.AlignVCenter
                        }

                        onTextChanged: {
                            root.findQuery = text;
                            root._matchEverNavigated = false;
                            root._updateFindMatches();
                        }

                        Keys.onReturnPressed: (event) => {
                            if (event.modifiers & Qt.ShiftModifier) {
                                root._findPrev();
                            } else {
                                root._findNext();
                            }
                            event.accepted = true;
                        }
                        Keys.onEnterPressed: (event) => Keys.onReturnPressed(event)
                        Keys.onEscapePressed: (event) => {
                            root.closeFind();
                            event.accepted = true;
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    findInput.forceActiveFocus();
                                    editorContextMenu.open(findInput);
                                }
                            }
                        }
                    }

                    // Contador de coincidencias
                    Text {
                        text: {
                            if (!root.findQuery) return "";
                            if (root.findTotalMatches === 0) return I18n.t("notes.editor.no_matches", "Sin coincidencias");
                            return (root.findMatchIndex + 1) + "/" + root.findTotalMatches;
                        }
                        color: root.findTotalMatches === 0 ? Theme.danger : Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption
                        visible: root.findQuery.length > 0
                    }

                    // Botón Anterior
                    Rectangle {
                        width: 24; height: 24; radius: 4
                        color: prevFindMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "chevron-down.svg"
                            sourceSize: Qt.size(14, 14)
                            rotation: 180
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: prevFindMa.containsMouse ? Theme.accent : Theme.text
                            }
                        }
                        MouseArea {
                            id: prevFindMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._findPrev()
                        }
                    }

                    // Botón Siguiente
                    Rectangle {
                        width: 24; height: 24; radius: 4
                        color: nextFindMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "chevron-down.svg"
                            sourceSize: Qt.size(14, 14)
                            rotation: 0
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: nextFindMa.containsMouse ? Theme.accent : Theme.text
                            }
                        }
                        MouseArea {
                            id: nextFindMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._findNext()
                        }
                    }

                    // Botón Cerrar
                    Rectangle {
                        width: 24; height: 24; radius: 4
                        color: closeFindMa.containsMouse ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.2) : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeFindMa.containsMouse ? Theme.danger : Theme.muted
                            font.pixelSize: 11
                        }
                        MouseArea {
                            id: closeFindMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeFind()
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
            }

            // ── Modo Código Fuente plano (F5) ──────────────────────────────
            Flickable {
                id: sourceFlickable
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.isSourceMode
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: width
                contentHeight: Math.max(height, sourceCodeEditor.implicitHeight + 48)

                WheelHandler {
                    acceptedModifiers: Qt.ControlModifier
                    onWheel: (event) => {
                        if (event.angleDelta.y > 0) EditorMetrics.zoomIn();
                        else if (event.angleDelta.y < 0) EditorMetrics.zoomOut();
                    }
                }

                TextEdit {
                    id: sourceCodeEditor
                    width: parent.width - 48
                    x: 24
                    y: 16
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    color: Theme.text
                    font.family: Theme.fontFamilyMonospace || "monospace"
                    font.pixelSize: EditorMetrics.body
                    selectByMouse: true
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.surface
                    cursorVisible: root.isSourceMode && activeFocus

                    onSelectionStartChanged: root.sourceFormatSeq++
                    onSelectionEndChanged: root.sourceFormatSeq++
                    onCursorPositionChanged: root.sourceFormatSeq++

                    onTextChanged: {
                        if (root.isSourceMode && !root.isLoading) {
                            root._currentBody = text;
                            if (text !== root._originalBody) {
                                root.markDirty();
                            }
                        }
                    }
                }
            }

            // ── Área de edición principal por bloques ──────────────────────
            BlockEditor {
                id: blockEditor
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.isSourceMode
                searchQuery: root.isFindActive ? root.findQuery : ""
                activeMatchBid: (root.isFindActive && root._findMatchesList.length > 0 && root._findMatchesList[root.findMatchIndex])
                    ? root._findMatchesList[root.findMatchIndex].bid : -1
                contextMenu: editorContextMenu
                tooltipLayer: tooltipLayer
                onContentYChanged: tooltipLayer.hideTooltip()

                onContentModified: root.markDirty()
                onMarkdownEdited: (newMd) => {
                    root._currentBody = newMd;
                    if (newMd !== root._originalBody) {
                        root.markDirty();
                    }
                }

                DropArea {
                    anchors.fill: parent
                    onDropped: (drop) => {
                        if (drop.hasUrls && drop.urls.length > 0) {
                            for (var u = 0; u < drop.urls.length; u++) {
                                var cleanUrl = drop.urls[u].toString().replace(/^file:\/\//, "");
                                var lower = cleanUrl.toLowerCase();
                                if (lower.endsWith(".png") || lower.endsWith(".jpg") || lower.endsWith(".jpeg") ||
                                    lower.endsWith(".webp") || lower.endsWith(".gif") || lower.endsWith(".svg") || lower.endsWith(".bmp")) {
                                    root._copyAndInsertImage(cleanUrl);
                                }
                            }
                            drop.acceptProposedAction();
                        }
                    }
                }
            }
        }

        // Área transparente para cerrar el popup de imagen al hacer clic fuera
        MouseArea {
            anchors.fill: parent
            z: 199
            visible: imageMenuPopup.isOpen
            onClicked: imageMenuPopup.isOpen = false
        }

        // Menú emergente de inserción de imagen (Fase 8)
        Rectangle {
            id: imageMenuPopup
            property bool isOpen: false
            visible: isOpen || scale > 0.02
            z: 200
            width: 190
            height: imageMenuCol.implicitHeight + 12
            radius: 8
            color: Theme.color0
            border.width: 0

            transformOrigin: Item.Top
            scale: isOpen ? 1.0 : 0.0
            opacity: isOpen ? 1.0 : 0.0

            Behavior on scale {
                SpringAnimation {
                    spring: 5.5
                    damping: 0.42
                    epsilon: 0.01
                }
            }
            Behavior on opacity {
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.45)
                shadowBlur: 0.6
                shadowVerticalOffset: 3
            }

            x: {
                if (!imgToolbarBtn || !imageMenuPopup.parent) return 0;
                try {
                    var pt = imgToolbarBtn.mapToItem(imageMenuPopup.parent, 0, 0);
                    return Math.max(16, Math.min(imageMenuPopup.parent.width - width - 16, pt.x + (imgToolbarBtn.width - width) / 2));
                } catch(e) {
                    return Math.max(0, toolbarRect.x + toolbarRect.width - width);
                }
            }
            y: {
                if (!imgToolbarBtn || !imageMenuPopup.parent) return toolbarRect.y + toolbarRect.height + 4;
                try {
                    var pt = imgToolbarBtn.mapToItem(imageMenuPopup.parent, 0, 0);
                    return pt.y + imgToolbarBtn.height + 6;
                } catch(e) {
                    return toolbarRect.y + toolbarRect.height + 4;
                }
            }

            Column {
                id: imageMenuCol
                anchors.centerIn: parent
                width: parent.width - 12
                spacing: 2

                // Opción 1: Archivo local
                Rectangle {
                    width: parent.width
                    height: 32
                    radius: 6
                    color: optLocalMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8
                        Image {
                            width: 16; height: 16
                            source: Theme.iconsPath + "folder.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("notes.image_from_local", "Desde archivo local")
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeCaption
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        id: optLocalMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            imageMenuPopup.isOpen = false;
                            root._openImagePicker();
                        }
                    }
                }

                // Opción 2: Enlace web
                Rectangle {
                    width: parent.width
                    height: 32
                    radius: 6
                    color: optWebMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8
                        Image {
                            width: 16; height: 16
                            source: Theme.iconsPath + "link.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("notes.image_from_web", "Desde enlace web")
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeCaption
                            elide: Text.ElideRight
                        }
                    }
                    MouseArea {
                        id: optWebMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            imageMenuPopup.isOpen = false;
                            webUrlBar.visible = true;
                            webUrlInput.text = "";
                            webUrlInput.forceActiveFocus();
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

    // Proceso para crear la carpeta assets/ si no existe
    Process {
        id: mkdirImageProc
        property string pendingSrc: ""
        property string pendingDest: ""
        property string pendingRelTag: ""
        property string pendingAlt: ""
        onExited: exitCode => {
            if (exitCode === 0) {
                copyImageProc.pendingRelTag = pendingRelTag;
                copyImageProc.pendingAlt = pendingAlt;
                copyImageProc.command = ["cp", "--", pendingSrc, pendingDest];
                copyImageProc.running = true;
            } else {
                console.error("[NoteEditorModal] Error al crear directorio assets (código " + exitCode + ")");
            }
        }
    }

    // Proceso para copiar imagen seleccionada a la carpeta assets/
    Process {
        id: copyImageProc
        property string pendingRelTag: ""
        property string pendingAlt: ""
        onExited: exitCode => {
            if (exitCode === 0) {
                blockEditor.insertImageBlock(copyImageProc.pendingRelTag, copyImageProc.pendingAlt);
            } else {
                console.error("[NoteEditorModal] Error al copiar imagen a assets/ (código " + exitCode + ")");
            }
        }
    }

    // Proceso para seleccionar imagen vía xdg-desktop-portal
    Process {
        id: imagePickerProc
        command: [
            "python3",
            Quickshell.shellDir ? (Quickshell.shellDir.toString().replace("file://", "") + "/scripts/portal-filepicker.py") : (Quickshell.env("HOME") + "/.config/quickshell/scripts/portal-filepicker.py"),
            "--title", "Seleccionar imagen",
            "--filter", "Imágenes:*.png:*.jpg:*.jpeg:*.webp:*.gif:*.bmp:*.svg"
        ]

        stdout: SplitParser {
            onRead: (line) => {
                var src = line.trim();
                if (src !== "") {
                    root._copyAndInsertImage(src);
                }
            }
        }

        onExited: exitCode => {
            if (exitCode !== 0) {
                console.warn("[NoteEditorModal] Selector de imagen cancelado o falló (código: " + exitCode + ")");
            }
        }
    }

    Connections {
        target: NotesService
        function onExternalConflictDetected(slug, diskContent) {
            if (root.loadedSlug === slug) {
                root.hasConflict = true;
                root.conflictContent = diskContent;
            }
        }
    }

    // Indicador flotante de nivel de zoom (T4)
    Rectangle {
        id: zoomPill
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        z: 900
        width: zoomPillText.implicitWidth + 24
        height: 32
        radius: 16
        color: Theme.color0
        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
        border.width: 1
        opacity: zoomPillTimer.running ? 1.0 : 0.0
        visible: opacity > 0.0

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 200 }
        }

        Text {
            id: zoomPillText
            anchors.centerIn: parent
            text: Math.round(EditorMetrics.zoom * 100) + "%"
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaption
            font.bold: true
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: EditorMetrics.zoomReset()
        }
    }

    Timer {
        id: zoomPillTimer
        interval: 1200
        repeat: false
    }

    Connections {
        target: EditorMetrics
        function onZoomChanged() {
            tooltipLayer.hideTooltip();
            zoomPillTimer.restart();
        }
    }

    // Capa única no recortada de tooltips para botones de barra y encabezado (Fase 1)
    EditorTooltipLayer {
        id: tooltipLayer
    }
}
