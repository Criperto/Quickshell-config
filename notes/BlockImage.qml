import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0
import Quickshell
import "."

Item {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null

    readonly property var imagesList: {
        if (!blockData || !blockData.raw) return [];
        var res = [];
        var regex = /(?:\[!\[([^\]]*)\]\(([^)]+)\)\]\(([^)]+)\)|!\[([^\]]*)\]\(([^)]+)\))/g;
        var m;
        while ((m = regex.exec(blockData.raw)) !== null) {
            res.push({
                alt: m[1] || m[4] || "",
                src: m[2] || m[5] || "",
                link: m[3] || ""
            });
        }
        return res;
    }

    implicitWidth: parent ? parent.width : 400
    implicitHeight: isEditing ? (rawEditor.paintedHeight + 16) : (imagesFlow.implicitHeight + 12)

    function getTextEdit() {
        return rawEditor;
    }

    function focusInput(cursorPos) {
        if (rawEditor) {
            rawEditor.forceActiveFocus();
            if (typeof cursorPos === "number") {
                rawEditor.cursorPosition = Math.max(0, Math.min(rawEditor.text.length, cursorPos));
            } else {
                rawEditor.cursorPosition = rawEditor.text.length;
            }
        }
    }

    function resolveSource(src) {
        if (!src) return "";
        if (src.startsWith("http://") || src.startsWith("https://") || src.startsWith("file://")) {
            return src;
        }
        if (src.startsWith("/")) {
            return "file://" + encodeURI(src);
        }
        var baseDir = NotesService.notesDir;
        if (NotesService.activeNote && NotesService.activeNote.baseFolder) {
            baseDir = NotesService.activeNote.baseFolder;
        }
        return "file://" + encodeURI(baseDir + "/" + src);
    }

    // Vista renderizada de imágenes
    Flow {
        id: imagesFlow
        visible: !root.isEditing && root.imagesList.length > 0
        width: parent.width
        spacing: 10

        Repeater {
            model: root.imagesList

            delegate: Item {
                id: imgCard
                width: Math.min(imagesFlow.width, Math.max(120, imgItem.implicitWidth))
                height: Math.min(420, Math.max(80, imgItem.implicitHeight))

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                    border.width: 1
                    clip: true

                    Image {
                        id: imgItem
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        source: root.resolveSource(modelData.src)
                    }

                    // Estado de error si la imagen no existe o falla
                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        visible: imgItem.status === Image.Error

                        Image {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 24; height: 24
                            source: Theme.iconsPath + "broken-image.svg"
                            sourceSize: Qt.size(24, 24)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.danger
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: I18n.t("notes.image_load_error", "No se pudo cargar la imagen")
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: EditorMetrics.caption
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: modelData.link ? Qt.PointingHandCursor : Qt.IBeamCursor
                    onClicked: {
                        if (modelData.link) {
                            Quickshell.execDetached(["xdg-open", modelData.link]);
                        } else if (root.editor) {
                            root.editor.requestEditBlock(root.blockData.bid);
                        }
                    }
                }
            }
        }
    }

    // Modo de edición cruda de imagen
    TextEdit {
        id: rawEditor
        visible: root.isEditing || root.imagesList.length === 0
        width: parent.width
        textFormat: TextEdit.PlainText
        text: root.blockData ? root.blockData.raw : ""
        color: Theme.text
        font.family: "monospace"
        font.pixelSize: EditorMetrics.fs(Theme.fontSizeCaption + 1)
        wrapMode: TextEdit.Wrap
        selectByMouse: true
        selectedTextColor: Theme.text
        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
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
                root.editor.onBlockRawChanged(root.blockData.bid, rawEditor.text);
            }
        }

        Keys.onReturnPressed: (event) => {
            if (event.modifiers & Qt.ControlModifier) {
                if (root.editor) {
                    root.editor.confirmActiveBlock();
                    event.accepted = true;
                }
            } else {
                rawEditor.insert(rawEditor.cursorPosition, "\n");
                event.accepted = true;
            }
        }

        Keys.onEnterPressed: (event) => {
            Keys.onReturnPressed(event);
        }

        Keys.onLeftPressed: (event) => {
            if (event.modifiers & Qt.ShiftModifier) {
                event.accepted = false;
                return;
            }
            if (rawEditor.cursorPosition === 0 && rawEditor.selectionStart === rawEditor.selectionEnd) {
                if (root.editor && root.blockData) {
                    root.editor.focusPreviousBlock(root.blockData.bid);
                    event.accepted = true;
                } else {
                    event.accepted = false;
                }
            } else {
                event.accepted = false;
            }
        }

        Keys.onRightPressed: (event) => {
            if (event.modifiers & Qt.ShiftModifier) {
                event.accepted = false;
                return;
            }
            if (rawEditor.cursorPosition === rawEditor.text.length && rawEditor.selectionStart === rawEditor.selectionEnd) {
                if (root.editor && root.blockData) {
                    root.editor.focusNextBlock(root.blockData.bid);
                    event.accepted = true;
                } else {
                    event.accepted = false;
                }
            } else {
                event.accepted = false;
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
                    rawEditor.forceActiveFocus();
                    root.editor.contextMenu.open(rawEditor);
                }
            }
        }
    }
}
