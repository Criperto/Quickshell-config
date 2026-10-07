import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0
import "."
import "ListParser.js" as LP
import "Inline.js" as Inline

Item {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null

    readonly property var listItems: {
        if (!blockData || !blockData.raw) return [];
        return LP.parseList(blockData.raw);
    }

    implicitWidth: parent ? parent.width : 400
    implicitHeight: isEditing ? (editInput.paintedHeight + 14) : (viewCol.implicitHeight + 8)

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

    // Vista renderizada de ítems
    Column {
        id: viewCol
        visible: !root.isEditing
        width: parent.width
        spacing: 6

        Repeater {
            model: root.listItems

            delegate: RowLayout {
                id: itemRow
                width: viewCol.width
                spacing: 8

                // Sangría visual según espacios iniciales
                Item {
                    Layout.preferredWidth: Math.max(0, (modelData.indent.length * 8))
                    Layout.fillHeight: true
                    visible: Layout.preferredWidth > 0
                }

                // Checkbox interactivo si es tarea
                Item {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    visible: modelData.isTask

                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: Theme.iconsPath + (modelData.checked ? "check-box.svg" : "check-box-outline-blank.svg")
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: modelData.checked ? Theme.accent : Theme.muted
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var newRaw = LP.toggleTask(root.blockData.raw, index);
                            if (root.editor && root.blockData) {
                                root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
                            }
                        }
                    }
                }

                // Viñeta o número si no es tarea
                Text {
                    Layout.preferredWidth: modelData.marker.length > 2 ? 24 : 16
                    visible: !modelData.isTask
                    text: modelData.marker.indexOf(".") !== -1 || modelData.marker.indexOf(")") !== -1 ? modelData.marker : "•"
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    font.bold: true
                    horizontalAlignment: Text.AlignRight
                }

                // Texto enriquecido inline del ítem
                Text {
                    id: itemTextItem
                    Layout.fillWidth: true
                    textFormat: Text.RichText
                    text: Inline.inlineToHtml(modelData.text, { linkColor: "" + Theme.accent })
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    wrapMode: Text.Wrap
                    lineHeight: 1.25
                    opacity: (modelData.isTask && modelData.checked) ? 0.55 : 1.0
                    font.strikeout: (modelData.isTask && modelData.checked)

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
                        itemTextItem.isLinkActive = true;
                        linkTimer.restart();
                        if (root.editor && typeof root.editor.handleLink === "function") {
                            root.editor.handleLink(link);
                        }
                    }

                    Timer {
                        id: linkTimer
                        interval: 160
                        repeat: false
                        onTriggered: itemTextItem.isLinkActive = false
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
            // Manejo de Smart Enter en listas
            var pos = editInput.cursorPosition;
            var txt = editInput.text;
            var lineStart = pos;
            while (lineStart > 0 && txt[lineStart - 1] !== "\n") lineStart--;
            var lineContent = txt.substring(lineStart, pos);

            // Verificar si la línea actual es un ítem de lista
            var mTask = lineContent.match(/^([ \t]*[-*+][ \t]+\[[ xX]\][ \t]+)(.*)$/);
            var mBullet = lineContent.match(/^([ \t]*[-*+][ \t]+)(.*)$/);
            var mOrd = lineContent.match(/^([ \t]*)(\d+)([.)][ \t]+)(.*)$/);

            if (mTask) {
                if (mTask[2].trim() === "") {
                    // Ítem vacío: salir de la lista
                    editInput.remove(lineStart, pos);
                    if (root.editor) {
                        root.editor.onBlockRawChanged(root.blockData.bid, editInput.text);
                        root.editor.confirmActiveBlock();
                    }
                } else {
                    editInput.insert(pos, "\n" + mTask[1].replace(/\[[xX]\]/, "[ ]"));
                }
                event.accepted = true;
                return;
            } else if (mBullet) {
                if (mBullet[2].trim() === "") {
                    editInput.remove(lineStart, pos);
                    if (root.editor) {
                        root.editor.onBlockRawChanged(root.blockData.bid, editInput.text);
                        root.editor.confirmActiveBlock();
                    }
                } else {
                    editInput.insert(pos, "\n" + mBullet[1]);
                }
                event.accepted = true;
                return;
            } else if (mOrd) {
                if (mOrd[4].trim() === "") {
                    editInput.remove(lineStart, pos);
                    if (root.editor) {
                        root.editor.onBlockRawChanged(root.blockData.bid, editInput.text);
                        root.editor.confirmActiveBlock();
                    }
                } else {
                    var nextNum = parseInt(mOrd[2], 10) + 1;
                    editInput.insert(pos, "\n" + mOrd[1] + nextNum + mOrd[3]);
                }
                event.accepted = true;
                return;
            }

            editInput.insert(pos, "\n- ");
            event.accepted = true;
        }

        Keys.onTabPressed: (event) => {
            editInput.insert(editInput.cursorPosition, "  ");
            event.accepted = true;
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
