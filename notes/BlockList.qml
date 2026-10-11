import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Window
import quickshell 1.0
import "."
import "ListParser.js" as LP
import "Inline.js" as Inline
import "ImageProbe.js" as ImageProbe

Item {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null
    property bool isSelected: false

    // Tamaños de encabezado (mismos que BlockHeading) para ítems tipo "* ## título"
    readonly property var headingSizes: ({
        1: EditorMetrics.fs(Theme.fontSizeTitle + 8),
        2: EditorMetrics.fs(Theme.fontSizeTitle + 4),
        3: EditorMetrics.title,
        4: EditorMetrics.fs(Theme.fontSizeBody + 2),
        5: EditorMetrics.body,
        6: EditorMetrics.fs(Theme.fontSizeCaption + 1)
    })

    // Métricas de la primera línea del texto: las celdas de viñeta/número y
    // checkbox miden exactamente eso, con el glifo centrado (re-spec punto 5).
    // Así el marcador queda alineado con la primera línea aunque el ítem crezca.
    readonly property int firstLineH: markerFm.height
    FontMetrics {
        id: markerFm
        font.family: Theme.fontFamily
        font.pixelSize: EditorMetrics.body
    }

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
        if (idx < 0) return;
        var attempts = 0;
        var attemptFocus = function() {
            var itemDelegate = (idx < itemsRepeater.count) ? itemsRepeater.itemAt(idx) : null;
            if (!itemDelegate || typeof itemDelegate.focusInput !== "function") {
                attempts++;
                if (attempts < 10) Qt.callLater(attemptFocus);
                return;
            }
            if (root.editor && root.blockData && root.editor.activeBlockBid !== root.blockData.bid) {
                root.editor.requestEditBlock(root.blockData.bid);
            }
            root.activeItemIndex = idx;
            itemDelegate.focusInput(pos);
        };
        attemptFocus();
    }

    function handleItemReturn(itemIdx, cursorPos, fullTxt) {
        if (!root._itemsRawArray || itemIdx < 0 || itemIdx >= root._itemsRawArray.length) return;
        var curItem = root._itemsRawArray[itemIdx];
        var editorRef = root.editor;
        var bidRef = root.blockData ? root.blockData.bid : -1;

        if (fullTxt.trim() === "") {
            // Ítem anidado vacío: reducir un nivel de sangría antes de salir
            if (curItem.indent && curItem.indent.length >= 2) {
                curItem.indent = curItem.indent.substring(2);
                root._notifyRawChanged();
                root._reloadFromRaw();
                Qt.callLater(() => {
                    root._focusItem(itemIdx, 0);
                });
                return;
            }
            // Ítem vacío nivel 0: salir de la lista / eliminar ítem
            if (root._itemsRawArray.length <= 1) {
                if (editorRef && bidRef !== -1) {
                    editorRef.convertBlockType(bidRef, "paragraph", "");
                }
            } else {
                root._removeItem(itemIdx);
                if (itemIdx >= root._itemsRawArray.length) {
                    // Era el último ítem de la lista: crear nuevo párrafo a continuación
                    if (editorRef && bidRef !== -1) {
                        if (typeof editorRef.insertParagraphAfter === "function") {
                            editorRef.insertParagraphAfter(bidRef);
                        } else if (typeof editorRef.handleBlockEnter === "function") {
                            editorRef.handleBlockEnter(bidRef, 0);
                        }
                    }
                } else {
                    root._focusItem(itemIdx, 0);
                }
            }
            return;
        }

        // Si el cursor está al inicio del texto (cursorPos === 0 o solo espacios antes)
        if (cursorPos === 0 || fullTxt.substring(0, cursorPos).trim() === "") {
            // Enter con el cursor al inicio de un ítem con texto: insertar un ítem vacío ARRIBA y dejar el cursor en el ítem original
            var emptyAbove = {
                indent: curItem.indent,
                marker: curItem.marker,
                spacing: curItem.spacing || " ",
                isTask: curItem.isTask,
                checked: false,
                text: ""
            };
            root._insertItem(itemIdx, emptyAbove);
            root._focusItem(itemIdx + 1, 0);
            return;
        }

        // Dividir texto si Enter se presionó en el medio o al final
        var textBefore = fullTxt.substring(0, cursorPos);
        var textAfter = fullTxt.substring(cursorPos);

        curItem.text = textBefore;
        if (itemIdx < itemsModel.count) {
            itemsModel.setProperty(itemIdx, "text", textBefore);
        }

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

        var insertIdx = itemIdx + 1;
        root._insertItem(insertIdx, newItem);
        root._focusItem(insertIdx, 0);
    }

    function handleItemBackspace(itemIdx, cursorPos, fullTxt) {
        if (!root._itemsRawArray || itemIdx < 0 || itemIdx >= root._itemsRawArray.length) return false;
        var editorRef = root.editor;
        var bidRef = root.blockData ? root.blockData.bid : -1;

        if (cursorPos === 0) {
            var curTaskItem = root._itemsRawArray[itemIdx];
            if (curTaskItem && curTaskItem.isTask) {
                curTaskItem.isTask = false;
                curTaskItem.checked = false;
                if (itemIdx < itemsModel.count) {
                    itemsModel.setProperty(itemIdx, "isTask", false);
                    itemsModel.setProperty(itemIdx, "checked", false);
                }
                root._notifyRawChanged();
                return true;
            }
        }

        if (cursorPos === 0 || fullTxt.substring(0, cursorPos).trim() === "") {
            if (fullTxt.trim() === "") {
                if (root._itemsRawArray.length <= 1) {
                    if (editorRef && bidRef !== -1) {
                        editorRef.convertBlockType(bidRef, "paragraph", "");
                    }
                } else {
                    var prevIdx = Math.max(0, itemIdx - 1);
                    root._removeItem(itemIdx);
                    Qt.callLater(() => {
                        root._focusItem(prevIdx, -1);
                    });
                }
                return true;
            } else if (itemIdx === 0) {
                var curIt = root._itemsRawArray[0];
                if (curIt.indent.length >= 2) {
                    curIt.indent = curIt.indent.substring(2);
                    root._notifyRawChanged();
                    root._reloadFromRaw();
                    Qt.callLater(() => {
                        root._focusItem(0, 0);
                    });
                    return true;
                } else {
                    // Backspace al principio del primer ítem -> borrar viñeta y convertir a párrafo
                    root._itemsRawArray[0].text = fullTxt;
                    root._notifyRawChanged();
                    if (editorRef && bidRef !== -1 && typeof editorRef.unbulletListItem === "function") {
                        editorRef.unbulletListItem(bidRef, 0);
                        return true;
                    } else if (editorRef && bidRef !== -1) {
                        editorRef.convertBlockType(bidRef, "paragraph", fullTxt.trim());
                        return true;
                    }
                }
            } else if (itemIdx > 0) {
                var curIt = root._itemsRawArray[itemIdx];
                if (curIt.indent.length >= 2) {
                    curIt.indent = curIt.indent.substring(2);
                    root._notifyRawChanged();
                    root._reloadFromRaw();
                    Qt.callLater(() => {
                        root._focusItem(itemIdx, 0);
                    });
                    return true;
                }
                var prevItem = root._itemsRawArray[itemIdx - 1];
                var prevLen = prevItem.text.length;
                prevItem.text += fullTxt;
                if (itemIdx - 1 < itemsModel.count) {
                    itemsModel.setProperty(itemIdx - 1, "text", prevItem.text);
                }
                root._removeItem(itemIdx);
                Qt.callLater(() => {
                    root._focusItem(itemIdx - 1, prevLen);
                });
                return true;
            }
        }
        return false;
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
        var targetIdx = 0;
        if (cursorPos === -1 && itemsRepeater.count > 0) {
            targetIdx = itemsRepeater.count - 1;
        } else if (root.activeItemIndex >= 0 && (itemsRepeater.count === 0 || root.activeItemIndex < itemsRepeater.count)) {
            targetIdx = root.activeItemIndex;
        }
        _focusItem(targetIdx, cursorPos);
    }

    // F2: confirma la coincidencia activa dentro del ítem indicado, con el cursor
    // justo al final del match (coords del texto del ítem, como lo edita lineEdit)
    function focusSearchMatch(itemIndex, cursorPos) {
        if (itemIndex === undefined || itemIndex === null || itemIndex < 0 || itemIndex >= itemsRepeater.count) {
            root.focusInput(cursorPos);
            return;
        }
        root.activeItemIndex = itemIndex;
        _focusItem(itemIndex, cursorPos);
    }

    function selectRange(start, end) {
        var s = Math.min(start, end);
        var e = Math.max(start, end);
        var offset = 0;
        for (var i = 0; i < itemsRepeater.count; i++) {
            var del = itemsRepeater.itemAt(i);
            if (!del) continue;
            var len = (typeof del.getTextLength === "function") ? del.getTextLength() : 0;
            var itemStart = offset;
            var itemEnd = offset + len;
            offset += len + 1;

            if (e <= itemStart || s >= itemEnd) {
                if (typeof del.clearTextSelection === "function") del.clearTextSelection();
            } else if (s <= itemStart && e >= itemEnd) {
                if (typeof del.selectAllText === "function") del.selectAllText();
            } else {
                var localS = Math.max(0, s - itemStart);
                var localE = Math.min(len, e - itemStart);
                if (typeof del.selectRange === "function") del.selectRange(localS, localE);
            }
        }
    }

    function selectAllText() {
        for (var i = 0; i < itemsRepeater.count; i++) {
            var del = itemsRepeater.itemAt(i);
            if (del && typeof del.selectAllText === "function") {
                del.selectAllText();
            }
        }
    }

    function clearTextSelection() {
        for (var i = 0; i < itemsRepeater.count; i++) {
            var del = itemsRepeater.itemAt(i);
            if (del && typeof del.clearTextSelection === "function") {
                del.clearTextSelection();
            }
        }
    }

    function getCharPosAt(lx, ly) {
        var offset = 0;
        for (var i = 0; i < itemsRepeater.count; i++) {
            var del = itemsRepeater.itemAt(i);
            if (!del) continue;
            var len = (typeof del.getTextLength === "function") ? del.getTextLength() : 0;
            if (ly >= del.y && ly <= del.y + del.height) {
                var localPos = (typeof del.getCharPosAt === "function") ? del.getCharPosAt(lx, ly - del.y) : 0;
                return offset + localPos;
            }
            if (i === itemsRepeater.count - 1 && ly > del.y + del.height) {
                return offset + len;
            }
            offset += len + 1;
        }
        return 0;
    }

    function getTextLength() {
        var total = 0;
        for (var i = 0; i < itemsRepeater.count; i++) {
            var del = itemsRepeater.itemAt(i);
            if (!del) continue;
            var len = (typeof del.getTextLength === "function") ? del.getTextLength() : 0;
            total += len + (i < itemsRepeater.count - 1 ? 1 : 0);
        }
        return total;
    }

    function getSelectedText() {
        var parts = [];
        for (var i = 0; i < itemsRepeater.count; i++) {
            var del = itemsRepeater.itemAt(i);
            if (del && typeof del.getSelectedText === "function") {
                var st = del.getSelectedText();
                if (st !== "") parts.push(st);
            }
        }
        return parts.join("\n");
    }

    function getTextContent() {
        var parts = [];
        for (var i = 0; i < itemsRepeater.count; i++) {
            var del = itemsRepeater.itemAt(i);
            if (del && typeof del.getCurrentText === "function") {
                parts.push(del.getCurrentText());
            }
        }
        return parts.join("\n");
    }

    function deleteSelectedText() {
        for (var i = 0; i < itemsRepeater.count; i++) {
            var del = itemsRepeater.itemAt(i);
            if (del && typeof del.deleteSelectedText === "function") {
                del.deleteSelectedText();
            }
        }
        _notifyRawChanged();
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

                readonly property var rootBlock: root

                required property int index
                required property string indent
                required property string marker
                required property var spacingStr
                required property bool isTask
                required property bool checked
                required property string text

                function focusInput(pos) {
                    var r = itemRow.rootBlock || (typeof root !== "undefined" ? root : null);
                    if (!r) return;
                    if (!r.isEditing && r.editor && r.blockData && r.editor.activeBlockBid !== r.blockData.bid) {
                        r.editor.requestEditBlock(r.blockData.bid);
                    }
                    var applyFocus = () => {
                        if (!lineEdit) return;
                        lineEdit.forceActiveFocus();
                        if (pos === -1) {
                            lineEdit.cursorPosition = lineEdit.length;
                        } else if (typeof pos === "object" && pos !== null && typeof pos.x === "number") {
                            lineEdit.cursorPosition = lineEdit.positionAt(pos.x, pos.y);
                        } else if (typeof pos === "number" && pos >= 0) {
                            lineEdit.cursorPosition = Math.min(lineEdit.length, pos);
                        } else {
                            lineEdit.cursorPosition = lineEdit.length;
                        }
                    };
                    if (r && r.isEditing && lineEdit && lineEdit.visible) {
                        applyFocus();
                    }
                    Qt.callLater(applyFocus);
                }

                function getCurrentText() {
                    return Inline.plainText(lineEdit);
                }

                function getTextEdit() {
                    return lineEdit;
                }

                property bool isSelected: root.isSelected

                function selectRange(start, end) {
                    if (!lineEdit) return;
                    var s = Math.max(0, Math.min(lineEdit.length, Math.min(start, end)));
                    var e = Math.max(0, Math.min(lineEdit.length, Math.max(start, end)));
                    lineEdit.select(s, e);
                }

                function selectAllText() {
                    if (lineEdit) lineEdit.selectAll();
                }

                function clearTextSelection() {
                    if (lineEdit) lineEdit.deselect();
                }

                function getCharPosAt(lx, ly) {
                    if (!lineEdit) return 0;
                    var pt = mapToItem(lineEdit, lx, ly);
                    return lineEdit.positionAt(pt.x, pt.y);
                }

                function getTextLength() {
                    return lineEdit ? lineEdit.length : 0;
                }

                function getSelectedText() {
                    return lineEdit ? lineEdit.selectedText : "";
                }

                function deleteSelectedText() {
                    if (lineEdit && lineEdit.selectionStart !== lineEdit.selectionEnd) {
                        lineEdit.remove(lineEdit.selectionStart, lineEdit.selectionEnd);
                        if (index >= 0 && index < root._itemsRawArray.length) {
                            root._itemsRawArray[index].text = Inline.plainText(lineEdit);
                        }
                    }
                }

                // Sangría visual según espacios iniciales
                Item {
                    Layout.preferredWidth: Math.max(0, (itemRow.indent.length * 8))
                    Layout.fillHeight: true
                    visible: Layout.preferredWidth > 0
                }

                // Checkbox interactivo siempre visible si es tarea
                // (F8.2 anclado arriba, F8.9 mismo ancho de columna que viñetas)
                // F12: fundido cruzado + pop solo ante cambio de estado (no al cargar)
                Item {
                    id: checkBoxCell
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    Layout.alignment: Qt.AlignTop
                    visible: itemRow.isTask

                    property bool _popReady: false
                    transformOrigin: Item.Center
                    scale: 1.0

                    Component.onCompleted: _popReady = true

                    SequentialAnimation {
                        id: checkPopAnim
                        running: false
                        NumberAnimation { target: checkBoxCell; property: "scale"; from: 1.0; to: 0.85; duration: 90; easing.type: Easing.OutCubic }
                        NumberAnimation { target: checkBoxCell; property: "scale"; from: 0.85; to: 1.0; duration: 90; easing.type: Easing.OutCubic }
                    }

                    function kickCheckPop() {
                        if (!_popReady || !(Theme.animationsEnabled && !GamemodeService.gamemodeActive)) return;
                        checkPopAnim.restart();
                    }

                    Image {
                        id: checkBoxOff
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: Theme.iconsPath + "check-box-outline-blank.svg"
                        sourceSize: Qt.size(18, 18)
                        smooth: true
                        mipmap: true
                        opacity: itemRow.checked ? 0.0 : 1.0
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.muted
                        }

                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }
                    }

                    Image {
                        id: checkBoxOn
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: Theme.iconsPath + "check-box.svg"
                        sourceSize: Qt.size(18, 18)
                        smooth: true
                        mipmap: true
                        opacity: itemRow.checked ? 1.0 : 0.0
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }

                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }
                    }

                    Connections {
                        target: itemRow
                        function onCheckedChanged() { checkBoxCell.kickCheckPop(); }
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

                // Viñeta o número si no es tarea: caja de primera línea con el
                // glifo centrado (re-spec punto 5; misma columna que checkbox)
                Item {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: root.firstLineH
                    Layout.alignment: Qt.AlignTop
                    visible: !itemRow.isTask

                    Text {
                        anchors.centerIn: parent
                        text: itemRow.marker.indexOf(".") !== -1 || itemRow.marker.indexOf(")") !== -1 ? itemRow.marker : "•"
                        color: Theme.accent
                        font.family: Theme.fontFamily
                        font.pixelSize: EditorMetrics.body
                        font.bold: true
                    }
                }

                // Imágenes del ítem (F8.1): el <img> en RichText no escala y
                // desborda; se pintan como Image reales acotadas al ancho.
                readonly property var itemImages: Inline.extractImages(itemRow.text)
                readonly property string itemImgBase: (NotesService.activeNote && NotesService.activeNote.baseFolder) ? NotesService.activeNote.baseFolder : NotesService.notesDir

                Item {
                    Layout.fillWidth: true
                    implicitHeight: textCol.implicitHeight

                    Column {
                        id: textCol
                        width: parent.width
                        spacing: 6

                    // Vista renderizada cuando no se edita el bloque (con soporte completo de enlaces y RichText)
                    Text {
                        id: listViewText
                        visible: !root.isEditing && !itemRow.isSelected
                        width: parent.width
                        textFormat: Text.RichText
                        text: Inline.inlineToHtml(Inline.stripImages(itemRow.text), {
                            headingSizes: root.headingSizes,
                            linkColor: "" + Theme.accent,
                            searchQuery: root.editor ? root.editor.searchQuery : "",
                            searchHighlightBg: root.editor ? ("" + root.editor.searchHighlightColor) : "",
                            searchHighlightActiveBg: (root.editor && root.blockData) ? root.editor.searchActiveBg(root.blockData.bid, itemRow.index) : "",
                            searchActiveOrdinal: (root.editor && root.blockData) ? root.editor.searchActiveOrdinal(root.blockData.bid, itemRow.index) : -1,
                            searchHighlightActiveFg: (root.editor && root.blockData) ? root.editor.searchActiveFg(root.blockData.bid, itemRow.index) : ""
                        })
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: EditorMetrics.body
                        wrapMode: Text.Wrap
                        opacity: (itemRow.isTask && itemRow.checked) ? 0.55 : 1.0
                        font.strikeout: (itemRow.isTask && itemRow.checked)

                        // F12: fundido del texto (el tachado sigue instantáneo)
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }

                        onLinkActivated: (link) => {
                            if (root.editor && typeof root.editor.handleLink === "function") {
                                root.editor.handleLink(link);
                            }
                        }

                        HoverHandler {
                            enabled: parent.hoveredLink !== ""
                            cursorShape: Qt.PointingHandCursor
                        }
                    }

                    // Editor de texto enriquecido in-situ para esta línea
                    TextEdit {
                        id: lineEdit
                        visible: root.isEditing || itemRow.isSelected
                        readOnly: !root.isEditing
                        cursorVisible: activeFocus && root.isEditing
                        width: parent.width
                        textFormat: TextEdit.RichText
                    text: Inline.formatForLiveEditing(itemRow.text, { headingSizes: root.headingSizes })
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: EditorMetrics.body
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    selectedTextColor: Theme.text
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                    opacity: (itemRow.isTask && itemRow.checked) ? 0.55 : 1.0
                    font.strikeout: (itemRow.isTask && itemRow.checked)
                    activeFocusOnTab: false

                    // F12: fundido del texto (el tachado sigue instantáneo)
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }

                    onSelectionStartChanged: if (root.editor && !root.editor._syncingSelection && typeof root.editor.updateFormatState === "function") root.editor.updateFormatState()
                    onSelectionEndChanged: if (root.editor && !root.editor._syncingSelection && typeof root.editor.updateFormatState === "function") root.editor.updateFormatState()
                    onCursorPositionChanged: if (root.editor && !root.editor._syncingSelection && typeof root.editor.updateFormatState === "function") root.editor.updateFormatState()

                    PointHandler {
                        id: editPointHandler
                        acceptedButtons: Qt.LeftButton
                        property bool isCrossDragging: false
                        onActiveChanged: {
                            if (!active) {
                                if (isCrossDragging) {
                                    isCrossDragging = false;
                                    if (root.editor && typeof root.editor.endCrossBlockDrag === "function") {
                                        root.editor.endCrossBlockDrag();
                                    }
                                }
                            }
                        }
                        onPointChanged: {
                            if (!active) return;
                            var py = point.position.y;
                            if (py < -4 || py > lineEdit.height + 4) {
                                if (!isCrossDragging) {
                                    isCrossDragging = true;
                                    if (root.editor && typeof root.editor.startCrossBlockDrag === "function") {
                                        var globalAnchor = root.getCharPosAt(point.position.x, lineEdit.mapToItem(root, point.position.x, point.position.y).y);
                                        root.editor.startCrossBlockDrag(root.blockData.bid, globalAnchor);
                                    }
                                }
                                if (root.editor && typeof root.editor.handleCrossBlockDrag === "function") {
                                    var ptInContent = lineEdit.mapToItem(root.editor.contentItem, point.position.x, point.position.y);
                                    root.editor.handleCrossBlockDrag(root.blockData.bid, ptInContent.y, ptInContent.x);
                                }
                            } else if (isCrossDragging) {
                                isCrossDragging = false;
                                if (root.editor && root.editor.hasBlockSelection) {
                                    root.editor.clearBlockSelection();
                                }
                            }
                        }
                    }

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
                            var cleanText = Inline.plainText(lineEdit);

                            var idxNow = itemRow.index;
                            var sh = LP.detectTaskShorthand(cleanText);
                            if (sh && idxNow >= 0 && idxNow < root._itemsRawArray.length && !root._itemsRawArray[idxNow].isTask) {
                                var it = root._itemsRawArray[idxNow];
                                it.isTask = true;
                                it.checked = sh.checked;
                                it.text = sh.rest;

                                if (idxNow < itemsModel.count) {
                                    itemsModel.setProperty(idxNow, "isTask", true);
                                    itemsModel.setProperty(idxNow, "checked", sh.checked);
                                    itemsModel.setProperty(idxNow, "text", sh.rest);
                                }

                                _syncingLocal = true;
                                lineEdit.text = Inline.formatForLiveEditing(sh.rest, { headingSizes: root.headingSizes });
                                lineEdit.cursorPosition = (sh.rest === "") ? 0 : sh.rest.length;
                                _syncingLocal = false;
                                lineEdit.forceActiveFocus();

                                root._notifyRawChanged();
                                return;
                            }

                            if (root._itemsRawArray[itemRow.index].text !== cleanText) {
                                root._itemsRawArray[itemRow.index].text = cleanText;
                                root._notifyRawChanged();
                            }
                            liveFormatTimer.restart();
                        }
                    }

                    // Re-aplica el formato en vivo (encabezados, negrita, etc.) mientras se escribe
                    Timer {
                        id: liveFormatTimer
                        interval: 250
                        repeat: false
                        onTriggered: {
                            if (!root.isEditing || lineEdit._syncingLocal || root._loadingModel) return;
                            if (lineEdit.inputMethodComposing) return;
                            var raw = Inline.plainText(lineEdit);
                            if (!raw || !/[#*_~=`\[]/.test(raw)) return;
                            var newFormatted = Inline.formatForLiveEditing(raw, { headingSizes: root.headingSizes });
                            var s = lineEdit.selectionStart;
                            var e = lineEdit.selectionEnd;
                            var curPos = lineEdit.cursorPosition;
                            lineEdit._syncingLocal = true;
                            lineEdit.text = newFormatted;
                            lineEdit._syncingLocal = false;
                            if (s !== e) {
                                lineEdit.select(Math.min(lineEdit.length, s), Math.min(lineEdit.length, e));
                            } else {
                                lineEdit.cursorPosition = Math.min(lineEdit.length, curPos);
                            }
                        }
                    }

                    Keys.onReturnPressed: (event) => {
                        var pos = lineEdit.cursorPosition;
                        var fullTxt = Inline.plainText(lineEdit);
                        event.accepted = true;
                        root.handleItemReturn(itemRow.index, pos, fullTxt);
                    }

                    Keys.onEnterPressed: (event) => {
                        var pos = lineEdit.cursorPosition;
                        var fullTxt = Inline.plainText(lineEdit);
                        event.accepted = true;
                        root.handleItemReturn(itemRow.index, pos, fullTxt);
                    }

                    Keys.onLeftPressed: (event) => {
                        if (event.modifiers & Qt.ShiftModifier) {
                            event.accepted = false;
                            return;
                        }
                        if (lineEdit.cursorPosition === 0 && lineEdit.selectionStart === lineEdit.selectionEnd) {
                            if (itemRow.index > 0) {
                                root._focusItem(itemRow.index - 1, -1);
                                event.accepted = true;
                            } else if (itemRow.index === 0) {
                                if (root.editor && root.blockData) root.editor.focusPreviousBlock(root.blockData.bid);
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
                        if (lineEdit.cursorPosition === lineEdit.length && lineEdit.selectionStart === lineEdit.selectionEnd) {
                            if (itemRow.index < root._itemsRawArray.length - 1) {
                                root._focusItem(itemRow.index + 1, 0);
                                event.accepted = true;
                            } else if (itemRow.index === root._itemsRawArray.length - 1) {
                                if (root.editor && root.blockData) root.editor.focusNextBlock(root.blockData.bid);
                                event.accepted = true;
                            } else {
                                event.accepted = false;
                            }
                        } else {
                            event.accepted = false;
                        }
                    }

                    Keys.onPressed: (event) => {
                        var rEditor = itemRow.rootBlock ? itemRow.rootBlock.editor : (root.editor || null);
                        if (rEditor && typeof rEditor.handleAutoPair === "function") {
                            if (rEditor.handleAutoPair(lineEdit, event)) {
                                return;
                            }
                        }

                        if (((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) ||
                            ((event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_Insert)) {
                            if (rEditor && typeof rEditor.handlePaste === "function") {
                                if (rEditor.handlePaste(lineEdit)) {
                                    event.accepted = true;
                                    return;
                                }
                            }
                        }

                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            var pos = lineEdit.cursorPosition;
                            var fullTxt = Inline.plainText(lineEdit);
                            event.accepted = true;
                            root.handleItemReturn(itemRow.index, pos, fullTxt);
                            return;
                        }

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
                                var fullTxt = Inline.plainText(lineEdit);
                                if (root.handleItemBackspace(itemRow.index, lineEdit.cursorPosition, fullTxt)) {
                                    event.accepted = true;
                                    return;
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
                            if (event.modifiers & Qt.ShiftModifier) {
                                var curUpYShift = lineEdit.positionToRectangle(lineEdit.cursorPosition).y;
                                var topYShift = lineEdit.positionToRectangle(0).y;
                                if (curUpYShift <= topYShift + 4 && itemRow.index === 0) {
                                    if (lineEdit.cursorPosition === 0) {
                                        if (root.editor && root.blockData && typeof root.editor.extendKeyboardSelectionUp === "function") {
                                            root.editor.extendKeyboardSelectionUp(root.blockData.bid, 0);
                                            event.accepted = true;
                                            return;
                                        }
                                    } else {
                                        var aUp = (lineEdit.selectionStart === lineEdit.cursorPosition) ? lineEdit.selectionEnd : lineEdit.selectionStart;
                                        lineEdit.select(aUp, 0);
                                        event.accepted = true;
                                        return;
                                    }
                                }
                                return;
                            }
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
                            if (event.modifiers & Qt.ShiftModifier) {
                                var curDownYShift = lineEdit.positionToRectangle(lineEdit.cursorPosition).y;
                                var botYShift = lineEdit.positionToRectangle(lineEdit.length).y;
                                if (curDownYShift >= botYShift - 4 && itemRow.index === root._itemsRawArray.length - 1) {
                                    if (lineEdit.cursorPosition === lineEdit.length) {
                                        if (root.editor && root.blockData && typeof root.editor.extendKeyboardSelectionDown === "function") {
                                            root.editor.extendKeyboardSelectionDown(root.blockData.bid, root.getTextLength());
                                            event.accepted = true;
                                            return;
                                        }
                                    } else {
                                        var aDown = (lineEdit.selectionStart === lineEdit.cursorPosition) ? lineEdit.selectionEnd : lineEdit.selectionStart;
                                        lineEdit.select(aDown, lineEdit.length);
                                        event.accepted = true;
                                        return;
                                    }
                                }
                                return;
                            }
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

                    // Imágenes del ítem como Image reales (re-spec): tamaño natural
                    // acotado al ancho disponible (sin tope de alto, sin marco),
                    // alineadas a la izquierda con el mismo sangrado del texto.
                    // Solo lectura. El alt sale del texto y va solo al placeholder.
                    Repeater {
                        model: itemRow.itemImages
                        delegate: Item {
                            id: imgWrap
                            width: textCol.width
                            visible: !root.isEditing && !itemRow.isSelected

                            readonly property var imgRef: modelData
                            readonly property string rawSrc: (imgRef.src || "")
                            readonly property string fileUrl: {
                                var s = rawSrc;
                                if (s.startsWith("http://") || s.startsWith("https://") || s.startsWith("file://")) return s;
                                var abs = ImageProbe.resolveLocal(itemRow.itemImgBase, s);
                                return abs ? ("file://" + encodeURI(abs)) : "";
                            }
                            // Se pide salvo faltante conocido; en duda (probe
                            // pendiente) se muestra placeholder, nunca warning.
                            readonly property bool attempt: {
                                var t = rawSrc.trim();
                                if (t === "") return false;
                                if (t.startsWith("http://") || t.startsWith("https://")) return true;
                                var st = NotesService.imageStateFor(t, itemRow.itemImgBase);
                                return st === "yes" || st === "remote";
                            }
                            readonly property bool failed: !attempt || imgItem.status === Image.Error
                            readonly property real availW: width
                            readonly property real dispW: (imgItem.implicitWidth > 0 && !failed)
                                ? Math.min(imgItem.implicitWidth * EditorMetrics.zoom, availW)
                                : availW

                            height: {
                                if (failed) return errCol.implicitHeight + 8;
                                if (imgItem.implicitWidth > 0 && imgItem.implicitHeight > 0) {
                                    return Math.round(dispW * imgItem.implicitHeight / Math.max(1, imgItem.implicitWidth));
                                }
                                return 200;
                            }

                            Image {
                                id: imgItem
                                anchors.fill: parent
                                visible: !parent.failed
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                cache: true
                                sourceSize.width: Math.max(1, Math.ceil(parent.availW * (Screen.devicePixelRatio || 1)))
                                source: parent.attempt ? parent.fileUrl : ""
                            }

                            ColumnLayout {
                                id: errCol
                                width: parent.width
                                anchors.centerIn: parent
                                spacing: 4
                                visible: parent.failed

                                Image {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: 24
                                    Layout.preferredHeight: 24
                                    source: Theme.iconsPath + "broken-image.svg"
                                    sourceSize: Qt.size(24, 24)
                                    smooth: true
                                    mipmap: true
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Theme.danger
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: Math.min(errCol.width, 420)
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    text: (imgRef.alt && imgRef.alt.trim() !== "") ? imgRef.alt : I18n.t("notes.image_load_error", "No se pudo cargar la imagen")
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: EditorMetrics.caption
                                }
                            }
                        }
                    }
                }
            }
                MouseArea {
                    id: listMa
                    anchors.fill: parent
                    z: 5
                    enabled: true
                    cursorShape: (!root.isEditing && listViewText.hoveredLink !== "") ? Qt.PointingHandCursor : Qt.IBeamCursor
                    preventStealing: dragging

                    property bool dragging: false
                    property bool pressedOnLink: false
                    property int anchorPos: -1
                    property real startX: 0
                    property real startY: 0
                    property bool isCrossDragging: false

                    onPressed: (mouse) => {
                        var r = itemRow.rootBlock || (typeof root !== "undefined" ? root : null);
                        if (!r) return;
                        if (!r.isEditing) {
                            var link = listViewText.linkAt(mouse.x, mouse.y);
                            pressedOnLink = (link && link !== "");
                            if (pressedOnLink) return;
                        }
                        dragging = true;
                        isCrossDragging = false;
                        startX = mouse.x;
                        startY = mouse.y;
                        if (r.editor && r.blockData && r.editor.activeBlockBid !== r.blockData.bid) {
                            r.editor.requestEditBlock(r.blockData.bid);
                        }
                        var ptEdit = mapToItem(lineEdit, mouse.x, mouse.y);
                        if (lineEdit) anchorPos = lineEdit.positionAt(ptEdit.x, ptEdit.y);
                        itemRow.focusInput({ x: ptEdit.x, y: ptEdit.y });
                        var globalAnchor = root.getCharPosAt(mouse.x, mapToItem(root, mouse.x, mouse.y).y);
                        if (r.editor && r.blockData && typeof r.editor.startCrossBlockDrag === "function") {
                            r.editor.startCrossBlockDrag(r.blockData.bid, globalAnchor);
                        }
                    }

                    onPositionChanged: (mouse) => {
                        var r = itemRow.rootBlock || (typeof root !== "undefined" ? root : null);
                        if (!r || !dragging || anchorPos < 0) return;
                        if (!isCrossDragging && Math.abs(mouse.x - startX) < 3 && Math.abs(mouse.y - startY) < 3) return;

                        if (mouse.y < -4 || mouse.y > height + 4) {
                            isCrossDragging = true;
                            if (r.editor && typeof r.editor.handleCrossBlockDrag === "function") {
                                var ptInContent = mapToItem(r.editor.contentItem, mouse.x, mouse.y);
                                r.editor.handleCrossBlockDrag(r.blockData ? r.blockData.bid : -1, ptInContent.y, ptInContent.x);
                                return;
                            }
                        }

                        if (isCrossDragging) {
                            isCrossDragging = false;
                            if (r.editor && r.editor.hasBlockSelection) {
                                r.editor.clearBlockSelection();
                            }
                        }
                        var ptEdit = mapToItem(lineEdit, mouse.x, mouse.y);
                        if (lineEdit) lineEdit.select(anchorPos, lineEdit.positionAt(ptEdit.x, ptEdit.y));
                    }

                    onReleased: {
                        var r = itemRow.rootBlock || (typeof root !== "undefined" ? root : null);
                        dragging = false;
                        anchorPos = -1;
                        if (isCrossDragging) {
                            isCrossDragging = false;
                            if (r && r.editor && typeof r.editor.endCrossBlockDrag === "function") {
                                r.editor.endCrossBlockDrag();
                            }
                        }
                    }

                    onCanceled: {
                        dragging = false;
                        anchorPos = -1;
                        isCrossDragging = false;
                    }

                    onDoubleClicked: (mouse) => {
                        if (!lineEdit) return;
                        var pos = lineEdit.positionAt(mouse.x, mouse.y);
                        if (pos >= 0 && pos <= lineEdit.length) {
                            lineEdit.cursorPosition = pos;
                            lineEdit.selectWord();
                        }
                    }

                    onClicked: (mouse) => {
                        var r = itemRow.rootBlock || (typeof root !== "undefined" ? root : null);
                        if (!r) return;
                        if (!r.isEditing && pressedOnLink) {
                            var link = listViewText.linkAt(mouse.x, mouse.y);
                            if (link && link !== "") {
                                if (r.editor && typeof r.editor.handleLink === "function") {
                                    r.editor.handleLink(link);
                                }
                            }
                        }
                    }
                }

            }
        }
    }
}
