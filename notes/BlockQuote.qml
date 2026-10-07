import QtQuick
import quickshell 1.0
import "."
import "Inline.js" as Inline

Item {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null

    implicitWidth: parent ? parent.width : 400
    implicitHeight: isEditing ? (editInput.paintedHeight + 16) : (viewCol.implicitHeight + 12)

    function focusInput() {
        if (editInput) {
            editInput.forceActiveFocus();
            editInput.cursorPosition = editInput.text.length;
        }
    }

    // Barra de acento izquierda
    Rectangle {
        id: quoteBar
        width: 3
        height: parent.height - 4
        y: 2
        radius: 1.5
        color: Theme.accent
    }

    // Vista renderizada
    Item {
        id: viewCol
        visible: !root.isEditing
        anchors.left: quoteBar.right
        anchors.right: parent.right
        anchors.leftMargin: 12
        implicitHeight: viewText.paintedHeight

        Text {
            id: viewText
            width: parent.width
            textFormat: Text.RichText
            text: {
                if (!root.blockData || !root.blockData.raw) return "";
                // Quitar prefijo '>' de cada línea para el renderizado visual
                var clean = root.blockData.raw.replace(/^[ \t]*>[ \t]?/gm, "");
                return Inline.inlineToHtml(clean);
            }
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.88)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody
            font.italic: true
            wrapMode: Text.Wrap
            lineHeight: 1.25

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.IBeamCursor
                onClicked: {
                    if (root.editor) {
                        root.editor.requestEditBlock(root.blockData.bid);
                    }
                }
            }
        }
    }

    // Vista de edición cruda
    TextEdit {
        id: editInput
        visible: root.isEditing
        anchors.left: quoteBar.right
        anchors.right: parent.right
        anchors.leftMargin: 12
        textFormat: TextEdit.PlainText
        text: root.blockData ? root.blockData.raw : ""
        color: Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeBody
        wrapMode: TextEdit.Wrap
        selectByMouse: true
        selectedTextColor: Theme.text
        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
        activeFocusOnTab: false

        onTextChanged: {
            if (root.isEditing && root.editor && root.blockData) {
                root.editor.onBlockRawChanged(root.blockData.bid, editInput.text);
            }
        }

        Keys.onReturnPressed: (event) => {
            if (event.modifiers & Qt.ShiftModifier) {
                editInput.insert(editInput.cursorPosition, "\n> ");
                event.accepted = true;
            } else {
                if (root.editor) {
                    root.editor.handleBlockEnter(root.blockData.bid, editInput.cursorPosition);
                    event.accepted = true;
                }
            }
        }

        Keys.onBackPressed: (event) => {
            if (editInput.cursorPosition === 0 && editInput.selectionStart === editInput.selectionEnd) {
                if (root.editor) {
                    root.editor.handleBlockBackspaceAtStart(root.blockData.bid);
                    event.accepted = true;
                }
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
