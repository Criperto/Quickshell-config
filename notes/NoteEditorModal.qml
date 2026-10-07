// NoteEditorModal.qml — Vista y editor integrado de notas (estilo normal, sin división, sin oscurecer fondo)
import "."
import quickshell 1.0
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "MarkdownParser.js" as MD
import "EditorLogic.js" as EL

Item {
    id: root

    property var noteData: null
    property string loadedSlug: ""
    property bool isPinned: false
    property bool dirty: false
    property bool isLoading: false
    property bool isSaving: false
    property bool isExpanded: true
    property bool isPreviewMode: false
    property var _cursorPositions: ({})

    property string _originalTitle: ""
    property string _originalBody: ""
    property bool hasConflict: false
    property string conflictContent: ""

    signal closeRequested()
    signal saveRequested(var data, var callback)
    signal deleteRequested(string slug)
    signal pasteImageRequested(string slug, var callback)

    // ── Guardado desacoplado en segundo plano (NotesService) ──────────────
    function markDirty() {
        if (root.isLoading || !root.loadedSlug) return;
        root.dirty = true;
        var newTitle = titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título");
        var bodyText = contentEditor.text;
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
        if (!visible) {
            if (root.loadedSlug) {
                root._cursorPositions[root.loadedSlug] = contentEditor.cursorPosition;
            }
            if (root.dirty && root.loadedSlug) {
                root.performSave();
            }
        }
    }

    // ── Sincronización al cambiar la nota activa ───────────────────────────
    onNoteDataChanged: {
        if (!root.noteData) {
            if (root.loadedSlug) {
                root._cursorPositions[root.loadedSlug] = contentEditor.cursorPosition;
            }
            if (root.dirty && root.loadedSlug) {
                root.performSave();
            }
            root.loadedSlug = "";
            return;
        }

        var incomingSlug = root.noteData.slug || root.noteData.id || "";

        // Si teníamos cambios sin guardar de una nota anterior, persistirlos antes de cambiar
        if (root.loadedSlug && root.loadedSlug !== incomingSlug) {
            root._cursorPositions[root.loadedSlug] = contentEditor.cursorPosition;
            if (root.dirty) {
                if (NotesService.debug) console.log("[NoteEditorModal] Persistiendo nota previa antes de abrir nueva:", root.loadedSlug);
                root.performSave();
            }
        }

        // Solo recargar si es una nota distinta que se abre
        if (root.loadedSlug !== incomingSlug) {
            if (NotesService.debug) console.log("[NoteEditorModal] Abriendo nueva nota:", incomingSlug, "Título:", root.noteData.title);
            root.loadedSlug = incomingSlug;
            root.isLoading = true;

            var titleStr = root.noteData.title || "";
            titleInput.text = titleStr;

            var cleanBody = MD.getCleanBody(root.noteData);
            contentEditor.text = cleanBody;

            root._originalTitle = titleStr;
            root._originalBody = cleanBody;
            root.isPinned = !!root.noteData.pinned;
            root.dirty = false;
            root.isLoading = false;

            contentEditor.forceActiveFocus();
            var savedPos = root._cursorPositions[incomingSlug];
            if (savedPos !== undefined && savedPos >= 0 && savedPos <= contentEditor.text.length) {
                contentEditor.cursorPosition = savedPos;
            } else {
                contentEditor.cursorPosition = contentEditor.text.length;
            }
        } else if (!root.dirty && !contentEditor.activeFocus && !titleInput.activeFocus) {
            // Misma nota pero vino una actualización externa y el usuario no está escribiendo
            if (NotesService.debug) console.log("[NoteEditorModal] Sincronización pasiva de nota:", incomingSlug);
            root.isLoading = true;
            var tStr = root.noteData.title || "";
            titleInput.text = tStr;
            var cBody = MD.getCleanBody(root.noteData);
            contentEditor.text = cBody;
            root._originalTitle = tStr;
            root._originalBody = cBody;
            root.isPinned = !!root.noteData.pinned;
            root.isLoading = false;
        }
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

    function performSave(callback) {
        if (!root.loadedSlug) {
            if (typeof callback === "function") callback();
            return;
        }

        var newTitle = titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título");
        var bodyText = contentEditor.text;

        // Si nada cambió en absoluto, NO reescribir ni alterar modified (P0-8)
        if (!root.dirty && newTitle === root._originalTitle && bodyText === root._originalBody) {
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

        if (NotesService.debug) console.log("[NoteEditorModal - performSave] Forzando persistencia directa a disco para:", root.loadedSlug);
        NotesService.queueSave(root.loadedSlug, currentData);
        NotesService.flushPendingSave();

        root._originalTitle = newTitle;
        root._originalBody = bodyText;
        root.dirty = false;
        root.isSaving = false;
        if (typeof callback === "function") callback();
    }

    function requestClose() {
        if (root.loadedSlug) {
            root._cursorPositions[root.loadedSlug] = contentEditor.cursorPosition;
        }
        if (NotesService.debug) console.log("[NoteEditorModal - requestClose] Solicitado cierre, dirty:", root.dirty);
        if (root.dirty) {
            root.performSave();
        } else {
            NotesService.flushPendingSave();
        }
        root.closeRequested();
    }

    // ── Detección y formato con funciones puras (EditorLogic) ─────────────
    function isFormatActive(prefix, suffix) {
        return EL.isInlineFormatActive(contentEditor.text, contentEditor.selectionStart, contentEditor.selectionEnd, prefix, suffix);
    }

    readonly property bool isBoldActive: isFormatActive("**")
    readonly property bool isItalicActive: isFormatActive("*")
    readonly property bool isUnderlineActive: isFormatActive("<u>", "</u>")
    readonly property bool isStrikeActive: isFormatActive("~~")
    readonly property bool isCodeActive: isFormatActive("`")

    function toggleInlineFormat(prefix, suffix) {
        var res = EL.getInlineToggleOps(contentEditor.text, contentEditor.selectionStart, contentEditor.selectionEnd, prefix, suffix);
        if (!res || !res.ops) return;
        for (var i = 0; i < res.ops.length; i++) {
            var op = res.ops[i];
            if (op.type === "remove") {
                contentEditor.remove(op.start, op.end);
            } else if (op.type === "insert") {
                contentEditor.insert(op.pos, op.text);
            }
        }
        if (res.newSelStart !== undefined && res.newSelEnd !== undefined) {
            contentEditor.select(res.newSelStart, res.newSelEnd);
        }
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
            var insertStr = prefix + suffix;
            if (insertStr.length > 0) {
                contentEditor.insert(start, insertStr);
                contentEditor.cursorPosition = start + prefix.length;
            }
        }
        contentEditor.forceActiveFocus();
    }

    function insertLinePrefix(prefix) {
        var res = EL.getLinePrefixOps(contentEditor.text, contentEditor.cursorPosition, prefix);
        if (!res || !res.ops) return;
        for (var i = 0; i < res.ops.length; i++) {
            var op = res.ops[i];
            if (op.type === "remove") {
                contentEditor.remove(op.start, op.end);
            } else if (op.type === "insert") {
                contentEditor.insert(op.pos, op.text);
            }
        }
        if (res.newCursor !== undefined) {
            contentEditor.cursorPosition = res.newCursor;
        }
        contentEditor.forceActiveFocus();
    }

    function _handleSmartTyping(event) {
        // Ctrl+Enter para alternar checkbox
        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                var checkRes = EL.getToggleCheckboxOps(contentEditor.text, contentEditor.cursorPosition);
                if (checkRes && checkRes.ops) {
                    for (var ci = 0; ci < checkRes.ops.length; ci++) {
                        var cop = checkRes.ops[ci];
                        if (cop.type === "remove") contentEditor.remove(cop.start, cop.end);
                        else if (cop.type === "insert") contentEditor.insert(cop.pos, cop.text);
                    }
                    event.accepted = true;
                    return true;
                }
            }
            return false;
        }

        // Tab y Shift+Tab para indentación
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            var isUnindent = (event.key === Qt.Key_Backtab) || !!(event.modifiers & Qt.ShiftModifier);
            var indRes = EL.getIndentOps(contentEditor.text, contentEditor.cursorPosition, isUnindent);
            if (indRes && indRes.ops) {
                for (var ii = 0; ii < indRes.ops.length; ii++) {
                    var iop = indRes.ops[ii];
                    if (iop.type === "remove") contentEditor.remove(iop.start, iop.end);
                    else if (iop.type === "insert") contentEditor.insert(iop.pos, iop.text);
                }
                if (indRes.newCursor !== undefined) contentEditor.cursorPosition = indRes.newCursor;
                event.accepted = true;
                return true;
            }
        }

        // Backspace inteligente en ítem de lista vacío
        if (event.key === Qt.Key_Backspace) {
            var bsRes = EL.getSmartBackspace(contentEditor.text, contentEditor.cursorPosition);
            if (bsRes && bsRes.ops) {
                for (var bi = 0; bi < bsRes.ops.length; bi++) {
                    var bop = bsRes.ops[bi];
                    if (bop.type === "remove") contentEditor.remove(bop.start, bop.end);
                    else if (bop.type === "insert") contentEditor.insert(bop.pos, bop.text);
                }
                if (bsRes.newCursor !== undefined) contentEditor.cursorPosition = bsRes.newCursor;
                event.accepted = true;
                return true;
            }
        }

        // Auto-cierre de pares al seleccionar texto
        if (contentEditor.selectionStart !== contentEditor.selectionEnd && event.text) {
            var pair = EL.getPairAutoClose(event.text);
            if (pair) {
                var s = Math.min(contentEditor.selectionStart, contentEditor.selectionEnd);
                var e = Math.max(contentEditor.selectionStart, contentEditor.selectionEnd);
                contentEditor.insert(e, pair);
                contentEditor.insert(s, event.text);
                contentEditor.select(s + 1, e + 1);
                event.accepted = true;
                return true;
            }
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

    // ── Imágenes y Portapapeles (Fase 5) ──────────────────────────────────────
    function _openImagePicker() {
        imagePickerProc.running = true;
    }

    function _copyAndInsertImage(src) {
        if (!src) return;
        var parts = src.split("/");
        var filename = parts[parts.length - 1];
        var ext = filename.indexOf(".") !== -1 ? filename.substring(filename.lastIndexOf(".")) : ".png";
        var baseSlug = root.loadedSlug || "nota";
        var safeName = baseSlug + "_" + Date.now() + ext;
        var assetsDir = NotesService.notesDir + "/assets";
        var destPath = assetsDir + "/" + safeName;
        var relPath = "assets/" + safeName;

        copyImageProc.pendingRelTag = relPath;
        copyImageProc.pendingAlt = filename;
        copyImageProc.command = ["sh", "-c", 'mkdir -p "$1" && cp "$2" "$3"', "_", assetsDir, src, destPath];
        copyImageProc.running = true;
    }

    function pasteImageFromClipboard() {
        if (!root.loadedSlug) return;
        NotesService.pasteImage(root.loadedSlug, function(relPath) {
            if (relPath) {
                root._insertImageTag(relPath, "imagen");
            }
        });
    }

    // ── _insertImageTag ───────────────────────────────────────────────────────
    function _insertImageTag(src, alt) {
        var altText = alt || "imagen";
        var tag = "![" + altText + "](" + src + ")";
        contentEditor.insert(contentEditor.cursorPosition, "\n" + tag + "\n");
        contentEditor.forceActiveFocus();
    }

    // ── Smart Enter: continuación de listas y salida con doble enter ───────────
    function _handleSmartEnter() {
        var res = EL.getSmartEnter(contentEditor.text, contentEditor.cursorPosition);
        if (!res || !res.ops) return false;
        for (var i = 0; i < res.ops.length; i++) {
            var op = res.ops[i];
            if (op.type === "remove") {
                contentEditor.remove(op.start, op.end);
            } else if (op.type === "insert") {
                contentEditor.insert(op.pos, op.text);
            }
        }
        if (res.newCursor !== undefined) {
            contentEditor.cursorPosition = res.newCursor;
        }
        return true;
    }

    // Atajos de teclado en el editor
    Keys.onPressed: (event) => {
        if ((event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_V) {
            root.pasteImageFromClipboard();
            event.accepted = true;
            return;
        }
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_E) {
            root.isPreviewMode = !root.isPreviewMode;
            if (!root.isPreviewMode) contentEditor.forceActiveFocus();
            event.accepted = true;
            return;
        }
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_QuoteLeft) {
            root.toggleInlineFormat("`", "`");
            event.accepted = true;
            return;
        }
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
                            if (NotesService.debug) console.log("[NoteEditorModal] Clic en botón cerrar");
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
                                root.markDirty();
                            }
                        }

                        onAccepted: {
                            root._confirmTitleRename();
                        }

                        onActiveFocusChanged: {
                            if (!activeFocus) {
                                root._confirmTitleRename();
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
                            if (NotesService.debug) console.log("[NoteEditorModal - pin] Alternado pin en nota, fijada:", root.isPinned);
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
                            if (NotesService.debug) console.log("[NoteEditorModal - delete] Clic en borrar nota, cancelando auto-save y borrando:", slugToDelete);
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
                            color: {
                                if (NotesService.saveState === "error") return "#ff5555";
                                if (NotesService.saveState === "conflict" || root.hasConflict) return "#e5c07b";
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
                                if (NotesService.saveState === "error") return "#ff5555";
                                if (NotesService.saveState === "conflict" || root.hasConflict) return "#e5c07b";
                                return Theme.muted;
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeCaption
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (NotesService.saveState === "error") {
                                NotesService.flushPendingSave();
                            } else {
                                root.performSave();
                            }
                        }
                    }
                }
            }

            // Banner de resolución de conflicto externo (P0-5)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: root.hasConflict ? 36 : 0
                visible: root.hasConflict
                clip: true
                radius: 8
                color: Qt.rgba(0.9, 0.7, 0.2, 0.15)
                border.color: "#e5c07b"
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("notes.editor.conflict_detected", "El archivo fue modificado externamente.")
                        color: "#e5c07b"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption
                        font.bold: true
                    }

                    Rectangle {
                        width: 120; height: 26; radius: 6
                        color: Qt.rgba(1, 1, 1, 0.1)
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("notes.editor.reload_disk", "Recargar disco")
                            color: "white"
                            font.pixelSize: Theme.fontSizeCaption - 1
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var clean = MD.getCleanBody({ body: root.conflictContent });
                                contentEditor.text = clean;
                                root._originalBody = clean;
                                root.dirty = false;
                                root.hasConflict = false;
                                NotesService.saveState = "saved";
                            }
                        }
                    }

                    Rectangle {
                        width: 100; height: 26; radius: 6
                        color: Qt.rgba(1, 0.3, 0.3, 0.2)
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("notes.editor.overwrite_disk", "Sobrescribir")
                            color: "#ff5555"
                            font.pixelSize: Theme.fontSizeCaption - 1
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.hasConflict = false;
                                root.dirty = true;
                                root.performSave();
                            }
                        }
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

                        // 1. Negrita
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "format-bold.svg"
                            tooltipLabel: "Negrita"
                            tooltipShortcut: "Ctrl+B"
                            active: root.isBoldActive
                            onClicked: root.toggleInlineFormat("**", "**")
                        }

                        // 2. Cursiva
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "format-italic.svg"
                            tooltipLabel: "Cursiva"
                            tooltipShortcut: "Ctrl+I"
                            active: root.isItalicActive
                            onClicked: root.toggleInlineFormat("*", "*")
                        }

                        // 3. Subrayado
                        ToolbarButton {
                            textLabel: "U"
                            underlineText: true
                            tooltipLabel: "Subrayado"
                            tooltipShortcut: "Ctrl+U"
                            active: root.isUnderlineActive
                            onClicked: root.toggleInlineFormat("<u>", "</u>")
                        }

                        // 4. Tachado
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "format-strikethrough.svg"
                            tooltipLabel: "Tachado"
                            active: root.isStrikeActive
                            onClicked: root.toggleInlineFormat("~~", "~~")
                        }

                        // 5. Código inline
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "code.svg"
                            tooltipLabel: "Código inline"
                            tooltipShortcut: "Ctrl+`"
                            active: root.isCodeActive
                            onClicked: root.toggleInlineFormat("`", "`")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 6. H1
                        ToolbarButton {
                            textLabel: "H1"
                            tooltipLabel: "Encabezado 1"
                            onClicked: root.insertLinePrefix("# ")
                        }

                        // 7. H2
                        ToolbarButton {
                            textLabel: "H2"
                            tooltipLabel: "Encabezado 2"
                            onClicked: root.insertLinePrefix("## ")
                        }

                        // 8. H3
                        ToolbarButton {
                            textLabel: "H3"
                            tooltipLabel: "Encabezado 3"
                            onClicked: root.insertLinePrefix("### ")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 9. Bullet list
                        ToolbarButton {
                            textLabel: "•"
                            tooltipLabel: "Lista de viñetas"
                            onClicked: root.insertLinePrefix("- ")
                        }

                        // 10. Numbered list
                        ToolbarButton {
                            textLabel: "1."
                            tooltipLabel: "Lista numerada"
                            onClicked: root.insertLinePrefix("1. ")
                        }

                        // 11. Checklist
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "checklist.svg"
                            tooltipLabel: "Lista de tareas"
                            onClicked: root.insertLinePrefix("- [ ] ")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 12. Blockquote
                        ToolbarButton {
                            textLabel: ">"
                            tooltipLabel: "Cita"
                            onClicked: root.insertLinePrefix("> ")
                        }

                        // 13. Code block
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "code-blocks.svg"
                            tooltipLabel: "Bloque de código"
                            onClicked: root.insertSnippet("\n```\n", "\n```\n")
                        }

                        // 14. Table
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "table.svg"
                            tooltipLabel: "Tabla"
                            onClicked: root.insertTable()
                        }

                        // 15. HR
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "horizontal-rule.svg"
                            tooltipLabel: "Línea divisoria"
                            onClicked: root.insertSnippet("\n\n---\n\n", "")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 16. Image
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "image.svg"
                            tooltipLabel: "Insertar imagen"
                            onClicked: root._openImagePicker()
                        }

                        // 17. Link
                        ToolbarButton {
                            iconSource: Theme.iconsPath + "link.svg"
                            tooltipLabel: "Insertar enlace"
                            tooltipShortcut: "Ctrl+K"
                            onClicked: root.insertLink()
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 18. Modo Vista Previa / Edición
                        ToolbarButton {
                            iconSource: Theme.iconsPath + (root.isPreviewMode ? "edit.svg" : "visibility.svg")
                            tooltipLabel: root.isPreviewMode ? "Modo edición" : "Vista previa"
                            tooltipShortcut: "Ctrl+E"
                            active: root.isPreviewMode
                            onClicked: {
                                root.isPreviewMode = !root.isPreviewMode;
                                if (!root.isPreviewMode) contentEditor.forceActiveFocus();
                            }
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
                contentHeight: Math.max(height, (root.isPreviewMode ? markdownPreview.paintedHeight : contentEditor.paintedHeight) + 100)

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
                        if (!root.isPreviewMode) {
                            contentEditor.forceActiveFocus();
                            contentEditor.cursorPosition = contentEditor.text.length;
                        }
                    }
                }

                TextEdit {
                    id: contentEditor
                    visible: !root.isPreviewMode
                    width: editFlickable.width - 24
                    height: Math.max(editFlickable.height - 24, paintedHeight)
                    x: 12
                    y: 12
                    focus: true
                    textFormat: TextEdit.PlainText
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

                // Vista previa de Markdown (Solo lectura)
                TextEdit {
                    id: markdownPreview
                    visible: root.isPreviewMode
                    baseUrl: "file://" + NotesService.notesDir + "/"
                    width: editFlickable.width - 24
                    height: Math.max(editFlickable.height - 24, paintedHeight)
                    x: 12
                    y: 12
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.MarkdownText
                    text: contentEditor.text
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody + 1
                    wrapMode: TextEdit.Wrap
                    selectedTextColor: Theme.text
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                }
            }
        }
    }

    // Menú contextual para el editor (Regla 9 .instrucciones.md)
    ContextMenu {
        id: editorContextMenu
    }

    // Proceso para copiar imagen seleccionada a la carpeta assets/ (Fase 5)
    Process {
        id: copyImageProc
        property string pendingRelTag: ""
        property string pendingAlt: ""
        onExited: exitCode => {
            if (exitCode === 0) {
                root._insertImageTag(copyImageProc.pendingRelTag, copyImageProc.pendingAlt);
            } else {
                console.error("[NoteEditorModal] Error al copiar imagen a assets/ (código " + exitCode + ")");
            }
        }
    }

    // Proceso para seleccionar imagen vía xdg-desktop-portal (Fase 5)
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
}
