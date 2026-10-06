// NoteEditorModal.qml — Editor completo de notas Markdown con edición y vista previa en tiempo real
import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Item {
    id: root

    property var noteData: null
    property string mode: "split" // "edit" | "split" | "preview"
    property bool isPinned: false
    property bool dirty: false
    property bool isLoading: false
    property bool isSaving: false

    signal closeRequested()
    signal saveRequested(var data, var callback)
    signal deleteRequested(string slug)
    signal pasteImageRequested(string slug, var callback)

    // ── Sincronización al cambiar la nota activa ───────────────────────────
    onNoteDataChanged: {
        if (!root.noteData) return;
        root.isLoading = true;
        titleInput.text = root.noteData.title || "";
        subtitleInput.text = root.noteData.subtitle || "";
        contentEditor.text = root.noteData.content || root.noteData.body || "";
        root.isPinned = !!root.noteData.pinned;
        root.dirty = false;
        root.isLoading = false;
        contentEditor.forceActiveFocus();
    }

    // ── Guardado automático debounced ─────────────────────────────────────
    Timer {
        id: autoSaveTimer
        interval: 750
        repeat: false
        onTriggered: root.performSave()
    }

    function performSave(callback) {
        if (!root.noteData || root.isLoading) return;
        root.isSaving = true;

        var updated = Object.assign({}, root.noteData, {
            title: titleInput.text.trim() || I18n.t("notes.card.untitled", "Sin título"),
            subtitle: subtitleInput.text.trim(),
            content: contentEditor.text,
            body: contentEditor.text,
            pinned: root.isPinned
        });

        root.saveRequested(updated, function() {
            root.dirty = false;
            root.isSaving = false;
            if (typeof callback === "function") callback();
        });
    }

    function requestClose() {
        if (root.dirty) {
            root.performSave(function() {
                root.closeRequested();
            });
        } else {
            root.closeRequested();
        }
    }

    // ── Inserción de snippets Markdown en la posición del cursor ──────────
    function insertSnippet(prefix, suffix, placeholder) {
        var start = contentEditor.selectionStart;
        var end = contentEditor.selectionEnd;
        var currentText = contentEditor.text;

        if (start !== end) {
            var selected = currentText.substring(start, end);
            var replacement = prefix + selected + suffix;
            contentEditor.remove(start, end);
            contentEditor.insert(start, replacement);
            contentEditor.select(start + prefix.length, start + prefix.length + selected.length);
        } else {
            var ph = placeholder || "";
            var insertStr = prefix + ph + suffix;
            contentEditor.insert(start, insertStr);
            contentEditor.cursorPosition = start + prefix.length + ph.length;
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
            root.insertSnippet("**", "**", "texto");
        } else if (event.key === Qt.Key_I && (event.modifiers & Qt.ControlModifier)) {
            event.accepted = true;
            root.insertSnippet("*", "*", "texto");
        }
    }

    // ── Fondo semitransparente con desenfoque ───────────────────────────────
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)

        MouseArea {
            anchors.fill: parent
            onClicked: root.requestClose()
        }
    }

    // ── Tarjeta modal de edición ───────────────────────────────────────────
    Rectangle {
        id: modalContainer
        anchors.fill: parent
        anchors.margins: 16
        radius: 18

        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.98)
        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
        border.width: 1

        // Prevenir que clics dentro cierren el modal
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // ── Barra de herramientas superior ────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                // Botón volver / cerrar
                Rectangle {
                    width: 34
                    height: 34
                    radius: 10
                    color: backBtnMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)

                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(18, 18)
                    }

                    MouseArea {
                        id: backBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.requestClose()
                    }
                }

                // Título y subtítulo editables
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
                            if (!root.isLoading) {
                                root.dirty = true;
                                autoSaveTimer.restart();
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

                    TextInput {
                        id: subtitleInput
                        Layout.fillWidth: true
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBodySecondary
                        selectByMouse: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                        selectedTextColor: Theme.text
                        cursorDelegate: Component {
                            Rectangle {
                                width: 2.5
                                radius: 1.25
                                color: Theme.accent
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("notes.editor.subtitle_placeholder", "Subtítulo o descripción breve...")
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.3)
                            font: parent.font
                            visible: !parent.text && !parent.activeFocus
                        }

                        onTextChanged: {
                            if (!root.isLoading) {
                                root.dirty = true;
                                autoSaveTimer.restart();
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    subtitleInput.forceActiveFocus();
                                    editorContextMenu.open(parent);
                                }
                            }
                        }
                    }
                }

                // ── Selector segmentado de modo (Editar | Dividido | Previsualizar) ──
                Rectangle {
                    height: 34
                    radius: 9
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                    border.width: 1

                    Layout.preferredWidth: 250

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 3
                        spacing: 2

                        // Opción Editar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            color: root.mode === "edit" ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : "transparent"

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 4

                                Image {
                                    width: 14
                                    height: 14
                                    source: Theme.iconsPath + "edit-note.svg"
                                    sourceSize: Qt.size(14, 14)
                                }

                                Text {
                                    text: I18n.t("notes.editor.mode_edit", "Editar")
                                    color: root.mode === "edit" ? Theme.text : Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeCaption
                                    font.bold: root.mode === "edit"
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.mode = "edit"
                            }
                        }

                        // Opción Dividido
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            color: root.mode === "split" ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : "transparent"

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 4

                                Image {
                                    width: 14
                                    height: 14
                                    source: Theme.iconsPath + "code-blocks.svg"
                                    sourceSize: Qt.size(14, 14)
                                }

                                Text {
                                    text: I18n.t("notes.editor.mode_split", "Dividido")
                                    color: root.mode === "split" ? Theme.text : Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeCaption
                                    font.bold: root.mode === "split"
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.mode = "split"
                            }
                        }

                        // Opción Vista Previa
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            color: root.mode === "preview" ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : "transparent"

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 4

                                Image {
                                    width: 14
                                    height: 14
                                    source: Theme.iconsPath + "sticky-note-2.svg"
                                    sourceSize: Qt.size(14, 14)
                                }

                                Text {
                                    text: I18n.t("notes.editor.mode_preview", "Vista")
                                    color: root.mode === "preview" ? Theme.text : Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeCaption
                                    font.bold: root.mode === "preview"
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.mode = "preview"
                            }
                        }
                    }
                }

                // Botón Fijar
                Rectangle {
                    width: 34
                    height: 34
                    radius: 10
                    color: root.isPinned
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                        : (pinBtnMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) : "transparent")

                    Image {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: Theme.iconsPath + "push-pin.svg"
                        sourceSize: Qt.size(16, 16)
                    }

                    MouseArea {
                        id: pinBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.isPinned = !root.isPinned;
                            root.dirty = true;
                            autoSaveTimer.restart();
                        }
                    }
                }

                // Botón Borrar
                Rectangle {
                    width: 34
                    height: 34
                    radius: 10
                    color: delBtnMa.containsMouse ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.2) : "transparent"

                    Image {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: Theme.iconsPath + "delete.svg"
                        sourceSize: Qt.size(16, 16)
                    }

                    MouseArea {
                        id: delBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.noteData && root.noteData.slug) {
                                root.deleteRequested(root.noteData.slug);
                            }
                        }
                    }
                }

                // Indicador de estado de guardado
                Rectangle {
                    height: 30
                    radius: 15
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                    Layout.preferredWidth: saveStatusRow.implicitWidth + 20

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
                visible: root.mode !== "preview"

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
                        color: bMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "format-bold.svg"
                            sourceSize: Qt.size(16, 16)
                        }
                        MouseArea {
                            id: bMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertSnippet("**", "**", "texto en negrita")
                        }
                    }

                    // Botón Cursiva (Italic)
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: iMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "format-italic.svg"
                            sourceSize: Qt.size(16, 16)
                        }
                        MouseArea {
                            id: iMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertSnippet("*", "*", "texto en cursiva")
                        }
                    }

                    // Botón Tachado (Strikethrough)
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: sMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "format-strikethrough.svg"
                            sourceSize: Qt.size(16, 16)
                        }
                        MouseArea {
                            id: sMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertSnippet("~~", "~~", "texto tachado")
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
                        }
                        MouseArea {
                            id: chMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertSnippet("\n- [ ] ", "", "nueva tarea")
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
                        }
                        MouseArea {
                            id: cdMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertSnippet("\n```\n", "\n```\n", "código aquí")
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
                        }
                        MouseArea {
                            id: hrMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertSnippet("\n\n---\n\n", "", "")
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 18
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // Botón Pegar Imagen del Portapapeles
                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: imgMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "image.svg"
                            sourceSize: Qt.size(16, 16)
                        }
                        MouseArea {
                            id: imgMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.noteData && root.noteData.slug) {
                                    root.pasteImageRequested(root.noteData.slug, function(tag) {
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
            }

            // ── Área de contenido: Editor y/o Vista Previa ─────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                // Editor de texto Markdown
                Flickable {
                    id: editFlickable
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    visible: root.mode !== "preview"

                    contentWidth: width
                    contentHeight: contentEditor.paintedHeight + 60

                    function ensureVisible(r) {
                        if (contentX >= r.x)
                            contentX = r.x;
                        else if (contentX + width <= r.x + r.width)
                            contentX = r.x + r.width - width;
                        if (contentY >= r.y)
                            contentY = r.y;
                        else if (contentY + height <= r.y + r.height)
                            contentY = r.y + r.height - height;
                    }

                    TextEdit {
                        id: contentEditor
                        width: editFlickable.width - 24
                        x: 12
                        y: 12
                        color: Theme.text
                        font.family: Theme.fontFamilyMonospace
                        font.pixelSize: Theme.fontSizeBody
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                        selectedTextColor: Theme.text
                        cursorDelegate: Component {
                            Rectangle {
                                width: 2
                                radius: 1
                                color: Theme.accent
                            }
                        }

                        onCursorRectangleChanged: editFlickable.ensureVisible(cursorRectangle)

                        onTextChanged: {
                            if (!root.isLoading) {
                                root.dirty = true;
                                autoSaveTimer.restart();
                            }
                        }

                        // Placeholder
                        Text {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            text: I18n.t("notes.editor.placeholder", "Escribe aquí en formato Markdown...\n\nSoporta encabezados (# H1), tareas (- [ ]), negrita (**negrita**), tablas y más.")
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.28)
                            font: parent.font
                            visible: !parent.text && !parent.activeFocus
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    contentEditor.forceActiveFocus();
                                    editorContextMenu.open(parent);
                                }
                            }
                        }
                    }
                }

                // Divisor central en modo Dividido
                Rectangle {
                    Layout.fillHeight: true
                    width: 1
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                    visible: root.mode === "split"
                }

                // Previsualización interactiva de Markdown
                Flickable {
                    id: previewFlickable
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    visible: root.mode !== "edit"

                    contentWidth: width
                    contentHeight: previewText.paintedHeight + 60

                    Text {
                        id: previewText
                        width: previewFlickable.width - 24
                        x: 12
                        y: 12
                        textFormat: Text.MarkdownText
                        text: contentEditor.text !== "" ? contentEditor.text : "*" + I18n.t("notes.editor.empty_preview", "Sin contenido para previsualizar") + "*"
                        baseUrl: "file://" + NotesConfig.resolveNotesDir() + "/" + (root.noteData && root.noteData.isFolderNote ? root.noteData.slug + "/" : "")
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody + 1
                        lineHeight: 1.35
                        wrapMode: Text.Wrap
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
