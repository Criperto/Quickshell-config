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
    implicitHeight: isEditing ? (editInput.paintedHeight + 12) : (viewText.paintedHeight + 8)

    function focusInput() {
        if (editInput) {
            editInput.forceActiveFocus();
            editInput.cursorPosition = editInput.text.length;
        }
    }

    // Vista renderizada (no edición)
    Text {
        id: viewText
        visible: !root.isEditing
        width: parent.width
        textFormat: Text.RichText
        text: root.blockData ? Inline.inlineToHtml(root.blockData.raw) : ""
        color: Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeBody
        wrapMode: Text.Wrap
        lineHeight: 1.25

        onLinkActivated: (link) => {
            if (root.editor && typeof root.editor.handleLink === "function") {
                root.editor.handleLink(link);
            }
        }

        MouseArea {
            anchors.fill: parent
            z: -1
            cursorShape: Qt.IBeamCursor
            onClicked: {
                if (root.editor) {
                    root.editor.requestEditBlock(root.blockData.bid);
                }
            }
        }
    }

    // Vista de edición cruda
    TextEdit {
        id: editInput
        visible: root.isEditing
        width: parent.width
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
                editInput.insert(editInput.cursorPosition, "  \n");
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
