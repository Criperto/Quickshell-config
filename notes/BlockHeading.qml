import QtQuick
import quickshell 1.0
import "."
import "Inline.js" as Inline

Item {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null

    readonly property int level: {
        if (!blockData || !blockData.raw) return 1;
        var m = blockData.raw.match(/^[ \t]*(#{1,6})/);
        return m ? m[1].length : 1;
    }

    readonly property real headingFontSize: {
        switch (root.level) {
            case 1: return Theme.fontSizeTitle + 8;
            case 2: return Theme.fontSizeTitle + 4;
            case 3: return Theme.fontSizeTitle;
            case 4: return Theme.fontSizeBody + 2;
            case 5: return Theme.fontSizeBody;
            case 6: return Theme.fontSizeCaption + 1;
            default: return Theme.fontSizeTitle;
        }
    }

    implicitWidth: parent ? parent.width : 400
    implicitHeight: isEditing ? (editRow.implicitHeight + 14) : (viewText.paintedHeight + 10)

    readonly property string cleanHeadingText: {
        if (!blockData || !blockData.raw) return "";
        var m = blockData.raw.match(/^[ \t]*#{1,6}[ \t]*(.*)$/);
        return m ? m[1] : blockData.raw;
    }

    function getRaw() {
        if (root.isEditing && editInput) {
            var prefix = "#".repeat(root.level) + " ";
            var hText = (typeof editInput.getText === "function") ? editInput.getText(0, editInput.length) : editInput.text;
            return prefix + hText;
        }
        return root.blockData ? (root.blockData.raw || "") : "";
    }

    function getTextEdit() {
        return editInput;
    }

    function focusInput(cursorPos) {
        if (editInput) {
            editInput.forceActiveFocus();
            if (cursorPos !== undefined && cursorPos >= 0) {
                editInput.cursorPosition = Math.min(editInput.length, cursorPos);
            } else {
                editInput.cursorPosition = editInput.length;
            }
        }
    }

    // Vista renderizada
    Text {
        id: viewText
        visible: !root.isEditing
        width: parent.width
        textFormat: Text.RichText
        text: root.blockData ? Inline.inlineToHtml(root.cleanHeadingText, { linkColor: "" + Theme.accent }) : ""
        color: Theme.text
        font.family: Theme.fontFamilyDisplay || Theme.fontFamily
        font.pixelSize: root.headingFontSize
        font.bold: true
        wrapMode: Text.Wrap
        opacity: root.level === 6 ? 0.85 : 1.0

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.IBeamCursor
            onPressed: (mouse) => {
                if (root.editor) {
                    root.editor.requestEditBlock(root.blockData.bid);
                }
            }
        }
    }

    // Vista de edición limpia estilo Typora: prefijo '#' opaco y texto en negrita
    Row {
        id: editRow
        visible: root.isEditing
        width: parent.width
        spacing: 0

        Text {
            id: prefixText
            text: "#".repeat(root.level) + " "
            color: Theme.muted
            opacity: 0.5
            font.family: Theme.fontFamilyDisplay || Theme.fontFamily
            font.pixelSize: root.headingFontSize
            font.bold: true
            anchors.baseline: editInput.baseline
        }

        TextEdit {
            id: editInput
            width: editRow.width - prefixText.implicitWidth
            textFormat: TextEdit.PlainText
            text: root.cleanHeadingText
            color: Theme.text
            font.family: Theme.fontFamilyDisplay || Theme.fontFamily
            font.pixelSize: root.headingFontSize
            font.bold: true
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            selectedTextColor: Theme.text
            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
            activeFocusOnTab: false

            cursorDelegate: Component {
                Rectangle {
                    visible: parent.cursorVisible && parent.activeFocus
                    width: 2.5
                    radius: 1.25
                    color: Theme.accent
                }
            }

            onTextChanged: {
                if (root.isEditing && root.editor && root.blockData) {
                    var prefix = "#".repeat(root.level) + " ";
                    root.editor.onBlockRawChanged(root.blockData.bid, prefix + editInput.text);
                }
            }

            Keys.onReturnPressed: (event) => {
                if (root.editor) {
                    var prefix = "#".repeat(root.level) + " ";
                    root.editor.onBlockRawChanged(root.blockData.bid, prefix + editInput.text);
                    root.editor.handleBlockEnter(root.blockData.bid, (prefix + editInput.text).length);
                    event.accepted = true;
                }
            }

            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Backspace) {
                    if (editInput.cursorPosition === 0 && editInput.selectionStart === editInput.selectionEnd) {
                        if (root.editor) {
                            if (editInput.text.trim() === "") {
                                root.editor.convertBlockType(root.blockData.bid, "paragraph", "");
                            } else if (root.level > 1) {
                                var newPrefix = "#".repeat(root.level - 1) + " ";
                                root.editor.onBlockRawChanged(root.blockData.bid, newPrefix + editInput.text);
                            } else {
                                root.editor.convertBlockType(root.blockData.bid, "paragraph", editInput.text);
                            }
                            event.accepted = true;
                        }
                    }
                }
            }

        Keys.onDeletePressed: (event) => {
            if (editInput.cursorPosition === editInput.text.length && editInput.selectionStart === editInput.selectionEnd) {
                if (root.editor && typeof root.editor.handleBlockDeleteAtEnd === "function") {
                    root.editor.handleBlockDeleteAtEnd(root.blockData.bid);
                    event.accepted = true;
                }
            }
        }

        Keys.onUpPressed: (event) => {
            if (editInput.cursorPosition === 0) {
                if (root.editor) root.editor.focusPreviousBlock(root.blockData.bid);
                event.accepted = true;
            }
        }

        Keys.onDownPressed: (event) => {
            if (editInput.cursorPosition === editInput.text.length) {
                if (root.editor) root.editor.focusNextBlock(root.blockData.bid);
                event.accepted = true;
            }
        }

        Keys.onEscapePressed: (event) => {
            if (root.editor) {
                root.editor.confirmActiveBlock();
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            propagateComposedEvents: true
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton && root.editor && root.editor.contextMenu) {
                    editInput.forceActiveFocus();
                    root.editor.contextMenu.open(editInput);
                }
            }
        }
    }
}
}
