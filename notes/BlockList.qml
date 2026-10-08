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

    property int activeItemIndex: -1
    property bool _internalSync: false
    property bool _loadingModel: false
    property var _itemsRawArray: []

    implicitWidth: parent ? parent.width : 400
    implicitHeight: listCol.implicitHeight + 8

    ListModel {
        id: itemsModel
    }

    function _reloadFromRaw() {
        if (!root.blockData || !root.blockData.raw) {
            root._itemsRawArray = [];
            itemsModel.clear();
            return;
        }
        root._loadingModel = true;
        var parsed = LP.parseList(root.blockData.raw);
        root._itemsRawArray = parsed;
        itemsModel.clear();
        for (var i = 0; i < parsed.length; i++) {
            var p = parsed[i];
            itemsModel.append({
                indent: p.indent || "",
                marker: p.marker || "-",
                spacingStr: p.spacing || " ",
                isTask: !!p.isTask,
                checked: !!p.checked,
                text: p.text || ""
            });
        }
        root._loadingModel = false;
    }

    onBlockDataChanged: {
        if (!root._internalSync) {
            var curSerialized = LP.serializeList(root._itemsRawArray);
            if (root.blockData && root.blockData.raw === curSerialized) {
                return;
            }
            if (root.isEditing) {
                return;
            }
            _reloadFromRaw();
        }
    }

    onIsEditingChanged: {
        if (!isEditing) {
            _reloadFromRaw();
        }
    }

    Component.onCompleted: {
        _reloadFromRaw();
    }

    function _notifyRawChanged() {
        var raw = LP.serializeList(root._itemsRawArray);
        if (root.blockData && root.blockData.raw === raw) return;
        root._internalSync = true;
        if (root.blockData) {
            root.blockData.raw = raw;
        }
        if (root.editor && root.blockData) {
            root.editor.onBlockRawChanged(root.blockData.bid, raw);
        }
        root._internalSync = false;
    }

    function _renumberOrderedList(startIdx) {
        if (!root._itemsRawArray || startIdx < 0 || startIdx >= root._itemsRawArray.length) return;
        var baseIndent = root._itemsRawArray[startIdx].indent || "";
        var prevNum = 0;
        if (startIdx > 0 && (root._itemsRawArray[startIdx - 1].indent || "") === baseIndent) {
            prevNum = parseInt(root._itemsRawArray[startIdx - 1].marker, 10) || 0;
        }
        for (var j = startIdx; j < root._itemsRawArray.length; j++) {
            var it = root._itemsRawArray[j];
            if ((it.indent || "") === baseIndent) {
                var isOrd = it.marker.indexOf(".") !== -1 || it.marker.indexOf(")") !== -1;
                if (isOrd) {
                    prevNum++;
                    var delim = it.marker.endsWith(")") ? ")" : ".";
                    it.marker = prevNum + delim;
                    if (j < itemsModel.count) itemsModel.setProperty(j, "marker", it.marker);
                }
            } else if ((it.indent || "").length < baseIndent.length) {
                break;
            }
        }
    }

    function _insertItem(idx, item) {
        root._loadingModel = true;
        root._itemsRawArray.splice(idx, 0, item);
        itemsModel.insert(idx, {
            indent: item.indent || "",
            marker: item.marker || "-",
            spacingStr: item.spacing || " ",
            isTask: !!item.isTask,
            checked: !!item.checked,
            text: item.text || ""
        });
        _renumberOrderedList(idx + 1);
        root._loadingModel = false;
        root._notifyRawChanged();
    }

    function _removeItem(idx) {
        root._loadingModel = true;
        root._itemsRawArray.splice(idx, 1);
        itemsModel.remove(idx);
        _renumberOrderedList(idx);
        root._loadingModel = false;
        root._notifyRawChanged();
    }

    function _focusItem(idx, pos) {
        if (idx < 0 || idx >= itemsRepeater.count) return;
        var itemDelegate = itemsRepeater.itemAt(idx);
        if (itemDelegate && typeof itemDelegate.focusInput === "function") {
            itemDelegate.focusInput(pos);
            root.activeItemIndex = idx;
            if (root.editor && root.blockData && root.editor.activeBlockBid !== root.blockData.bid) {
                root.editor.requestEditBlock(root.blockData.bid);
            }
        }
    }

    function getRaw() {
        // Recolectar texto fresco de cada delegate activo
        for (var i = 0; i < itemsRepeater.count; i++) {
            var del = itemsRepeater.itemAt(i);
            if (del && typeof del.getCurrentText === "function") {
                root._itemsRawArray[i].text = del.getCurrentText();
            }
        }
        return LP.serializeList(root._itemsRawArray);
    }

    function getTextEdit() {
        if (root.activeItemIndex >= 0 && root.activeItemIndex < itemsRepeater.count) {
            var del = itemsRepeater.itemAt(root.activeItemIndex);
            if (del && typeof del.getTextEdit === "function") {
                return del.getTextEdit();
            }
        }
        if (itemsRepeater.count > 0) {
            var firstDel = itemsRepeater.itemAt(0);
            if (firstDel && typeof firstDel.getTextEdit === "function") {
                return firstDel.getTextEdit();
            }
        }
        return null;
    }

    function focusInput(cursorPos) {
        if (itemsRepeater.count > 0) {
            var targetIdx = 0;
            if (cursorPos === -1) {
                targetIdx = itemsRepeater.count - 1;
            } else if (root.activeItemIndex >= 0 && root.activeItemIndex < itemsRepeater.count) {
                targetIdx = root.activeItemIndex;
            }
            _focusItem(targetIdx, cursorPos);
        }
    }

    // Columna de ítems: renderizado y edición in-situ
    Column {
        id: listCol
        width: parent.width
        spacing: 6

        Repeater {
            id: itemsRepeater
            model: itemsModel

            delegate: RowLayout {
                id: itemRow
                width: listCol.width
                spacing: 8

                required property int index
                required property string indent
                required property string marker
                required property var spacingStr
                required property bool isTask
                required property bool checked
                required property string text

                function focusInput(pos) {
                    if (!root.isEditing && root.editor && root.blockData && root.editor.activeBlockBid !== root.blockData.bid) {
                        root.editor.requestEditBlock(root.blockData.bid);
                    }
                    Qt.callLater(() => {
                        lineEdit.forceActiveFocus();
                        if (pos === -1) {
                            lineEdit.cursorPosition = lineEdit.length;
                        } else if (typeof pos === "object" && pos !== null && typeof pos.x === "number") {
                            lineEdit.cursorPosition = lineEdit.positionAt(pos.x, pos.y);
                        } else if (typeof pos === "number" && pos >= 0) {
                            lineEdit.cursorPosition = Math.min(lineEdit.length, pos);
                        } else if (!lineEdit.activeFocus) {
                            lineEdit.cursorPosition = lineEdit.length;
                        }
                    });
                }

                function getCurrentText() {
                    return (typeof lineEdit.getText === "function") ? lineEdit.getText(0, lineEdit.length) : lineEdit.text;
                }

                function getTextEdit() {
                    return lineEdit;
                }

                // Sangría visual según espacios iniciales
                Item {
                    Layout.preferredWidth: Math.max(0, (itemRow.indent.length * 8))
                    Layout.fillHeight: true
                    visible: Layout.preferredWidth > 0
                }

                // Checkbox interactivo siempre visible si es tarea
                Item {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    visible: itemRow.isTask

                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: Theme.iconsPath + (itemRow.checked ? "check-box.svg" : "check-box-outline-blank.svg")
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: itemRow.checked ? Theme.accent : Theme.muted
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var newChecked = !itemRow.checked;
                            itemsModel.setProperty(itemRow.index, "checked", newChecked);
                            root._itemsRawArray[itemRow.index].checked = newChecked;
                            root._notifyRawChanged();
                        }
                    }
                }

                // Viñeta o número si no es tarea
                Text {
                    Layout.preferredWidth: itemRow.marker.length > 2 ? 24 : 16
                    visible: !itemRow.isTask
                    text: itemRow.marker.indexOf(".") !== -1 || itemRow.marker.indexOf(")") !== -1 ? itemRow.marker : "•"
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    font.bold: true
                    horizontalAlignment: Text.AlignRight
                }

                // Vista renderizada cuando no se edita el bloque (con soporte completo de enlaces y RichText)
                Text {
                    id: listViewText
                    visible: !root.isEditing
                    Layout.fillWidth: true
                    textFormat: Text.RichText
                    text: Inline.inlineToHtml(itemRow.text, { linkColor: "" + Theme.accent })
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    wrapMode: Text.Wrap
                    opacity: (itemRow.isTask && itemRow.checked) ? 0.55 : 1.0
                    font.strikeout: (itemRow.isTask && itemRow.checked)

                    onLinkActivated: (link) => {
                        if (root.editor && typeof root.editor.handleLink === "function") {
                            root.editor.handleLink(link);
                        }
                    }

                    HoverHandler {
                        enabled: parent.hoveredLink !== ""
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: listViewText.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
                        onClicked: (mouse) => {
                            var link = listViewText.linkAt(mouse.x, mouse.y);
                            if (link && link !== "") {
                                if (root.editor && typeof root.editor.handleLink === "function") {
                                    root.editor.handleLink(link);
                                }
                                return;
                            }
                            itemRow.focusInput({ x: mouse.x, y: mouse.y });
                        }
                    }
                }

                // Editor de texto enriquecido in-situ para esta línea
                TextEdit {
                    id: lineEdit
                    visible: root.isEditing
                    Layout.fillWidth: true
                    textFormat: TextEdit.RichText
                    text: Inline.formatForLiveEditing(itemRow.text)
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    selectedTextColor: Theme.text
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                    opacity: (itemRow.isTask && itemRow.checked) ? 0.55 : 1.0
                    font.strikeout: (itemRow.isTask && itemRow.checked)
                    activeFocusOnTab: false

                    cursorDelegate: Component {
                        Rectangle {
                            visible: parent.cursorVisible && parent.activeFocus
                            width: 2.5
                            radius: 1.25
                            color: Theme.accent
                        }
                    }

                    property bool _syncingLocal: false

                    onActiveFocusChanged: {
                        if (activeFocus) {
                            root.activeItemIndex = itemRow.index;
                            if (root.editor && root.blockData && root.editor.activeBlockBid !== root.blockData.bid) {
                                root.editor.requestEditBlock(root.blockData.bid);
                            }
                        }
                    }

                    onTextChanged: {
                        if (_syncingLocal || root._loadingModel) return;
                        if (itemRow.index >= 0 && itemRow.index < root._itemsRawArray.length) {
                            var cleanText = (typeof lineEdit.getText === "function") ? lineEdit.getText(0, lineEdit.length) : lineEdit.text;
                            if (root._itemsRawArray[itemRow.index].text !== cleanText) {
                                root._itemsRawArray[itemRow.index].text = cleanText;
                                root._notifyRawChanged();
                            }
                        }
                    }

                    Keys.onReturnPressed: (event) => {
                        var pos = lineEdit.cursorPosition;
                        var fullTxt = (typeof lineEdit.getText === "function") ? lineEdit.getText(0, lineEdit.length) : lineEdit.text;
                        var curItem = root._itemsRawArray[itemRow.index];

                        if (fullTxt.trim() === "") {
                            // Ítem vacío: salir de la lista / eliminar ítem
                            if (root._itemsRawArray.length <= 1) {
                                if (root.editor && root.blockData) {
                                    root.editor.convertBlockType(root.blockData.bid, "paragraph", "");
                                }
                            } else {
                                var curIdx = itemRow.index;
                                root._removeItem(curIdx);
                                if (curIdx >= root._itemsRawArray.length) {
                                    if (root.editor && root.blockData) {
                                        if (typeof root.editor.insertParagraphAfter === "function") {
                                            root.editor.insertParagraphAfter(root.blockData.bid);
                                        } else {
                                            root.editor.handleBlockEnter(root.blockData.bid, root.blockData.raw.length);
                                        }
                                    }
                                } else {
                                    root._focusItem(curIdx, 0);
                                }
                            }
                            event.accepted = true;
                            return;
                        }

                        // Dividir texto si Enter se presionó en el medio
                        var textBefore = fullTxt.substring(0, pos);
                        var textAfter = fullTxt.substring(pos);

                        curItem.text = textBefore;
                        _syncingLocal = true;
                        lineEdit.text = Inline.formatForLiveEditing(textBefore);
                        _syncingLocal = false;

                        var nextMarker = curItem.marker;
                        var isOrdered = (nextMarker.indexOf(".") !== -1 || nextMarker.indexOf(")") !== -1);
                        if (isOrdered) {
                            var num = parseInt(nextMarker, 10);
                            var delim = nextMarker.endsWith(")") ? ")" : ".";
                            nextMarker = (!isNaN(num) ? (num + 1) : 1) + delim;
                        }

                        var newItem = {
                            indent: curItem.indent,
                            marker: nextMarker,
                            spacing: curItem.spacing || " ",
                            isTask: curItem.isTask,
                            checked: false,
                            text: textAfter
                        };

                        var insertIdx = itemRow.index + 1;
                        root._insertItem(insertIdx, newItem);
                        Qt.callLater(() => {
                            root._focusItem(insertIdx, 0);
                        });
                        event.accepted = true;
                    }

                    Keys.onEnterPressed: (event) => {
                        Keys.onReturnPressed(event);
                    }

                    Keys.onPressed: (event) => {
                        if (event.modifiers & Qt.ControlModifier) {
                            if (event.key === Qt.Key_Z) {
                                if (root.editor) {
                                    if (event.modifiers & Qt.ShiftModifier) {
                                        root.editor.redo();
                                    } else {
                                        root.editor.undo();
                                    }
                                }
                                event.accepted = true;
                                return;
                            }
                            if (event.key === Qt.Key_Y) {
                                if (root.editor) root.editor.redo();
                                event.accepted = true;
                                return;
                            }
                        }

                        if (event.key === Qt.Key_Backspace) {
                            if (lineEdit.cursorPosition === 0 && lineEdit.selectionStart === lineEdit.selectionEnd) {
                                var fullTxt = (typeof lineEdit.getText === "function") ? lineEdit.getText(0, lineEdit.length) : lineEdit.text;
                                if (fullTxt.trim() === "") {
                                    if (root._itemsRawArray.length <= 1) {
                                        if (root.editor && root.blockData) {
                                            root.editor.handleBlockBackspaceAtStart(root.blockData.bid);
                                        }
                                    } else {
                                        var prevIdx = Math.max(0, itemRow.index - 1);
                                        root._removeItem(itemRow.index);
                                        root._focusItem(prevIdx, -1);
                                    }
                                    event.accepted = true;
                                    return;
                                } else if (itemRow.index > 0) {
                                    var prevItem = root._itemsRawArray[itemRow.index - 1];
                                    var prevLen = prevItem.text.length;
                                    prevItem.text += fullTxt;
                                    var removeIdx = itemRow.index;
                                    root._removeItem(removeIdx);
                                    root._focusItem(removeIdx - 1, prevLen);
                                    event.accepted = true;
                                    return;
                                } else if (itemRow.index === 0) {
                                    var curIt = root._itemsRawArray[0];
                                    if (curIt.indent.length >= 2) {
                                        curIt.indent = curIt.indent.substring(2);
                                        root._notifyRawChanged();
                                        root._reloadFromRaw();
                                        root._focusItem(0, 0);
                                        event.accepted = true;
                                        return;
                                    } else if (root._itemsRawArray.length <= 1) {
                                        if (root.editor && root.blockData) {
                                            root.editor.convertBlockType(root.blockData.bid, "paragraph", fullTxt);
                                            event.accepted = true;
                                            return;
                                        }
                                    } else if (fullTxt.trim() === "") {
                                        root._removeItem(0);
                                        root._focusItem(0, 0);
                                        event.accepted = true;
                                        return;
                                    }
                                }
                            }
                        } else if (event.key === Qt.Key_Tab) {
                            if (itemRow.index > 0) {
                                var prevIndent = root._itemsRawArray[itemRow.index - 1].indent || "";
                                var curIndent = root._itemsRawArray[itemRow.index].indent || "";
                                var maxIndentLen = prevIndent.length + 2;
                                if (curIndent.length < maxIndentLen && curIndent.length < 6) {
                                    root._itemsRawArray[itemRow.index].indent += "  ";
                                    root._notifyRawChanged();
                                    root._reloadFromRaw();
                                    root._focusItem(itemRow.index, lineEdit.cursorPosition);
                                }
                            }
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Backtab) {
                            var curIndent = root._itemsRawArray[itemRow.index].indent;
                            if (curIndent.length >= 2) {
                                root._itemsRawArray[itemRow.index].indent = curIndent.substring(2);
                            } else {
                                root._itemsRawArray[itemRow.index].indent = "";
                            }
                            root._notifyRawChanged();
                            root._reloadFromRaw();
                            root._focusItem(itemRow.index, lineEdit.cursorPosition);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up) {
                            if (event.modifiers & Qt.ShiftModifier) return;
                            var curUpY = lineEdit.positionToRectangle(lineEdit.cursorPosition).y;
                            var topY = lineEdit.positionToRectangle(0).y;
                            if (curUpY <= topY + 4) {
                                if (itemRow.index > 0) {
                                    root._focusItem(itemRow.index - 1, -1);
                                    event.accepted = true;
                                } else if (itemRow.index === 0) {
                                    if (root.editor && root.blockData) root.editor.focusPreviousBlock(root.blockData.bid);
                                    event.accepted = true;
                                }
                            }
                        } else if (event.key === Qt.Key_Down) {
                            if (event.modifiers & Qt.ShiftModifier) return;
                            var curDownY = lineEdit.positionToRectangle(lineEdit.cursorPosition).y;
                            var botY = lineEdit.positionToRectangle(lineEdit.length).y;
                            if (curDownY >= botY - 4) {
                                if (itemRow.index < root._itemsRawArray.length - 1) {
                                    root._focusItem(itemRow.index + 1, 0);
                                    event.accepted = true;
                                } else if (itemRow.index === root._itemsRawArray.length - 1) {
                                    if (root.editor && root.blockData) root.editor.focusNextBlock(root.blockData.bid);
                                    event.accepted = true;
                                }
                            }
                        } else if (event.key === Qt.Key_Left) {
                            if (event.modifiers & Qt.ShiftModifier) return;
                            if (lineEdit.cursorPosition === 0 && lineEdit.selectionStart === lineEdit.selectionEnd) {
                                if (itemRow.index > 0) {
                                    root._focusItem(itemRow.index - 1, -1);
                                    event.accepted = true;
                                } else if (itemRow.index === 0) {
                                    if (root.editor && root.blockData) root.editor.focusPreviousBlock(root.blockData.bid);
                                    event.accepted = true;
                                }
                            }
                        } else if (event.key === Qt.Key_Right) {
                            if (event.modifiers & Qt.ShiftModifier) return;
                            if (lineEdit.cursorPosition === lineEdit.length && lineEdit.selectionStart === lineEdit.selectionEnd) {
                                if (itemRow.index < root._itemsRawArray.length - 1) {
                                    root._focusItem(itemRow.index + 1, 0);
                                    event.accepted = true;
                                } else if (itemRow.index === root._itemsRawArray.length - 1) {
                                    if (root.editor && root.blockData) root.editor.focusNextBlock(root.blockData.bid);
                                    event.accepted = true;
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        propagateComposedEvents: true
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton && root.editor && root.editor.contextMenu) {
                                lineEdit.forceActiveFocus();
                                root.editor.contextMenu.open(lineEdit);
                            }
                        }
                    }
                }
            }
        }
    }
}
