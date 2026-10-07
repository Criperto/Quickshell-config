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

    function getRaw() {
        if (root.isEditing && editInput) {
            return (typeof editInput.getText === "function") ? editInput.getText(0, editInput.length) : editInput.text;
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
                return Inline.inlineToHtml(clean, { linkColor: "" + Theme.accent });
            }
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.88)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody
            font.italic: true
            wrapMode: Text.Wrap
            lineHeight: 1.25

            property bool isLinkActive: false
            scale: isLinkActive ? 0.96 : 1.0
            Behavior on scale {
                SpringAnimation {
                    spring: 4.0
                    damping: 0.28
                    epsilon: 0.005
                }
            }

            onLinkActivated: (link) => {
                viewText.isLinkActive = true;
                linkTimer.restart();
                if (root.editor && typeof root.editor.handleLink === "function") {
                    root.editor.handleLink(link);
                }
            }

            Timer {
                id: linkTimer
                interval: 160
                repeat: false
                onTriggered: viewText.isLinkActive = false
            }

            HoverHandler {
                enabled: parent.hoveredLink !== ""
                cursorShape: Qt.PointingHandCursor
            }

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

        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Backspace) {
                if (editInput.cursorPosition === 0 && editInput.selectionStart === editInput.selectionEnd) {
                    if (root.editor) {
                        root.editor.handleBlockBackspaceAtStart(root.blockData.bid);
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
