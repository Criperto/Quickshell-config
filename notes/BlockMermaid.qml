import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import quickshell 1.0
import "Inline.js" as Inline
import "MermaidParser.js" as MermaidParser
import "."

Rectangle {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null
    property bool copiedRecently: false
    property bool isSelected: false
    property bool inViewportChunk: true

    readonly property string pureCodeText: {
        if (!blockData || !blockData.raw) return "";
        var lines = blockData.raw.split("\n");
        if (lines.length >= 2 && /^[ \t]*(`{3,}|~{3,})/.test(lines[0])) {
            lines.shift();
            if (lines.length > 0 && /^[ \t]*(`{3,}|~{3,})[ \t]*$/.test(lines[lines.length - 1])) {
                lines.pop();
            }
        }
        return lines.join("\n");
    }

    readonly property string diagramType: {
        var d = MermaidParser.detect(pureCodeText);
        return d.type || "mermaid";
    }

    implicitWidth: parent ? parent.width : 400
    implicitHeight: {
        var base = headerRow.height + 24;
        if (root.isEditing) {
            return base + mermaidView.implicitHeight + editInput.paintedHeight + 40;
        }
        return base + mermaidView.implicitHeight;
    }

    radius: 10
    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
    border.color: (root.isEditing || root.isSelected) ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
    border.width: (root.isEditing || root.isSelected) ? 1.5 : 1

    property bool _syncingModel: false

    function _syncTextFromModel() {
        if (!editInput || !root.blockData) return;
        _syncingModel = true;
        var targetText = root.blockData.raw || "";
        if (editInput.text !== targetText) {
            editInput.text = targetText;
        }
        _syncingModel = false;
    }

    function selectRange(start, end) {
        if (!editInput) return;
        _syncTextFromModel();
        var s = Math.max(0, Math.min(editInput.length, Math.min(start, end)));
        var e = Math.max(0, Math.min(editInput.length, Math.max(start, end)));
        editInput.select(s, e);
    }

    function selectAllText() {
        if (!editInput) return;
        _syncTextFromModel();
        editInput.selectAll();
    }

    function clearTextSelection() {
        if (!editInput) return;
        editInput.deselect();
    }

    function getCharPosAt(lx, ly) {
        if (!editInput) return 0;
        return editInput.positionAt(lx, ly);
    }

    function getTextLength() {
        if (!editInput) return 0;
        return editInput.length;
    }

    function getSelectedText() {
        if (!editInput) return "";
        return editInput.selectedText;
    }

    function getTextContent() {
        if (!editInput) return "";
        return Inline.plainText(editInput);
    }

    function deleteSelectedText() {
        if (!editInput) return;
        var s = editInput.selectionStart;
        var e = editInput.selectionEnd;
        if (s !== e) {
            editInput.remove(s, e);
        }
    }

    onBlockDataChanged: {
        if (!root.isEditing) _syncTextFromModel();
    }

    onIsEditingChanged: {
        if (root.isEditing) {
            _syncTextFromModel();
        }
    }

    Component.onCompleted: {
        if (root.isEditing) _syncTextFromModel();
    }

    function getRaw() {
        if (root.isEditing && editInput) {
            return Inline.plainText(editInput);
        }
        return root.blockData ? (root.blockData.raw || "") : "";
    }

    function getTextEdit() {
        return editInput;
    }

    function focusInput(cursorPos) {
        if (editInput) {
            _syncTextFromModel();
            editInput.forceActiveFocus();
            if (editInput.selectionStart !== editInput.selectionEnd) return;
            if (typeof cursorPos === "object" && cursorPos !== null && typeof cursorPos.x === "number") {
                editInput.cursorPosition = editInput.positionAt(cursorPos.x, cursorPos.y);
            } else if (cursorPos !== undefined && cursorPos >= 0) {
                editInput.cursorPosition = Math.min(editInput.text.length, cursorPos);
            } else {
                editInput.cursorPosition = editInput.text.length;
            }
        }
    }

    Timer {
        id: copiedTimer
        interval: 1600
        onTriggered: root.copiedRecently = false
    }

    Column {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // Cabecera superior con insignia de tipo y botones de acción
        RowLayout {
            id: headerRow
            width: parent.width
            height: 24

            RowLayout {
                spacing: 6
                Layout.fillWidth: true

                Image {
                    width: 14; height: 14
                    source: Theme.iconsPath + "diagram.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }

                Text {
                    text: "mermaid · " + root.diagramType
                    color: Theme.muted
                    font.family: "monospace"
                    font.pixelSize: EditorMetrics.caption
                }
            }

            // Botón Editar / Confirmar
            Rectangle {
                width: editBtnRow.implicitWidth + 12
                height: 22
                radius: 6
                color: editMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)

                RowLayout {
                    id: editBtnRow
                    anchors.centerIn: parent
                    spacing: 4

                    Image {
                        width: 12; height: 12
                        source: Theme.iconsPath + (root.isEditing ? "check.svg" : "edit.svg")
                        sourceSize: Qt.size(12, 12)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.isEditing ? Theme.accent : Theme.muted
                        }
                    }

                    Text {
                        text: root.isEditing ? I18n.t("notes.mermaid.done", "Listo") : I18n.t("notes.mermaid.edit", "Editar")
                        color: root.isEditing ? Theme.accent : Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: EditorMetrics.fs(Theme.fontSizeCaption - 1)
                    }
                }

                MouseArea {
                    id: editMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.isEditing) {
                            if (root.editor) root.editor.confirmActiveBlock();
                        } else {
                            if (root.editor && root.blockData) {
                                root.editor.requestEditBlock(root.blockData.bid);
                            }
                        }
                    }
                }
            }

            // Botón Copiar código
            Rectangle {
                width: copyRow.implicitWidth + 12
                height: 22
                radius: 6
                color: copyMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)

                RowLayout {
                    id: copyRow
                    anchors.centerIn: parent
                    spacing: 4

                    Image {
                        width: 12; height: 12
                        source: Theme.iconsPath + (root.copiedRecently ? "check.svg" : "content-copy.svg")
                        sourceSize: Qt.size(12, 12)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.copiedRecently ? Theme.success : Theme.muted
                        }
                    }

                    Text {
                        text: root.copiedRecently ? I18n.t("notes.editor.copied", "Copiado") : I18n.t("notes.editor.copy", "Copiar")
                        color: root.copiedRecently ? Theme.success : Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: EditorMetrics.fs(Theme.fontSizeCaption - 1)
                    }
                }

                MouseArea {
                    id: copyMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.editor && typeof root.editor.copyText === "function") {
                            root.editor.copyText(root.pureCodeText);
                        } else {
                            Quickshell.execDetached(["wl-copy", "--", root.pureCodeText]);
                        }
                        root.copiedRecently = true;
                        copiedTimer.restart();
                    }
                }
            }

            // Botón Eliminar diagrama
            Rectangle {
                width: 22
                height: 22
                radius: 6
                color: delMa.containsMouse ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.2) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)

                Image {
                    anchors.centerIn: parent
                    width: 12; height: 12
                    source: Theme.iconsPath + "delete.svg"
                    sourceSize: Qt.size(12, 12)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: delMa.containsMouse ? Theme.danger : Theme.muted
                    }
                }

                MouseArea {
                    id: delMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.editor && root.blockData && typeof root.editor.deleteBlock === "function") {
                            root.editor.deleteBlock(root.blockData.bid);
                        }
                    }
                }
            }
        }

        // Vista vectorial del diagrama Mermaid (Interactiva)
        Item {
            width: parent.width
            height: mermaidView.implicitHeight

            MermaidView {
                id: mermaidView
                anchors.fill: parent
                source: root.pureCodeText
                availableWidth: parent.width
                liveEditMode: root.isEditing
            }

            // Al hacer clic sobre el diagrama cuando está en reposo, activar edición
            MouseArea {
                anchors.fill: parent
                visible: !root.isEditing
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.editor && root.blockData) {
                        root.editor.requestEditBlock(root.blockData.bid);
                    }
                }
            }
        }

        // Vista de edición de código crudo (visible en modo edición)
        TextEdit {
            id: editInput
            visible: root.isEditing
            width: parent.width
            textFormat: TextEdit.PlainText
            text: ""
            color: Theme.text
            font.family: Theme.fontFamilyMonospace || "monospace"
            font.pixelSize: EditorMetrics.fs(Theme.fontSizeCaption + 1)
            wrapMode: TextEdit.NoWrap
            selectByMouse: true
            activeFocusOnTab: false
            CustomTextCursor {}

            onTextChanged: {
                if (root._syncingModel) return;
                if (root.isEditing && root.editor && root.blockData) {
                    var cleanText = Inline.plainText(editInput);
                    if (cleanText !== root.blockData.raw) {
                        root.editor.onBlockRawChanged(root.blockData.bid, cleanText);
                    }
                }
            }

            Keys.onReturnPressed: (event) => {
                if (event.modifiers & Qt.ControlModifier) {
                    if (root.editor) {
                        root.editor.confirmActiveBlock();
                        event.accepted = true;
                    }
                } else {
                    editInput.insert(editInput.cursorPosition, "\n");
                    event.accepted = true;
                }
            }
            Keys.onEnterPressed: (event) => Keys.onReturnPressed(event)

            Keys.onEscapePressed: (event) => {
                if (root.editor) {
                    root.editor.confirmActiveBlock();
                    event.accepted = true;
                }
            }

            Keys.onUpPressed: (event) => {
                var curY = editInput.positionToRectangle(editInput.cursorPosition).y;
                var topY = editInput.positionToRectangle(0).y;
                if (curY <= topY + 4) {
                    if (root.editor && root.blockData) {
                        root.editor.focusPreviousBlock(root.blockData.bid);
                        event.accepted = true;
                    }
                }
            }

            Keys.onDownPressed: (event) => {
                var curY = editInput.positionToRectangle(editInput.cursorPosition).y;
                var botY = editInput.positionToRectangle(editInput.length).y;
                if (curY >= botY - 4) {
                    if (root.editor && root.blockData) {
                        root.editor.focusNextBlock(root.blockData.bid);
                        event.accepted = true;
                    }
                }
            }
        }
    }
}
