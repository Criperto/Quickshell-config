// NoteEditorModal.qml — Vista y editor integrado de notas (estilo normal, sin división, sin oscurecer fondo)
import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Item {
    id: root

    property var noteData: null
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

        // Cargar únicamente el cuerpo limpio, garantizando que NUNCA aparezca frontmatter YAML
        var cleanBody = (root.noteData.body !== undefined && root.noteData.body !== null)
            ? root.noteData.body
            : (root.noteData.content || "");

        while (true) {
            var m = cleanBody.match(/^---\s*\r?\n([\s\S]*?)\r?\n---\s*\r?\n([\s\S]*)$/);
            if (m) {
                cleanBody = m[2];
            } else {
                break;
            }
        }

        contentEditor.text = cleanBody;
        root.isPinned = !!root.noteData.pinned;
        root.dirty = false;
        root.isLoading = false;
        contentEditor.forceActiveFocus();
    }

    // ── Guardado automático debounced ─────────────────────────────────────
    Timer {
        id: autoSaveTimer
        interval: 600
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

    // ── Fondo transparente sin oscurecer la ventana ───────────────────────
    Rectangle {
        anchors.fill: parent
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            onClicked: root.requestClose()
        }
    }

    // ── Contenedor de la nota: transparencia nativa de la ventana ────────
    Item {
        id: modalContainer
        anchors.fill: parent

        // Prevenir que clics dentro cierren la tarjeta
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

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
                        onClicked: root.requestClose()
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

                // Botón Fijar
                Rectangle {
                    width: 34
                    height: 34
                    radius: 10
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
                            if (root.noteData && (root.noteData.slug || root.noteData.id)) {
                                root.deleteRequested(root.noteData.slug || root.noteData.id);
                            }
                        }
                    }
                }

                // Indicador de estado de guardado
                Rectangle {
                    height: 30
                    radius: 15
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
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
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: bMa.containsMouse ? Theme.accent : Theme.text
                            }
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
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: iMa.containsMouse ? Theme.accent : Theme.text
                            }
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
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: sMa.containsMouse ? Theme.accent : Theme.text
                            }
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
            }

            // ── Área de edición principal (Vista normal unificada y editable) ─────
            Flickable {
                id: editFlickable
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds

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
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody + 1
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                    selectedTextColor: Theme.text
                    cursorDelegate: Component {
                        Rectangle {
                            width: 2.5
                            radius: 1.25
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
                        text: I18n.t("notes.editor.placeholder", "Escribe aquí tu nota...")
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
        }
    }

    // Menú contextual para el editor (Regla 9 .instrucciones.md)
    ContextMenu {
        id: editorContextMenu
    }
}
