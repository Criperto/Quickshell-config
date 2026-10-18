import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0
import "."
import "TableParser.js" as TP
import "Inline.js" as Inline

Item {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null
    property bool isSelected: false

    function selectRange(start, end) {}
    function selectAllText() {}
    function clearTextSelection() {}
    function getCharPosAt(lx, ly) { return 0; }
    function getTextLength() { return root.blockData ? (root.blockData.raw || "").length : 0; }
    function getSelectedText() { return root.blockData ? (root.blockData.raw || "") : ""; }
    function getTextContent() { return root.blockData ? (root.blockData.raw || "") : ""; }
    function deleteSelectedText() {}

    property var parsedTable: _activeTable

    property var _activeTable: null
    property string _lastSyncedRaw: ""
    property int focusedRow: -1 // -1 = header, 0..N-1 = data rows
    property int focusedCol: 0

    implicitWidth: parent ? parent.width : 400
    implicitHeight: (root.parsedTable !== null)
        ? (tableContainer.implicitHeight + 8)
        : (rawEditor.paintedHeight + 16)

    function _syncFromRaw() {
        var raw = root.blockData ? (root.blockData.raw || "") : "";
        if (raw === _lastSyncedRaw && _activeTable !== null) return;
        _lastSyncedRaw = raw;
        _activeTable = TP.parseTable(raw);
    }

    onBlockDataChanged: _syncFromRaw()
    Component.onCompleted: _syncFromRaw()

    onIsEditingChanged: {
        if (!isEditing && _activeTable) {
            var r = TP.serializeTable(_activeTable);
            _lastSyncedRaw = r;
            _activeTable = TP.parseTable(r);
        }
    }

    function getRaw() {
        if (root._activeTable) {
            return TP.serializeTable(root._activeTable);
        }
        if (rawEditor) {
            return Inline.plainText(rawEditor);
        }
        return root.blockData ? (root.blockData.raw || "") : "";
    }

    function getTextEdit() {
        if (root._activeTable && root.isEditing) {
            var cellInput = root._getCellInput(root.focusedRow, root.focusedCol);
            if (cellInput) return cellInput;
        }
        return rawEditor;
    }

    function focusInput(cursorPos) {
        if (!_activeTable) {
            _syncFromRaw();
        }
        if (!_activeTable) {
            if (rawEditor) {
                rawEditor.forceActiveFocus();
                if (cursorPos !== undefined && cursorPos >= 0) {
                    rawEditor.cursorPosition = Math.min(rawEditor.text.length, cursorPos);
                } else {
                    rawEditor.cursorPosition = rawEditor.text.length;
                }
            }
            return;
        }
        var numCols = _activeTable.headers ? _activeTable.headers.length : 0;
        var numRows = _activeTable.rows ? _activeTable.rows.length : 0;
        if (numCols === 0) return;

        if (cursorPos === "data" || cursorPos === "cell_0_0") {
            if (numRows > 0) {
                focusCell(0, 0, 0);
            } else {
                focusCell(-1, 0, 0);
            }
        } else if (cursorPos === -1) {
            // Navegación desde abajo: enfocar última celda
            if (numRows > 0) {
                focusCell(numRows - 1, numCols - 1, -1);
            } else {
                focusCell(-1, numCols - 1, -1);
            }
        } else {
            // Navegación desde arriba: enfocar primera celda de encabezado
            focusCell(-1, 0, 0);
        }
    }

    function focusCell(r, c, pos) {
        if (!_activeTable) return;
        var numCols = _activeTable.headers ? _activeTable.headers.length : 0;
        var numRows = _activeTable.rows ? _activeTable.rows.length : 0;
        if (numCols === 0) return;

        r = Math.max(-1, Math.min(numRows - 1, r));
        c = Math.max(0, Math.min(numCols - 1, c));
        root.focusedRow = r;
        root.focusedCol = c;
        Qt.callLater(() => {
            var input = _getCellInput(r, c);
            if (input) {
                input.forceActiveFocus();
                if (pos === -1) {
                    input.cursorPosition = input.length;
                } else if (typeof pos === "number" && pos >= 0) {
                    input.cursorPosition = Math.min(input.length, pos);
                }
            }
        });
    }

    function _getCellInput(r, c) {
        if (r === -1) {
            if (!headerRepeater) return null;
            var hDel = headerRepeater.itemAt(c);
            return hDel ? hDel.textInput : null;
        } else {
            if (!rowsRepeater) return null;
            var rDel = rowsRepeater.itemAt(r);
            if (!rDel) return null;
            var cDel = rDel.getCellDelegate(c);
            return cDel ? cDel.textInput : null;
        }
    }

    function _notifyCellChange(r, c, val) {
        if (!_activeTable) return;
        if (r === -1) {
            if (_activeTable.headers && c >= 0 && c < _activeTable.headers.length) {
                _activeTable.headers[c] = val;
            }
        } else {
            if (_activeTable.rows && r >= 0 && r < _activeTable.rows.length) {
                if (_activeTable.rows[r] && c >= 0 && c < _activeTable.rows[r].length) {
                    _activeTable.rows[r][c] = val;
                }
            }
        }
        var newRaw = TP.serializeTable(_activeTable);
        _lastSyncedRaw = newRaw;
        if (root.blockData) {
            root.blockData.raw = newRaw;
        }
        if (root.editor && root.blockData) {
            root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
        }
    }

    function addNewRow(index) {
        if (!_activeTable) return;
        TP.addRow(_activeTable, index);
        var newRaw = TP.serializeTable(_activeTable);
        _lastSyncedRaw = newRaw;
        _activeTable = TP.parseTable(newRaw);
        if (root.blockData) root.blockData.raw = newRaw;
        if (root.editor && root.blockData) {
            root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
        }
    }

    function removeRowAt(index) {
        if (!_activeTable || _activeTable.rows.length <= 1) return;
        TP.removeRow(_activeTable, index);
        var newRaw = TP.serializeTable(_activeTable);
        _lastSyncedRaw = newRaw;
        _activeTable = TP.parseTable(newRaw);
        if (root.blockData) root.blockData.raw = newRaw;
        if (root.editor && root.blockData) {
            root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
        }
    }

    function addNewCol(index) {
        if (!_activeTable) return;
        var defaultHeader = I18n.t("notes.table_column", "Columna");
        TP.addCol(_activeTable, index, defaultHeader);
        var newRaw = TP.serializeTable(_activeTable);
        _lastSyncedRaw = newRaw;
        _activeTable = TP.parseTable(newRaw);
        if (root.blockData) root.blockData.raw = newRaw;
        if (root.editor && root.blockData) {
            root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
        }
    }

    function removeColAt(index) {
        if (!_activeTable || _activeTable.headers.length <= 1) return;
        TP.removeCol(_activeTable, index);
        var newRaw = TP.serializeTable(_activeTable);
        _lastSyncedRaw = newRaw;
        _activeTable = TP.parseTable(newRaw);
        if (root.blockData) root.blockData.raw = newRaw;
        if (root.editor && root.blockData) {
            root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
        }
    }

    function toggleAlignment(c) {
        if (!_activeTable) return;
        TP.toggleColAlign(_activeTable, c);
        var newRaw = TP.serializeTable(_activeTable);
        _lastSyncedRaw = newRaw;
        _activeTable = TP.parseTable(newRaw);
        if (root.blockData) root.blockData.raw = newRaw;
        if (root.editor && root.blockData) {
            root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
        }
    }

    function _getAlignment(colIndex) {
        if (!_activeTable || !_activeTable.aligns || colIndex >= _activeTable.aligns.length) return Text.AlignLeft;
        var a = _activeTable.aligns[colIndex];
        if (a === "center") return Text.AlignHCenter;
        if (a === "right") return Text.AlignRight;
        return Text.AlignLeft;
    }

    function _getAlign(colIndex) {
        if (!_activeTable || !_activeTable.aligns || colIndex >= _activeTable.aligns.length) return "none";
        return _activeTable.aligns[colIndex] || "none";
    }

    function _getAlignIcon(colIndex) {
        var a = _getAlign(colIndex);
        if (a === "center") return Theme.iconsPath + "align-horizontal-center.svg";
        if (a === "right") return Theme.iconsPath + "align-horizontal-right.svg";
        return Theme.iconsPath + "align-horizontal-left.svg";
    }

    function _handleCellTab(r, c, event) {
        event.accepted = true;
        if (event.modifiers & Qt.ShiftModifier) {
            _handleCellBacktab(r, c, event);
            return;
        }
        if (!_activeTable) return;
        var numCols = _activeTable.headers.length;
        var numRows = _activeTable.rows.length;

        if (c < numCols - 1) {
            focusCell(r, c + 1);
        } else if (r === -1) {
            if (numRows > 0) {
                focusCell(0, 0);
            } else {
                addNewRow();
                focusCell(0, 0);
            }
        } else if (r < numRows - 1) {
            focusCell(r + 1, 0);
        } else {
            addNewRow();
            focusCell(numRows, 0);
        }
    }

    function _handleCellBacktab(r, c, event) {
        event.accepted = true;
        if (!_activeTable) return;
        var numCols = _activeTable.headers.length;

        if (c > 0) {
            focusCell(r, c - 1);
        } else if (r > 0) {
            focusCell(r - 1, numCols - 1);
        } else if (r === 0) {
            focusCell(-1, numCols - 1);
        } else if (r === -1) {
            if (root.editor && typeof root.editor.focusPreviousBlock === "function") {
                root.editor.focusPreviousBlock(root.blockData.bid);
            }
        }
    }

    function _handleCellReturn(r, c, event) {
        if (event.modifiers & Qt.ControlModifier) {
            if (root.editor) root.editor.confirmActiveBlock();
            event.accepted = true;
            return;
        }
        event.accepted = true;
        if (!_activeTable) return;
        var numRows = _activeTable.rows.length;

        if (r === -1) {
            if (numRows > 0) {
                focusCell(0, c);
            } else {
                addNewRow();
                focusCell(0, c);
            }
        } else if (r < numRows - 1) {
            focusCell(r + 1, c);
        } else {
            addNewRow();
            focusCell(numRows, c);
        }
    }

    function _handleCellUp(r, c, event) {
        if (r > 0) {
            focusCell(r - 1, c);
            event.accepted = true;
        } else if (r === 0) {
            focusCell(-1, c);
            event.accepted = true;
        } else if (r === -1) {
            if (root.editor && typeof root.editor.focusPreviousBlock === "function") {
                root.editor.focusPreviousBlock(root.blockData.bid);
                event.accepted = true;
            }
        }
    }

    function _handleCellDown(r, c, event) {
        if (!_activeTable) return;
        var numRows = _activeTable.rows.length;
        if (r === -1) {
            if (numRows > 0) {
                focusCell(0, c);
                event.accepted = true;
            }
        } else if (r < numRows - 1) {
            focusCell(r + 1, c);
            event.accepted = true;
        } else {
            if (root.editor && typeof root.editor.focusNextBlock === "function") {
                root.editor.focusNextBlock(root.blockData.bid);
                event.accepted = true;
            }
        }
    }

    function _handleCellLeft(r, c, input, event) {
        if (event.modifiers & Qt.ShiftModifier) {
            event.accepted = false;
            return;
        }
        if (input.cursorPosition === 0 && input.selectionStart === input.selectionEnd) {
            if (!_activeTable) {
                event.accepted = false;
                return;
            }
            var numCols = _activeTable.headers ? _activeTable.headers.length : 0;
            if (c > 0) {
                focusCell(r, c - 1, -1);
                event.accepted = true;
            } else if (r > 0) {
                focusCell(r - 1, numCols - 1, -1);
                event.accepted = true;
            } else if (r === 0) {
                focusCell(-1, numCols - 1, -1);
                event.accepted = true;
            } else if (r === -1) {
                if (root.editor && typeof root.editor.focusPreviousBlock === "function") {
                    root.editor.focusPreviousBlock(root.blockData.bid);
                    event.accepted = true;
                } else {
                    event.accepted = false;
                }
            } else {
                event.accepted = false;
            }
        } else {
            event.accepted = false;
        }
    }

    function _handleCellRight(r, c, input, event) {
        if (event.modifiers & Qt.ShiftModifier) {
            event.accepted = false;
            return;
        }
        if (input.cursorPosition === input.length && input.selectionStart === input.selectionEnd) {
            if (!_activeTable) {
                event.accepted = false;
                return;
            }
            var numCols = _activeTable.headers ? _activeTable.headers.length : 0;
            var numRows = _activeTable.rows ? _activeTable.rows.length : 0;
            if (c < numCols - 1) {
                focusCell(r, c + 1, 0);
                event.accepted = true;
            } else if (r === -1) {
                if (numRows > 0) {
                    focusCell(0, 0, 0);
                    event.accepted = true;
                } else {
                    if (root.editor && typeof root.editor.focusNextBlock === "function") {
                        root.editor.focusNextBlock(root.blockData.bid);
                        event.accepted = true;
                    } else {
                        event.accepted = false;
                    }
                }
            } else if (r < numRows - 1) {
                focusCell(r + 1, 0, 0);
                event.accepted = true;
            } else {
                if (root.editor && typeof root.editor.focusNextBlock === "function") {
                    root.editor.focusNextBlock(root.blockData.bid);
                    event.accepted = true;
                } else {
                    event.accepted = false;
                }
            }
        } else {
            event.accepted = false;
        }
    }

    function _handleCellEscape(event) {
        if (root.editor) {
            root.editor.confirmActiveBlock();
            event.accepted = true;
        }
    }

    function _handleCellSpecialKeys(event) {
        // F23: Ctrl+Shift+V fuerza imagen; Ctrl+V decide por MIME real.
        // En celdas no se pega la imagen dentro de la celda: se inserta como bloque (vía modal).
        if ((event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_V) {
            if (root.editor && root.editor.editorModal && typeof root.editor.editorModal.pasteClipboardImage === "function") {
                root.editor.editorModal.pasteClipboardImage();
                event.accepted = true;
                return;
            }
        }
        if (((event.modifiers & Qt.ControlModifier) && !(event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_V) ||
            ((event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_Insert)) {
            if (root.editor && typeof root.editor.handlePaste === "function") {
                var cellInput = root._getCellInput(root.focusedRow, root.focusedCol);
                if (cellInput) {
                    if (root.editor.handlePaste(cellInput)) {
                        event.accepted = true;
                        return;
                    }
                } else if (root.editor.editorModal && typeof root.editor.editorModal.pasteClipboardImage === "function") {
                    var clipText = (typeof Quickshell.clipboardText === "string") ? Quickshell.clipboardText : "";
                    if (!clipText || clipText.trim() === "") {
                        root.editor.editorModal.pasteClipboardImage();
                        event.accepted = true;
                        return;
                    }
                }
            }
        }
        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_Z) {
                if (event.modifiers & Qt.ShiftModifier) {
                    if (root.editor) root.editor.redo();
                } else {
                    if (root.editor) root.editor.undo();
                }
                event.accepted = true;
                return;
            } else if (event.key === Qt.Key_Y) {
                if (root.editor) root.editor.redo();
                event.accepted = true;
                return;
            }
        }
    }

    // Contenedor visual de la tabla (usado tanto en modo lectura como en modo edición interactiva)
    Item {
        id: tableContainer
        visible: root.parsedTable !== null
        width: parent.width
        implicitHeight: tableCol.implicitHeight + 28 + 36

        // Botón para borrar la tabla (por fuera arriba a la derecha)
        Rectangle {
            id: deleteTableBtn
            anchors.right: tableCol.right
            anchors.bottom: tableCol.top
            anchors.bottomMargin: 4
            width: 22
            height: 22
            radius: 11
            color: delTableMa.containsMouse ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
            opacity: (delTableMa.containsMouse || root.isEditing) ? 1.0 : 0.65

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on opacity { NumberAnimation { duration: 120 } }

            Image {
                anchors.centerIn: parent
                width: 14; height: 14
                source: Theme.iconsPath + "delete.svg"
                sourceSize: Qt.size(14, 14)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: delTableMa.containsMouse ? Theme.danger : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.6)
                }
            }

            MouseArea {
                id: delTableMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: {
                    if (root.editor && root.editor.tooltipLayer) {
                        root.editor.tooltipLayer.showTooltip(deleteTableBtn, I18n.t("notes.delete_table", "Eliminar tabla"), "");
                    }
                }
                onExited: {
                    if (root.editor && root.editor.tooltipLayer) {
                        root.editor.tooltipLayer.hideTooltip();
                    }
                }
                onClicked: {
                    if (root.editor && root.editor.tooltipLayer) {
                        root.editor.tooltipLayer.hideTooltip();
                    }
                    if (root.editor && root.blockData && typeof root.editor.deleteBlock === "function") {
                        root.editor.deleteBlock(root.blockData.bid);
                    }
                }
            }

            EditorToolTip {
                label: I18n.t("notes.delete_table", "Eliminar tabla")
                show: delTableMa.containsMouse && (!root.editor || !root.editor.tooltipLayer)
            }
        }

        Column {
            id: tableCol
            width: parent.width - 24
            x: 12
            y: 26
            spacing: 0

            // Encabezados
            Rectangle {
                width: parent.width
                height: 36
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                radius: 6

                Row {
                    anchors.fill: parent

                    Repeater {
                        id: headerRepeater
                        model: root.parsedTable ? root.parsedTable.headers : []

                        delegate: Rectangle {
                            id: headerCell
                            property int colIndex: index
                            property alias textInput: hInput
                            width: tableCol.width / Math.max(1, root.parsedTable.headers.length)
                            height: parent.height
                            color: "transparent"
                            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                            border.width: 1

                            // Modo lectura: Text con RichText y clic en enlaces
                            Text {
                                id: hViewText
                                visible: !root.isEditing
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: Text.AlignVCenter
                                text: Inline.inlineToHtml(modelData, {
                                    linkColor: "" + Theme.accent, highlightBg: EditorMetrics.highlightBg,
                                    baseFolder: root.editor ? root.editor.imgBaseFolder : "",
                                    imageSkipMissing: true,
                                    imageExists: root.editor ? root.editor.imageExistsFn : null,
                                    probeTick: NotesService.imageProbeSeq,
                                    searchQuery: root.editor ? root.editor.searchQuery : "",
                                    searchHighlightBg: root.editor ? ("" + root.editor.searchHighlightColor) : "",
                                    searchHighlightActiveBg: (root.editor && root.blockData) ? root.editor.searchActiveBg(root.blockData.bid, colIndex) : "",
                                    searchActiveOrdinal: (root.editor && root.blockData) ? root.editor.searchActiveOrdinal(root.blockData.bid, colIndex) : -1,
                                    searchHighlightActiveFg: (root.editor && root.blockData) ? root.editor.searchActiveFg(root.blockData.bid, colIndex) : ""
                                })
                                textFormat: Text.RichText
                                font.family: Theme.fontFamily
                                font.pixelSize: EditorMetrics.fs(Theme.fontSizeCaption + 1)
                                font.bold: true
                                color: Theme.text
                                elide: Text.ElideRight
                                horizontalAlignment: root._getAlignment(colIndex)

                                HoverHandler {
                                    enabled: parent.hoveredLink !== ""
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: hViewText.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
                                    onClicked: (mouse) => {
                                        var link = hViewText.linkAt(mouse.x, mouse.y);
                                        if (link && link !== "") {
                                            if (root.editor && typeof root.editor.handleLink === "function") {
                                                root.editor.handleLink(link);
                                            }
                                            return;
                                        }
                                        if (root.editor) {
                                            root.editor.requestEditBlock(root.blockData.bid);
                                            root.focusCell(-1, colIndex);
                                        }
                                    }
                                }
                            }

                            // Modo edición: TextInput y botón de alternar alineación
                            RowLayout {
                                visible: root.isEditing
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 4

                                TextInput {
                                    id: hInput
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    horizontalAlignment: root._getAlignment(colIndex)
                                    text: (typeof modelData === "string") ? modelData : ""
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: EditorMetrics.fs(Theme.fontSizeCaption + 1)
                                    font.bold: true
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

                                    onActiveFocusChanged: {
                                        if (activeFocus) {
                                            root.focusedRow = -1;
                                            root.focusedCol = colIndex;
                                        }
                                    }

                                    onTextEdited: {
                                        root._notifyCellChange(-1, colIndex, hInput.text);
                                    }

                                    Keys.onTabPressed: (event) => root._handleCellTab(-1, colIndex, event)
                                    Keys.onBacktabPressed: (event) => root._handleCellBacktab(-1, colIndex, event)
                                    Keys.onReturnPressed: (event) => root._handleCellReturn(-1, colIndex, event)
                                    Keys.onEnterPressed: (event) => root._handleCellReturn(-1, colIndex, event)
                                    Keys.onUpPressed: (event) => root._handleCellUp(-1, colIndex, event)
                                    Keys.onDownPressed: (event) => root._handleCellDown(-1, colIndex, event)
                                    Keys.onLeftPressed: (event) => root._handleCellLeft(-1, colIndex, hInput, event)
                                    Keys.onRightPressed: (event) => root._handleCellRight(-1, colIndex, hInput, event)
                                    Keys.onEscapePressed: (event) => root._handleCellEscape(event)
                                    Keys.onPressed: (event) => root._handleCellSpecialKeys(event)
                                }

                                Rectangle {
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: 4
                                    color: alignMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"

                                    Image {
                                        anchors.centerIn: parent
                                        width: 14; height: 14
                                        source: root._getAlignIcon(colIndex)
                                        sourceSize: Qt.size(14, 14)
                                        opacity: root._getAlign(colIndex) === "none" ? 0.4 : 0.9
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: Theme.accent
                                        }
                                    }

                                    MouseArea {
                                        id: alignMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.toggleAlignment(colIndex);
                                            hInput.forceActiveFocus();
                                        }
                                    }

                                    EditorToolTip {
                                        label: {
                                            var a = root._getAlign(colIndex);
                                            if (a === "center") return I18n.t("notes.align_center", "Alineación: centro");
                                            if (a === "right") return I18n.t("notes.align_right", "Alineación: derecha");
                                            if (a === "left") return I18n.t("notes.align_left", "Alineación: izquierda");
                                            return I18n.t("notes.align_none", "Alineación: predeterminada");
                                        }
                                        show: alignMa.containsMouse
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Filas de datos
            Repeater {
                id: rowsRepeater
                model: root.parsedTable ? root.parsedTable.rows : []

                delegate: Rectangle {
                    id: rowRect
                    readonly property int rowIndex: index
                    width: tableCol.width
                    height: 32
                    color: rowIndex % 2 === 1 ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.03) : "transparent"

                    function getCellDelegate(c) {
                        return cellRepeater.itemAt(c);
                    }

                    Row {
                        anchors.fill: parent

                        Repeater {
                            id: cellRepeater
                            model: modelData

                            delegate: Rectangle {
                                id: dataCell
                                property int colIndex: index
                                property alias textInput: cellInput
                                width: tableCol.width / Math.max(1, root.parsedTable.headers.length)
                                height: parent.height
                                color: "transparent"
                                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                                border.width: 1

                                // Modo lectura: RichText con detección de enlaces
                                Text {
                                    id: cellViewText
                                    visible: !root.isEditing
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: Text.AlignVCenter
                                    text: Inline.inlineToHtml(modelData, {
                                        linkColor: "" + Theme.accent, highlightBg: EditorMetrics.highlightBg,
                                        baseFolder: root.editor ? root.editor.imgBaseFolder : "",
                                        imageSkipMissing: true,
                                        imageExists: root.editor ? root.editor.imageExistsFn : null,
                                        probeTick: NotesService.imageProbeSeq,
                                        searchQuery: root.editor ? root.editor.searchQuery : "",
                                        searchHighlightBg: root.editor ? ("" + root.editor.searchHighlightColor) : "",
                                        searchHighlightActiveBg: (root.editor && root.blockData && root.parsedTable) ? root.editor.searchActiveBg(root.blockData.bid, root.parsedTable.headers.length + rowRect.rowIndex * root.parsedTable.headers.length + colIndex) : "",
                                        searchActiveOrdinal: (root.editor && root.blockData && root.parsedTable) ? root.editor.searchActiveOrdinal(root.blockData.bid, root.parsedTable.headers.length + rowRect.rowIndex * root.parsedTable.headers.length + colIndex) : -1,
                                        searchHighlightActiveFg: (root.editor && root.blockData && root.parsedTable) ? root.editor.searchActiveFg(root.blockData.bid, root.parsedTable.headers.length + rowRect.rowIndex * root.parsedTable.headers.length + colIndex) : ""
                                    })
                                    textFormat: Text.RichText
                                    font.family: Theme.fontFamily
                                    font.pixelSize: EditorMetrics.caption
                                    color: Theme.text
                                    elide: Text.ElideRight
                                    horizontalAlignment: root._getAlignment(colIndex)

                                    HoverHandler {
                                        enabled: parent.hoveredLink !== ""
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: cellViewText.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
                                        onClicked: (mouse) => {
                                            var link = cellViewText.linkAt(mouse.x, mouse.y);
                                            if (link && link !== "") {
                                                if (root.editor && typeof root.editor.handleLink === "function") {
                                                    root.editor.handleLink(link);
                                                }
                                                return;
                                            }
                                            if (root.editor) {
                                                root.editor.requestEditBlock(root.blockData.bid);
                                                root.focusCell(rowRect.rowIndex, colIndex);
                                            }
                                        }
                                    }
                                }

                                // Modo edición: TextInput interactivo
                                TextInput {
                                    id: cellInput
                                    visible: root.isEditing
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    horizontalAlignment: root._getAlignment(colIndex)
                                    text: (typeof modelData === "string") ? modelData : ""
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: EditorMetrics.caption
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

                                    onActiveFocusChanged: {
                                        if (activeFocus) {
                                            root.focusedRow = rowRect.rowIndex;
                                            root.focusedCol = colIndex;
                                        }
                                    }

                                    onTextEdited: {
                                        root._notifyCellChange(rowRect.rowIndex, colIndex, cellInput.text);
                                    }

                                    Keys.onTabPressed: (event) => root._handleCellTab(rowRect.rowIndex, colIndex, event)
                                    Keys.onBacktabPressed: (event) => root._handleCellBacktab(rowRect.rowIndex, colIndex, event)
                                    Keys.onReturnPressed: (event) => root._handleCellReturn(rowRect.rowIndex, colIndex, event)
                                    Keys.onEnterPressed: (event) => root._handleCellReturn(rowRect.rowIndex, colIndex, event)
                                    Keys.onUpPressed: (event) => root._handleCellUp(rowRect.rowIndex, colIndex, event)
                                    Keys.onDownPressed: (event) => root._handleCellDown(rowRect.rowIndex, colIndex, event)
                                    Keys.onLeftPressed: (event) => root._handleCellLeft(rowRect.rowIndex, colIndex, cellInput, event)
                                    Keys.onRightPressed: (event) => root._handleCellRight(rowRect.rowIndex, colIndex, cellInput, event)
                                    Keys.onEscapePressed: (event) => root._handleCellEscape(event)
                                    Keys.onPressed: (event) => root._handleCellSpecialKeys(event)
                                }
                            }
                        }
                    }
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
                onEntered: {
                    if (root.editor && root.editor.tooltipLayer) {
                        root.editor.tooltipLayer.showTooltip(addRowDot, I18n.t("notes.table_dots_hint", "Click: agregar · Click derecho: quitar"), "");
                    }
                }
                onExited: {
                    if (root.editor && root.editor.tooltipLayer) {
                        root.editor.tooltipLayer.hideTooltip();
                    }
                }
                onClicked: (mouse) => {
                    if (root.editor && root.editor.tooltipLayer) {
                        root.editor.tooltipLayer.hideTooltip();
                    }
                    if (!root._activeTable) return;
                    if (mouse.button === Qt.LeftButton) {
                        root.addNewRow();
                    } else if (mouse.button === Qt.RightButton) {
                        root.removeRowAt(root._activeTable.rows.length - 1);
                    }
                }
            }

            EditorToolTip {
                label: I18n.t("notes.table_dots_hint", "Click: agregar · Click derecho: quitar")
                show: addRowMa.containsMouse && (!root.editor || !root.editor.tooltipLayer)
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
                onEntered: {
                    if (root.editor && root.editor.tooltipLayer) {
                        root.editor.tooltipLayer.showTooltip(addColDot, I18n.t("notes.table_dots_hint", "Click: agregar · Click derecho: quitar"), "");
                    }
                }
                onExited: {
                    if (root.editor && root.editor.tooltipLayer) {
                        root.editor.tooltipLayer.hideTooltip();
                    }
                }
                onClicked: (mouse) => {
                    if (root.editor && root.editor.tooltipLayer) {
                        root.editor.tooltipLayer.hideTooltip();
                    }
                    if (!root._activeTable) return;
                    if (mouse.button === Qt.LeftButton) {
                        root.addNewCol();
                    } else if (mouse.button === Qt.RightButton) {
                        root.removeColAt(root._activeTable.headers.length - 1);
                    }
                }
            }

            EditorToolTip {
                label: I18n.t("notes.table_dots_hint", "Click: agregar · Click derecho: quitar")
                show: addColMa.containsMouse && (!root.editor || !root.editor.tooltipLayer)
            }
        }
    }

    // Modo de edición cruda como respaldo si la tabla no se puede parsear
    TextEdit {
        id: rawEditor
        visible: root.parsedTable === null
        width: parent.width
        textFormat: TextEdit.PlainText
        text: (root.blockData && typeof root.blockData.raw === "string") ? root.blockData.raw : ""
        color: Theme.text
        font.family: Theme.fontFamilyMonospace || "monospace"
        font.pixelSize: EditorMetrics.fs(Theme.fontSizeCaption + 1)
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
