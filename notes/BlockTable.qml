import QtQuick
import QtQuick.Layouts
import quickshell 1.0
import "."
import "TableParser.js" as TP
import "Inline.js" as Inline

Item {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null

    property var parsedTable: {
        if (!blockData || !blockData.raw) return null;
        return TP.parseTable(blockData.raw);
    }

    implicitWidth: parent ? parent.width : 400
    implicitHeight: isEditing ? (rawEditor.paintedHeight + 16) : (tableContainer.implicitHeight + 24)

    function getRaw() {
        if (root.isEditing && rawEditor) {
            return (typeof rawEditor.getText === "function") ? rawEditor.getText(0, rawEditor.length) : rawEditor.text;
        }
        return root.blockData ? (root.blockData.raw || "") : "";
    }

    function getTextEdit() {
        return rawEditor;
    }

    function focusInput(cursorPos) {
        if (rawEditor) {
            rawEditor.forceActiveFocus();
            if (cursorPos !== undefined && cursorPos >= 0) {
                rawEditor.cursorPosition = Math.min(rawEditor.text.length, cursorPos);
            } else {
                rawEditor.cursorPosition = rawEditor.text.length;
            }
        }
    }

    // Contenedor de la tabla renderizada
    Item {
        id: tableContainer
        visible: !root.isEditing && root.parsedTable !== null
        width: parent.width
        implicitHeight: tableCol.implicitHeight + 16

        Column {
            id: tableCol
            width: parent.width - 24
            x: 12
            spacing: 0

            // Encabezados
            Rectangle {
                width: parent.width
                height: 34
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                radius: 6

                Row {
                    anchors.fill: parent

                    Repeater {
                        model: root.parsedTable ? root.parsedTable.headers : []

                        delegate: Rectangle {
                            width: tableCol.width / Math.max(1, root.parsedTable.headers.length)
                            height: parent.height
                            color: "transparent"
                            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 12
                                text: Inline.inlineToHtml(modelData)
                                textFormat: Text.RichText
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption + 1
                                font.bold: true
                                color: Theme.text
                                elide: Text.ElideRight
                                horizontalAlignment: {
                                    var a = (root.parsedTable.aligns && root.parsedTable.aligns[index]) ? root.parsedTable.aligns[index] : "left";
                                    return a === "center" ? Text.AlignHCenter : (a === "right" ? Text.AlignRight : Text.AlignLeft);
                                }
                            }
                        }
                    }
                }
            }

            // Filas de datos
            Repeater {
                model: root.parsedTable ? root.parsedTable.rows : []

                delegate: Rectangle {
                    id: rowRect
                    readonly property int rowIndex: index
                    width: tableCol.width
                    height: 32
                    color: rowIndex % 2 === 1 ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.03) : "transparent"

                    Row {
                        anchors.fill: parent

                        Repeater {
                            model: modelData

                            delegate: Rectangle {
                                width: tableCol.width / Math.max(1, root.parsedTable.headers.length)
                                height: parent.height
                                color: "transparent"
                                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                                border.width: 1

                                Text {
                                    anchors.centerIn: parent
                                    width: parent.width - 12
                                    text: Inline.inlineToHtml(modelData)
                                    textFormat: Text.RichText
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeCaption
                                    color: Theme.text
                                    elide: Text.ElideRight
                                    horizontalAlignment: {
                                        var a = (root.parsedTable.aligns && root.parsedTable.aligns[index]) ? root.parsedTable.aligns[index] : "left";
                                        return a === "center" ? Text.AlignHCenter : (a === "right" ? Text.AlignRight : Text.AlignLeft);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Clic en la tabla para pasar a modo edición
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

        // ── Puntitos interactivos para agregar/quitar filas y columnas ──────
        // Puntito inferior para agregar/quitar fila
        Rectangle {
            id: addRowDot
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: tableCol.bottom
            anchors.topMargin: 4
            width: 22
            height: 22
            radius: 11
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

            Rectangle {
                anchors.centerIn: parent
                width: 6; height: 6; radius: 3
                color: Theme.accent
            }

            MouseArea {
                id: addRowMa
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (!root.parsedTable) return;
                    if (mouse.button === Qt.LeftButton) {
                        TP.addRow(root.parsedTable);
                    } else if (mouse.button === Qt.RightButton) {
                        TP.removeRow(root.parsedTable);
                    }
                    var newRaw = TP.serializeTable(root.parsedTable);
                    if (root.editor && root.blockData) {
                        root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
                    }
                }
            }

            EditorToolTip {
                label: I18n.t("notes.table_dots_hint", "Click: agregar · Click derecho: quitar")
                show: addRowMa.containsMouse
            }
        }

        // Puntito lateral derecho para agregar/quitar columna
        Rectangle {
            id: addColDot
            anchors.left: tableCol.right
            anchors.leftMargin: 4
            anchors.verticalCenter: tableCol.verticalCenter
            width: 22
            height: 22
            radius: 11
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

            Rectangle {
                anchors.centerIn: parent
                width: 6; height: 6; radius: 3
                color: Theme.accent
            }

            MouseArea {
                id: addColMa
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (!root.parsedTable) return;
                    if (mouse.button === Qt.LeftButton) {
                        TP.addCol(root.parsedTable);
                    } else if (mouse.button === Qt.RightButton) {
                        TP.removeCol(root.parsedTable);
                    }
                    var newRaw = TP.serializeTable(root.parsedTable);
                    if (root.editor && root.blockData) {
                        root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
                    }
                }
            }

            EditorToolTip {
                label: I18n.t("notes.table_dots_hint", "Click: agregar · Click derecho: quitar")
                show: addColMa.containsMouse
            }
        }
    }

    // Modo de edición cruda de tabla
    TextEdit {
        id: rawEditor
        visible: root.isEditing || root.parsedTable === null
        width: parent.width
        textFormat: TextEdit.PlainText
        text: root.blockData ? root.blockData.raw : ""
        color: Theme.text
        font.family: "monospace"
        font.pixelSize: Theme.fontSizeCaption + 1
        wrapMode: TextEdit.NoWrap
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
