// NoteEditorModal.qml — Vista y editor integrado de notas (estilo normal, sin división, sin oscurecer fondo)
import "."
import quickshell 1.0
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

    // ── Guardado desacoplado en segundo plano (NotesService) ──────────────
    function markDirty() {
        if (root.isLoading || !root.loadedSlug) return;
        root.dirty = true;
        var currentData = {
            title: titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título"),
            subtitle: "",
            content: contentEditor.text,
            body: contentEditor.text,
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

            var cleanBody = MD.getCleanBody(root.noteData);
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
            contentEditor.text = MD.getCleanBody(root.noteData);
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

        var currentData = {
            title: titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título"),
            subtitle: "",
            content: contentEditor.text,
            body: contentEditor.text,
            pinned: root.isPinned
        };

        console.log("[NoteEditorModal - performSave] Forzando persistencia directa a disco para:", root.loadedSlug);
        NotesService.queueSave(root.loadedSlug, currentData);
        NotesService.flushPendingSave();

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
        var searchFrom = Math.max(0, mdHint - 10);
        var chunk = md.substring(searchFrom, Math.min(md.length, mdHint + sel.length + 20));
        var localIdx = chunk.indexOf(sel);
        if (localIdx === -1) return null;
        var mdSelStart = searchFrom + localIdx;

        var markerChars = ["*", "~"];
        var raw = "";
        var i = mdSelStart - 1;
        while (i >= 0 && markerChars.indexOf(md[i]) !== -1) { raw = md[i] + raw; i--; }
        var before = raw;

        raw = "";
        var j = mdSelStart + sel.length;
        while (j < md.length && markerChars.indexOf(md[j]) !== -1) { raw += md[j]; j++; }
        var after = raw;

        return { before: before, after: after, mdSelStart: mdSelStart };
    }

    // Detecta si la selección actual tiene el formato `prefix` activo.
    // Funciona con formatos combinados (***text***, ~~**text**~~, etc.)
    function isFormatActive(prefix) {
        if (contentEditor.selectionStart === contentEditor.selectionEnd) return false;
        var sel = contentEditor.selectedText;
        if (!sel) return false;
        var vt = contentEditor.getText(0, contentEditor.length);
        var md = contentEditor.text;
        var mdHint = mapVtToMd(vt, md, contentEditor.selectionStart);
        var wrap = _getWrappingMarkers(md, sel, mdHint);
        if (!wrap) return false;
        var b = wrap.before;

        if (prefix === "**") {
            return b.indexOf("**") !== -1;
        } else if (prefix === "*") {
            // Italic: contar asteriscos — impar significa italic está activo (1 o 3)
            var stars = 0;
            for (var k = 0; k < b.length; k++) { if (b[k] === "*") stars++; }
            return (stars % 2) === 1;
        } else if (prefix === "~~") {
            return b.indexOf("~~") !== -1;
        }
        return false;
    }

    readonly property bool isBoldActive: contentEditor.selectionStart !== contentEditor.selectionEnd && isFormatActive("**")
    readonly property bool isItalicActive: contentEditor.selectionStart !== contentEditor.selectionEnd && isFormatActive("*")
    readonly property bool isStrikeActive: contentEditor.selectionStart !== contentEditor.selectionEnd && isFormatActive("~~")

    // ── Alternar formato inline — soporta combinaciones ───────────────────
    // Agrega o quita SOLO el marcador solicitado, preservando los otros.
    // Ej: `***texto***` + toggle Bold → `*texto*`  (queda italic)
    //     `*texto*`     + toggle Bold → `***texto***` (bold + italic)
    function toggleInlineFormat(prefix, suffix) {
        if (contentEditor.selectionStart === contentEditor.selectionEnd) return;
        var sel = contentEditor.selectedText;
        if (!sel) return;

        var vt     = contentEditor.getText(0, contentEditor.length);
        var md     = contentEditor.text;
        var vtStart = contentEditor.selectionStart;
        var mdHint  = mapVtToMd(vt, md, vtStart);
        var wrap    = _getWrappingMarkers(md, sel, mdHint);

        if (!wrap) {
            // Fallback: insert/remove simple sin markers existentes
            var s = contentEditor.selectionStart;
            var e = contentEditor.selectionEnd;
            contentEditor.remove(s, e);
            contentEditor.insert(s, prefix + sel + suffix);
            contentEditor.select(s, s + sel.length);
            contentEditor.forceActiveFocus();
            return;
        }

        var curBefore   = wrap.before;
        var curAfter    = wrap.after;
        var mdSelStart  = wrap.mdSelStart;
        var active      = isFormatActive(prefix);

        var newBefore, newAfter;
        if (active) {
            // Quitar solo el marcador de este formato
            newBefore = curBefore.replace(prefix, "");
            newAfter  = curAfter.replace(suffix, "");
        } else {
            // Añadir al exterior (~~**text**~~ es más compatible que **~~text~~**)
            newBefore = prefix + curBefore;
            newAfter  = curAfter + suffix;
        }

        var mdRangeStart = mdSelStart - curBefore.length;
        var mdRangeEnd   = mdSelStart + sel.length + curAfter.length;
        var newMd = md.substring(0, mdRangeStart) + newBefore + sel + newAfter + md.substring(mdRangeEnd);

        contentEditor.text = newMd;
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

    // Atajos de teclado en el editor
    Keys.onPressed: (event) => {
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
                height: 38
                radius: 10
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
                opacity: root.isExpanded ? 1.0 : 0.0
                visible: opacity > 0.0

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 4

                    // Botón Negrita (Bold)
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: root.isBoldActive
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                            : (bMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "format-bold.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: root.isBoldActive
                                    ? Theme.accent
                                    : (bMa.containsMouse ? Theme.accent : Theme.text)
                            }
                        }
                        MouseArea {
                            id: bMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleInlineFormat("**", "**")
                        }
                    }

                    // Botón Cursiva (Italic)
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: root.isItalicActive
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                            : (iMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "format-italic.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: root.isItalicActive
                                    ? Theme.accent
                                    : (iMa.containsMouse ? Theme.accent : Theme.text)
                            }
                        }
                        MouseArea {
                            id: iMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleInlineFormat("*", "*")
                        }
                    }

                    // Botón Tachado (Strikethrough)
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: root.isStrikeActive
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                            : (sMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "format-strikethrough.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: root.isStrikeActive
                                    ? Theme.accent
                                    : (sMa.containsMouse ? Theme.accent : Theme.text)
                            }
                        }
                        MouseArea {
                            id: sMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleInlineFormat("~~", "~~")
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 18
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // Botón Checklist (- [ ])
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: chMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "checklist.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: chMa.containsMouse ? Theme.accent : Theme.text
                            }
                        }
                        MouseArea {
                            id: chMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertSnippet("\n- [ ] ", "")
                        }
                    }

                    // Botón Bloque de Código (```)
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: cdMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "code-blocks.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: cdMa.containsMouse ? Theme.accent : Theme.text
                            }
                        }
                        MouseArea {
                            id: cdMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertSnippet("\n```\n", "\n```\n")
                        }
                    }

                    // Botón Línea divisoria (---)
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: hrMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "horizontal-rule.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: hrMa.containsMouse ? Theme.accent : Theme.text
                            }
                        }
                        MouseArea {
                            id: hrMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertSnippet("\n\n---\n\n", "")
                        }
                    }

                    // Separador (oculto temporalmente)
                    Rectangle {
                        width: 1
                        height: 18
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                        visible: false
                    }

                    // Botón Pegar Imagen del Portapapeles (desactivado temporalmente a petición)
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        visible: false
                        color: imgMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "image.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: imgMa.containsMouse ? Theme.accent : Theme.text
                            }
                        }
                        MouseArea {
                            id: imgMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.noteData && (root.noteData.slug || root.noteData.id)) {
                                    root.pasteImageRequested(root.noteData.slug || root.noteData.id, function(tag) {
                                        if (tag) {
                                            root.insertSnippet("\n" + tag + "\n", "", "");
                                        }
                                    });
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: I18n.t("notes.editor.shortcuts_hint", "Ctrl+B Negrita • Ctrl+I Cursiva • Ctrl+S Guardar")
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption - 1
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
}
