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
    implicitHeight: isEditing ? (editInput.paintedHeight + 14) : (viewText.paintedHeight + 10)

    function focusInput() {
        if (editInput) {
            editInput.forceActiveFocus();
            editInput.cursorPosition = editInput.text.length;
        }
    }

    // Vista renderizada
    Text {
        id: viewText
        visible: !root.isEditing
        width: parent.width
        textFormat: Text.RichText
        text: {
            if (!root.blockData || !root.blockData.raw) return "";
            var m = root.blockData.raw.match(/^[ \t]*#{1,6}[ \t]*(.*)$/);
            var title = m ? m[1] : root.blockData.raw;
            return Inline.inlineToHtml(title);
        }
        color: Theme.text
        font.family: Theme.fontFamilyDisplay || Theme.fontFamily
        font.pixelSize: root.headingFontSize
        font.bold: true
        wrapMode: Text.Wrap
        opacity: root.level === 6 ? 0.85 : 1.0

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

    // Vista de edición cruda
    TextEdit {
        id: editInput
        visible: root.isEditing
        width: parent.width
        textFormat: TextEdit.PlainText
        text: root.blockData ? root.blockData.raw : ""
        color: Theme.text
        font.family: Theme.fontFamilyDisplay || Theme.fontFamily
        font.pixelSize: root.headingFontSize
        font.bold: true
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
            if (root.editor) {
                root.editor.handleBlockEnter(root.blockData.bid, editInput.cursorPosition);
                event.accepted = true;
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
