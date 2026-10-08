// NoteEditorModal.qml — Vista y editor de notas basado en bloques
import "."
import quickshell 1.0
import Quickshell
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

    property string _originalTitle: ""
    property string _originalBody: ""
    property string _currentBody: ""
    property bool _originalPinned: false
    property bool hasConflict: false
    property string conflictContent: ""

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
        root.dirty = true;
        autoSaveTimer.restart();
    }

    Component.onDestruction: {
        if (root.loadedSlug) {
            if (blockEditor.activeBlockBid !== -1) {
                blockEditor.confirmActiveBlock();
            }
            root._currentBody = blockEditor.getMarkdown();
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
            if (blockEditor.activeBlockBid !== -1) {
                blockEditor.confirmActiveBlock();
            }
            root._currentBody = blockEditor.getMarkdown();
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
                var currentEditorMd = blockEditor ? blockEditor.getMarkdown() : root._currentBody;
                var hasLocalChanges = root.dirty || (currentEditorMd !== root._originalBody);
                if (!hasLocalChanges) {
                    var savedContentY = blockEditor ? blockEditor.contentY : 0;
                    var savedBid = blockEditor ? blockEditor.activeBlockBid : -1;
                    root._originalBody = incomingClean;
                    root._currentBody = incomingClean;
                    root._originalTitle = root.noteData.title || "";
                    titleInput.text = root._originalTitle;
                    root.isPinned = !!root.noteData.pinned;
                    if (blockEditor) {
                        blockEditor.loadMarkdown(incomingClean);
                        Qt.callLater(() => {
                            if (blockEditor) {
                                blockEditor.contentY = savedContentY;
                                if (savedBid !== -1) blockEditor.activeBlockBid = savedBid;
                            }
                        });
                    }
                } else {
                    root.hasConflict = true;
                    root.conflictContent = root.noteData.content || root.noteData.body || incomingClean;
                    NotesService.saveState = "conflict";
                }
            }
            return;
        }

        if (root.loadedSlug && root.dirty) {
            if (NotesService.debug) console.log("[NoteEditorModal] Persistiendo nota previa antes de abrir nueva:", root.loadedSlug);
            root.performSave();
        }

        if (NotesService.debug) console.log("[NoteEditorModal] Abriendo nueva nota:", incomingSlug, "Título:", root.noteData.title);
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

        root._currentBody = blockEditor.getMarkdown();

        var newTitle = titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título");
        var bodyText = root._currentBody;

        if (!force && !root.dirty && root.isPinned === root._originalPinned && newTitle === root._originalTitle && bodyText === root._originalBody) {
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

        if (NotesService.debug) console.log("[NoteEditorModal - performSave] Forzando persistencia a disco:", root.loadedSlug);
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
        if (blockEditor.activeBlockBid !== -1) {
            blockEditor.confirmActiveBlock();
        }
        root._currentBody = blockEditor.getMarkdown();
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

    // ── Atajos de teclado en el editor (Fase 1: tabla unificada de atajos) ─────
    Keys.onPressed: (event) => {
        var isCtrl = !!(event.modifiers & Qt.ControlModifier);
        var isShift = !!(event.modifiers & Qt.ShiftModifier);
        var isAlt = !!(event.modifiers & Qt.AltModifier);

        // Escape: Si hay bloque en edición, confirma; si no, cierra la nota
        if (event.key === Qt.Key_Escape) {
            event.accepted = true;
            if (blockEditor.activeBlockBid !== -1) {
                blockEditor.confirmActiveBlock();
            } else {
                root.requestClose();
            }
            return;
        }

        // Atajos con Ctrl + Shift
        if (isCtrl && isShift && !isAlt) {
            if (event.key === Qt.Key_Z) {
                blockEditor.redo();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_X) {
                blockEditor.applyAction("strike");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_8) {
                blockEditor.applyAction("bullet_list");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_7) {
                blockEditor.applyAction("ordered_list");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_9) {
                blockEditor.applyAction("task_list");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Q) {
                blockEditor.applyAction("quote");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_E) {
                blockEditor.applyAction("code_block");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_T) {
                blockEditor.applyAction("table");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_H) {
                blockEditor.applyAction("hr");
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
                blockEditor.applyAction("h1");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_2) {
                blockEditor.applyAction("h2");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_3) {
                blockEditor.applyAction("h3");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_4) {
                blockEditor.applyAction("h4");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_5) {
                blockEditor.applyAction("h5");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_6) {
                blockEditor.applyAction("h6");
                event.accepted = true;
                return;
            }
        }

        // Atajos con Ctrl solo
        if (isCtrl && !isShift && !isAlt) {
            if (event.key === Qt.Key_S) {
                event.accepted = true;
                root.performSave(null, true);
                return;
            }
            if (event.key === Qt.Key_Z) {
                blockEditor.undo();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Y) {
                blockEditor.redo();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_B) {
                blockEditor.applyAction("bold");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_I) {
                blockEditor.applyAction("italic");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_U) {
                blockEditor.applyAction("underline");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_H) {
                blockEditor.applyAction("highlight");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_K) {
                blockEditor.applyAction("link");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_E || event.key === Qt.Key_QuoteLeft) {
                blockEditor.applyAction("inline_code");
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
                                root.markDirty();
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
                            onClicked: blockEditor.applyAction("bold")
                        }

                        // 2. Cursiva
                        ToolbarButton {
                            actionId: "italic"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "format-italic.svg"
                            onClicked: blockEditor.applyAction("italic")
                        }

                        // 3. Subrayado
                        ToolbarButton {
                            actionId: "underline"
                            tooltipLayer: tooltipLayer
                            textLabel: "U"
                            underlineText: true
                            onClicked: blockEditor.applyAction("underline")
                        }

                        // 4. Tachado
                        ToolbarButton {
                            actionId: "strike"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "format-strikethrough.svg"
                            onClicked: blockEditor.applyAction("strike")
                        }

                        // 5. Resaltado
                        ToolbarButton {
                            actionId: "highlight"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "format-highlight.svg"
                            onClicked: blockEditor.applyAction("highlight")
                        }

                        // 6. Código inline
                        ToolbarButton {
                            actionId: "inline_code"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "code.svg"
                            onClicked: blockEditor.applyAction("inline_code")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 6. H1
                        ToolbarButton {
                            actionId: "h1"
                            tooltipLayer: tooltipLayer
                            textLabel: "H1"
                            onClicked: blockEditor.applyAction("h1")
                        }

                        // 7. H2
                        ToolbarButton {
                            actionId: "h2"
                            tooltipLayer: tooltipLayer
                            textLabel: "H2"
                            onClicked: blockEditor.applyAction("h2")
                        }

                        // 8. H3
                        ToolbarButton {
                            actionId: "h3"
                            tooltipLayer: tooltipLayer
                            textLabel: "H3"
                            onClicked: blockEditor.applyAction("h3")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 9. Bullet list
                        ToolbarButton {
                            actionId: "bullet_list"
                            tooltipLayer: tooltipLayer
                            textLabel: "•"
                            onClicked: blockEditor.applyAction("bullet_list")
                        }

                        // 10. Numbered list
                        ToolbarButton {
                            actionId: "ordered_list"
                            tooltipLayer: tooltipLayer
                            textLabel: "1."
                            onClicked: blockEditor.applyAction("ordered_list")
                        }

                        // 11. Checklist
                        ToolbarButton {
                            actionId: "task_list"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "checklist.svg"
                            onClicked: blockEditor.applyAction("task_list")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 12. Blockquote
                        ToolbarButton {
                            actionId: "quote"
                            tooltipLayer: tooltipLayer
                            textLabel: ">"
                            onClicked: blockEditor.applyAction("quote")
                        }

                        // 13. Code block
                        ToolbarButton {
                            actionId: "code_block"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "code-blocks.svg"
                            onClicked: blockEditor.applyAction("code_block")
                        }

                        // 14. Table
                        ToolbarButton {
                            actionId: "table"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "table.svg"
                            onClicked: blockEditor.applyAction("table")
                        }

                        // 15. HR
                        ToolbarButton {
                            actionId: "hr"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "horizontal-rule.svg"
                            onClicked: blockEditor.applyAction("hr")
                        }

                        Rectangle { width: 1; height: 18; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                        // 16. Image
                        ToolbarButton {
                            id: imgToolbarBtn
                            actionId: "image"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "image.svg"
                            onClicked: imageMenuPopup.visible = !imageMenuPopup.visible
                        }

                        // 17. Link
                        ToolbarButton {
                            actionId: "link"
                            tooltipLayer: tooltipLayer
                            iconSource: Theme.iconsPath + "link.svg"
                            onClicked: blockEditor.applyAction("link")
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

            // Línea divisoria
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                opacity: root.isExpanded ? 1.0 : 0.0
                visible: opacity > 0.0
            }

            // ── Área de edición principal por bloques ──────────────────────
            BlockEditor {
                id: blockEditor
                Layout.fillWidth: true
                Layout.fillHeight: true
                contextMenu: editorContextMenu
                onContentYChanged: tooltipLayer.hideTooltip()

                onMarkdownEdited: (newMd) => {
                    root._currentBody = newMd;
                    root.markDirty();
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

        // Menú emergente de inserción de imagen (Fase 8)
        Rectangle {
            id: imageMenuPopup
            visible: false
            z: 200
            width: 190
            height: imageMenuCol.implicitHeight + 12
            radius: 8
            color: Theme.surfaceContainerHighest || Qt.rgba(0.12, 0.12, 0.18, 0.98)
            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
            border.width: 1

            x: Math.max(0, toolbarRect.x + toolbarRect.width - width)
            y: toolbarRect.y + toolbarRect.height + 4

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
                            imageMenuPopup.visible = false;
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
                            imageMenuPopup.visible = false;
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

    // Capa única no recortada de tooltips para botones de barra y encabezado (Fase 1)
    EditorTooltipLayer {
        id: tooltipLayer
    }
}
