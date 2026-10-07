import QtQuick
import quickshell 1.0
import "."

Item {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null

    implicitWidth: parent ? parent.width : 400
    implicitHeight: isEditing ? (editInput.paintedHeight + 16) : 24

    function focusInput() {
        if (editInput) {
            editInput.forceActiveFocus();
            editInput.cursorPosition = editInput.text.length;
        }
    }

    // Línea horizontal visible cuando no está en edición
    Rectangle {
        id: line
        visible: !root.isEditing
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 1
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)

        MouseArea {
            anchors.fill: parent
            anchors.margins: -8
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.editor) {
                    root.editor.requestEditBlock(root.blockData.bid);
                }
            }
        }
    }

    // Vista de edición cruda (---)
    TextEdit {
        id: editInput
        visible: root.isEditing
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        textFormat: TextEdit.PlainText
        text: root.blockData ? root.blockData.raw : "---"
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeCaption
        wrapMode: TextEdit.NoWrap
        selectByMouse: true
        selectedTextColor: Theme.text
        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)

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
            if (editInput.cursorPosition === 0) {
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
    }
}
