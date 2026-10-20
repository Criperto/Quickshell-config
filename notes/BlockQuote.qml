import QtQuick
import QtQuick.Effects
import quickshell 1.0
import "."
import "Inline.js" as Inline
import "QuoteParser.js" as QP

Item {
    id: root

    property var blockData: null
    property bool isEditing: false
    property var editor: null
    property bool isSelected: false

    implicitWidth: parent ? parent.width : 400
    // F24: misma altura en vista y edición (antes +16 vs +12 → salto de 4px).
    implicitHeight: (isEditing || isSelected) ? (editInput.paintedHeight + 14) : (viewCol.implicitHeight + 14)

    readonly property string cleanQuoteText: {
        if (!blockData || !blockData.raw) return "";
        return blockData.raw.replace(/^[ \t]*>[ \t]?/gm, "");
    }

    // F25: segmentos aplanados para la vista (párrafo / encabezado / ítem de lista),
    // con profundidad visual para barras anidadas. Solo lectura; edición sin cambios.
    readonly property var quoteSegments: {
        if (!blockData || !blockData.raw) return [];
        try {
            return QP.flattenQuote(QP.parseQuote(blockData.raw));
        } catch (e) {
            return [{ kind: "paragraph", depth: 1, text: cleanQuoteText }];
        }
    }

    // Tamaños de encabezado (reutiliza el único de EditorMetrics, como BlockList).
    readonly property var headingSizes: ({
        1: EditorMetrics.headingSize(1),
        2: EditorMetrics.headingSize(2),
        3: EditorMetrics.headingSize(3),
        4: EditorMetrics.headingSize(4),
        5: EditorMetrics.headingSize(5),
        6: EditorMetrics.headingSize(6)
    })

    property bool _syncingModel: false

    function _syncTextFromModel() {
        if (!root.blockData) return;
        var formatted = Inline.formatForLiveEditing(root.cleanQuoteText);
        var curRaw = Inline.plainText(editInput);
        if (curRaw !== root.cleanQuoteText || editInput.text === "") {
            var oldPos = editInput.cursorPosition;
            root._syncingModel = true;
            editInput.text = formatted;
            root._syncingModel = false;
            editInput.cursorPosition = Math.min(editInput.length, oldPos);
        }
    }

    onBlockDataChanged: {
        if (root.isEditing || root.isSelected) {
            _syncTextFromModel();
        }
    }

    onIsEditingChanged: {
        if (root.isEditing) {
            _syncTextFromModel();
        }
    }

    onIsSelectedChanged: {
        if (root.isSelected && !root.isEditing) {
            _syncTextFromModel();
        } else if (!root.isSelected && !root.isEditing) {
            clearTextSelection();
        }
    }

    Component.onCompleted: {
        if (root.isEditing) {
            _syncTextFromModel();
        }
    }

    function selectRange(start, end) {
        if (!editInput) return;
        if (editInput.text === "") _syncTextFromModel();
        var s = Math.max(0, Math.min(editInput.length, Math.min(start, end)));
        var e = Math.max(0, Math.min(editInput.length, Math.max(start, end)));
        editInput.select(s, e);
    }

    function selectAllText() {
        if (!editInput) return;
        if (editInput.text === "") _syncTextFromModel();
        editInput.selectAll();
    }

    function clearTextSelection() {
        if (!editInput) return;
        editInput.deselect();
    }

    function getCharPosAt(lx, ly) {
        if (!editInput) return 0;
        return editInput.positionAt(lx, ly);
    }

    function getTextLength() {
        if (!editInput) return 0;
        return editInput.length;
    }

    function getSelectedText() {
        if (!editInput) return "";
        return editInput.selectedText;
    }

    function getTextContent() {
        if (!editInput) return "";
        return Inline.plainText(editInput);
    }

    function deleteSelectedText() {
        if (!editInput) return;
        var s = editInput.selectionStart;
        var e = editInput.selectionEnd;
        if (s !== e) {
            editInput.remove(s, e);
        }
    }

    function getRaw() {
        if (root.isEditing && editInput) {
            var clean = Inline.plainText(editInput);
            // F25: si el usuario no cambió nada, devolver el raw original byte a byte
            // (preserva `>>` vs `> >` y espacios variables; la forma canónica `> `
            // normalizaría y el archivo cambiaría sin haber editado).
            if (root.blockData && clean === root.cleanQuoteText) {
                return root.blockData.raw || "";
            }
            var lines = clean.split("\n");
            return lines.map(function(l) { return "> " + l; }).join("\n");
        }
        return root.blockData ? (root.blockData.raw || "") : "";
    }

    // F25: enlace bajo un punto de la vista segmentada (para viewMa).
    function quoteLinkAt(mx, my) {
        for (var i = 0; i < segmentsRepeater.count; i++) {
            var del = segmentsRepeater.itemAt(i);
            if (del && typeof del.linkAtGlobal === "function") {
                var lk = del.linkAtGlobal(mx, my);
                if (lk && lk !== "") return lk;
            }
        }
        return "";
    }

    function getTextEdit() {
        return editInput;
    }

    function focusInput(cursorPos) {
        if (editInput) {
            _syncTextFromModel();
            editInput.forceActiveFocus();
            if (viewMa.dragging) return;
            if (typeof cursorPos === "object" && cursorPos !== null && typeof cursorPos.x === "number") {
                editInput.cursorPosition = editInput.positionAt(cursorPos.x, cursorPos.y);
            } else if (cursorPos === -1 || cursorPos === undefined || cursorPos > editInput.length) {
                editInput.cursorPosition = editInput.length;
            } else {
                editInput.cursorPosition = Math.max(0, Math.min(editInput.length, cursorPos));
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

    // Vista renderizada segmentada (F25: encabezado / anidado / lista).
    // Solo lectura; edición sin cambios y .md intacto (ver getRaw).
    Item {
        id: viewCol
        visible: !root.isEditing && !root.isSelected
        anchors.left: quoteBar.right
        anchors.right: parent.right
        anchors.leftMargin: 12
        implicitHeight: segmentsCol.implicitHeight

        Column {
            id: segmentsCol
            width: parent.width
            spacing: 4

            Repeater {
                id: segmentsRepeater
                model: root.quoteSegments

                delegate: Item {
                    id: segWrap
                    width: segmentsCol.width
                    implicitHeight: segRow.implicitHeight

                    readonly property var seg: modelData
                    readonly property int segIndex: index
                    readonly property int segDepth: (seg && seg.depth) ? seg.depth : 1
                    readonly property string segKind: (seg && seg.kind) ? seg.kind : "paragraph"
                    readonly property string segText: (seg && seg.text) ? seg.text : ""
                    readonly property int segLevel: (seg && seg.level) ? seg.level : 0

                    function linkAtGlobal(mx, my) {
                        var pt;
                        if (segPara.visible) {
                            pt = mapToItem(segPara, mx, my);
                            var l1 = segPara.linkAt(pt.x, pt.y);
                            if (l1 && l1 !== "") return l1;
                        }
                        if (segHead.visible) {
                            pt = mapToItem(segHead, mx, my);
                            var l2 = segHead.linkAt(pt.x, pt.y);
                            if (l2 && l2 !== "") return l2;
                        }
                        if (segItemText.visible) {
                            pt = mapToItem(segItemText, mx, my);
                            var l3 = segItemText.linkAt(pt.x, pt.y);
                            if (l3 && l3 !== "") return l3;
                        }
                        return "";
                    }

                    function segHtml(rawMd, useHeading) {
                        var opts = {
                            linkColor: "" + Theme.accent, highlightBg: EditorMetrics.highlightBg,
                            baseFolder: root.editor ? root.editor.imgBaseFolder : "",
                            imageSkipMissing: true,
                            imageExists: root.editor ? root.editor.imageExistsFn : null,
                            probeTick: NotesService.imageProbeSeq,
                            searchQuery: root.editor ? root.editor.searchQuery : "",
                            searchHighlightBg: root.editor ? ("" + root.editor.searchHighlightColor) : "",
                            searchHighlightActiveBg: (root.editor && root.blockData) ? root.editor.searchActiveBg(root.blockData.bid, segWrap.segIndex) : "",
                            searchActiveOrdinal: (root.editor && root.blockData) ? root.editor.searchActiveOrdinal(root.blockData.bid, segWrap.segIndex) : -1,
                            searchHighlightActiveFg: (root.editor && root.blockData) ? root.editor.searchActiveFg(root.blockData.bid, segWrap.segIndex) : ""
                        };
                        if (useHeading) opts.headingSizes = root.headingSizes;
                        return Inline.inlineToHtml(rawMd, opts);
                    }

                    Row {
                        id: segRow
                        width: parent.width
                        spacing: 6

                        // Barras extra para niveles anidados (la primera la da quoteBar).
                        Repeater {
                            model: Math.max(0, segWrap.segDepth - 1)
                            delegate: Rectangle {
                                width: 3
                                height: segContent.implicitHeight > 0 ? segContent.implicitHeight : 18
                                radius: 1.5
                                color: Theme.accent
                                opacity: 0.65
                            }
                        }

                        // Marcador de lista (solo lectura, mismos estilos que BlockList).
                        Item {
                            width: 20
                            height: 22
                            visible: segWrap.segKind === "listItem" && !(segWrap.seg && segWrap.seg.isTask)
                            Text {
                                anchors.centerIn: parent
                                text: {
                                    var mk = (segWrap.seg && segWrap.seg.marker) ? segWrap.seg.marker : "-";
                                    return (mk.indexOf(".") !== -1 || mk.indexOf(")") !== -1) ? mk : "•";
                                }
                                color: Theme.accent
                                font.family: Theme.fontFamily
                                font.pixelSize: EditorMetrics.body
                                font.bold: true
                            }
                        }

                        Item {
                            width: 22
                            height: 22
                            visible: segWrap.segKind === "listItem" && (segWrap.seg && segWrap.seg.isTask)
                            Image {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                source: Theme.iconsPath + ((segWrap.seg && segWrap.seg.checked) ? "check-box.svg" : "check-box-outline-blank.svg")
                                sourceSize: Qt.size(16, 16)
                                smooth: true
                                mipmap: true
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: (segWrap.seg && segWrap.seg.checked) ? Theme.accent : Theme.muted
                                }
                            }
                        }

                        Item {
                            id: segContent
                            width: parent.width - x
                            implicitHeight: segContentCol.implicitHeight

                            Column {
                                id: segContentCol
                                width: parent.width
                                spacing: 0

                                Text {
                                    id: segPara
                                    visible: segWrap.segKind === "paragraph"
                                    width: parent.width
                                    textFormat: Text.RichText
                                    text: segWrap.visible ? segWrap.segHtml(Inline.stripImages(segWrap.segText), false) : ""
                                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.88)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: EditorMetrics.body
                                    font.italic: true
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    lineHeight: EditorMetrics.lineHeight
                                    onLinkActivated: (link) => {
                                        if (root.editor && typeof root.editor.handleLink === "function") root.editor.handleLink(link);
                                    }
                                    HoverHandler {
                                        enabled: parent.hoveredLink !== ""
                                        cursorShape: Qt.PointingHandCursor
                                    }
                                }

                                Text {
                                    id: segHead
                                    visible: segWrap.segKind === "heading"
                                    width: parent.width
                                    textFormat: Text.RichText
                                    // inlineToHtml consume el `## ` inicial con headingSizes (igual que BlockList).
                                    text: {
                                        if (!segWrap.visible) return "";
                                        var hp = "";
                                        for (var hh = 0; hh < (segWrap.segLevel > 0 ? segWrap.segLevel : 2); hh++) hp += "#";
                                        return segWrap.segHtml(hp + " " + segWrap.segText, true);
                                    }
                                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.92)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: EditorMetrics.headingSize(segWrap.segLevel > 0 ? segWrap.segLevel : 2)
                                    font.bold: true
                                    font.italic: true
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    lineHeight: EditorMetrics.lineHeight
                                    onLinkActivated: (link) => {
                                        if (root.editor && typeof root.editor.handleLink === "function") root.editor.handleLink(link);
                                    }
                                    HoverHandler {
                                        enabled: parent.hoveredLink !== ""
                                        cursorShape: Qt.PointingHandCursor
                                    }
                                }

                                Text {
                                    id: segItemText
                                    visible: segWrap.segKind === "listItem"
                                    width: parent.width
                                    textFormat: Text.RichText
                                    // inlineToHtml consume el `## ` inicial con headingSizes (igual que BlockList).
                                    text: {
                                        if (!segWrap.visible) return "";
                                        var t = Inline.stripImages(segWrap.segText);
                                        return segWrap.segHtml(t, true);
                                    }
                                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.88)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: {
                                        var tt = Inline.stripImages(segWrap.segText);
                                        var hmm = tt.match(/^(#{1,6})[ \t]+/);
                                        if (hmm) return EditorMetrics.headingSize(hmm[1].length);
                                        return EditorMetrics.body;
                                    }
                                    font.bold: {
                                        var t2 = Inline.stripImages(segWrap.segText);
                                        return /^(#{1,6})[ \t]+/.test(t2);
                                    }
                                    font.italic: true
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    lineHeight: EditorMetrics.lineHeight
                                    opacity: (segWrap.seg && segWrap.seg.checked) ? 0.55 : 1.0
                                    font.strikeout: (segWrap.seg && segWrap.seg.checked) ? true : false
                                    onLinkActivated: (link) => {
                                        if (root.editor && typeof root.editor.handleLink === "function") root.editor.handleLink(link);
                                    }
                                    HoverHandler {
                                        enabled: parent.hoveredLink !== ""
                                        cursorShape: Qt.PointingHandCursor
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MouseArea para activación y selección por arrastre desde modo lectura
    MouseArea {
        id: viewMa
        anchors.left: quoteBar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        z: 5
        enabled: true
        cursorShape: Qt.IBeamCursor
        preventStealing: dragging

        property bool dragging: false
        property bool pressedOnLink: false
        property int anchorPos: -1
        property real startX: 0
        property real startY: 0
        property bool isCrossDragging: false

        onPressed: (mouse) => {
            var link = root.quoteLinkAt(mouse.x, mouse.y);
            pressedOnLink = (link && link !== "");
            if (pressedOnLink) return;
            if (root.editor && root.blockData && typeof root.editor.clearSelectionExcept === "function") {
                root.editor.clearSelectionExcept(root.blockData.bid);
            }
            dragging = true;
            isCrossDragging = false;
            startX = mouse.x;
            startY = mouse.y;
            var ptEdit = mapToItem(editInput, mouse.x, mouse.y);
            anchorPos = editInput.positionAt(ptEdit.x, ptEdit.y);
            if (root.editor && root.blockData) {
                root.editor.requestEditBlock(root.blockData.bid, { x: ptEdit.x, y: ptEdit.y });
                if (typeof root.editor.startCrossBlockDrag === "function") {
                    root.editor.startCrossBlockDrag(root.blockData.bid, anchorPos);
                }
            }
        }

        onPositionChanged: (mouse) => {
            if (!dragging || anchorPos < 0) return;
            if (!isCrossDragging && Math.abs(mouse.x - startX) < 3 && Math.abs(mouse.y - startY) < 3) return;

            // Detectar si el arrastre se salió verticalmente de este bloque
            if (mouse.y < -4 || mouse.y > height + 4) {
                isCrossDragging = true;
                if (root.editor && typeof root.editor.handleCrossBlockDrag === "function") {
                    var ptInContent = mapToItem(root.editor.contentItem, mouse.x, mouse.y);
                    root.editor.handleCrossBlockDrag(root.blockData.bid, ptInContent.y, ptInContent.x);
                    return;
                }
            }

            // Si está dentro del bloque
            if (isCrossDragging) {
                isCrossDragging = false;
                if (root.editor && root.editor.hasBlockSelection) {
                    root.editor.clearBlockSelection();
                }
            }
            var ptEdit = mapToItem(editInput, mouse.x, mouse.y);
            editInput.select(anchorPos, editInput.positionAt(ptEdit.x, ptEdit.y));
        }

        onReleased: {
            dragging = false;
            anchorPos = -1;
            if (isCrossDragging) {
                isCrossDragging = false;
                if (root.editor && typeof root.editor.endCrossBlockDrag === "function") {
                    root.editor.endCrossBlockDrag();
                }
            }
        }

        onCanceled: {
            dragging = false;
            anchorPos = -1;
            isCrossDragging = false;
        }

        onDoubleClicked: (mouse) => {
            if (root.editor && root.blockData && typeof root.editor.clearSelectionExcept === "function") {
                root.editor.clearSelectionExcept(root.blockData.bid);
            }
            var ptEdit = mapToItem(editInput, mouse.x, mouse.y);
            var pos = editInput.positionAt(ptEdit.x, ptEdit.y);
            if (pos >= 0 && pos <= editInput.length) {
                editInput.cursorPosition = pos;
                editInput.selectWord();
            }
        }

        onClicked: (mouse) => {
            if (pressedOnLink) {
                var link = root.quoteLinkAt(mouse.x, mouse.y);
                if (link && link !== "") {
                    if (root.editor && typeof root.editor.handleLink === "function") {
                        root.editor.handleLink(link);
                    }
                }
            }
        }
    }

    // Vista de edición estilizada (sin prefijo '>' redundante y con RichText en vivo)
    TextEdit {
        id: editInput
        visible: root.isEditing || root.isSelected
        readOnly: !root.isEditing
        cursorVisible: activeFocus && root.isEditing
        anchors.left: quoteBar.right
        anchors.right: parent.right
        anchors.leftMargin: 12
        textFormat: TextEdit.RichText
        text: ""
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.92)
        font.family: Theme.fontFamily
        font.pixelSize: EditorMetrics.body
        font.italic: true
        wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
        selectByMouse: true
        activeFocusOnTab: false
        CustomTextCursor {
            multiSelectionMode: root.editor ? root.editor.hasBlockSelection : false
            showStartBoundary: !root.editor || !root.editor.hasBlockSelection || root.editor.isSelectionStartBlock(root.blockData ? root.blockData.bid : -1)
            showEndBoundary: !root.editor || !root.editor.hasBlockSelection || root.editor.isSelectionEndBlock(root.blockData ? root.blockData.bid : -1)
            externalHandleDragCallback: function(isStart, gx, gy) {
                if (root.editor && typeof root.editor.handleTeardropDrag === "function") {
                    root.editor.handleTeardropDrag(isStart, gx, gy);
                }
            }
        }

        onSelectionStartChanged: {
            if (root.editor && !root.editor._syncingSelection) {
                if (editInput.selectionStart !== editInput.selectionEnd && root.blockData && typeof root.editor.notifySingleInputSelection === "function") {
                    root.editor.notifySingleInputSelection(root.blockData.bid);
                }
                if (typeof root.editor.updateFormatState === "function") root.editor.updateFormatState();
            }
        }
        onSelectionEndChanged: {
            if (root.editor && !root.editor._syncingSelection) {
                if (editInput.selectionStart !== editInput.selectionEnd && root.blockData && typeof root.editor.notifySingleInputSelection === "function") {
                    root.editor.notifySingleInputSelection(root.blockData.bid);
                }
                if (typeof root.editor.updateFormatState === "function") root.editor.updateFormatState();
            }
        }
        onCursorPositionChanged: {
            if (root.editor && !root.editor._syncingSelection) {
                if (editInput.selectionStart === editInput.selectionEnd && root.blockData && typeof root.editor.notifySingleInputSelection === "function") {
                    root.editor.notifySingleInputSelection(root.blockData.bid);
                }
                if (typeof root.editor.updateFormatState === "function") root.editor.updateFormatState();
            }
        }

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
                if (py < -4 || py > editInput.height + 4) {
                    if (!isCrossDragging) {
                        isCrossDragging = true;
                        if (root.editor && typeof root.editor.startCrossBlockDrag === "function") {
                            var anchor = editInput.selectionStart !== editInput.cursorPosition ? editInput.selectionStart : editInput.selectionEnd;
                            root.editor.startCrossBlockDrag(root.blockData.bid, anchor);
                        }
                    }
                    if (root.editor && typeof root.editor.handleCrossBlockDrag === "function") {
                        var ptInContent = editInput.mapToItem(root.editor.contentItem, point.position.x, point.position.y);
                        root.editor.handleCrossBlockDrag(root.blockData.bid, ptInContent.y, ptInContent.x);
                    }
                } else if (isCrossDragging) {
                    isCrossDragging = false;
                    if (root.editor && root.editor.hasBlockSelection) {
                        root.editor.clearBlockSelection();
                    }
                    if (root.editor && root.blockData && typeof root.editor.clearSelectionExcept === "function") {
                        root.editor.clearSelectionExcept(root.blockData.bid);
                    }
                }
            }
        }

        onTextChanged: {
            if (root._syncingModel) return;
            if (root.isEditing && root.editor && root.blockData) {
                var clean = Inline.plainText(editInput);
                var raw = clean.split("\n").map(function(l) { return "> " + l; }).join("\n");
                if (raw !== root.blockData.raw) {
                    root.editor.onBlockRawChanged(root.blockData.bid, raw);
                }
            }
        }

        Keys.onTabPressed: (event) => {
            var pos = editInput.cursorPosition;
            var isLineStart = (pos === 0 || editInput.text.charAt(pos - 1) === "\n");
            if (isLineStart) {
                event.accepted = true;
                return;
            }
            if (editInput.selectionStart !== editInput.selectionEnd) {
                editInput.remove(editInput.selectionStart, editInput.selectionEnd);
            }
            editInput.insert(editInput.cursorPosition, "  ");
            event.accepted = true;
        }

        Keys.onReturnPressed: (event) => {
            if (event.modifiers & Qt.ShiftModifier) {
                editInput.insert(editInput.cursorPosition, "\n");
                event.accepted = true;
                return;
            }

            var clean = Inline.plainText(editInput);
            var pos = editInput.cursorPosition;

            // Caso 1: Cita completamente vacía -> salir de la cita y convertir a párrafo vacío
            if (clean.trim() === "") {
                if (root.editor && root.blockData) {
                    root.editor.convertBlockType(root.blockData.bid, "paragraph", "");
                }
                event.accepted = true;
                return;
            }

            // Calcular inicio y fin de la línea actual
            var lineStart = pos;
            while (lineStart > 0 && clean[lineStart - 1] !== "\n") lineStart--;
            var lineEnd = pos;
            while (lineEnd < clean.length && clean[lineEnd] !== "\n") lineEnd++;
            var curLineText = clean.substring(lineStart, lineEnd);

            // Caso 2: Enter en una línea vacía dentro de una cita multilínea -> salir de la cita (crear párrafo a continuación)
            if (curLineText.trim() === "") {
                var before = clean.substring(0, lineStart > 0 ? lineStart - 1 : 0);
                var after = clean.substring(lineEnd < clean.length ? lineEnd + 1 : lineEnd);
                var newClean = before;
                if (after.length > 0) {
                    newClean = newClean.length > 0 ? (newClean + "\n" + after) : after;
                }
                var newRaw = newClean.split("\n").map(function(l) { return "> " + l; }).join("\n");
                if (root.editor && root.blockData) {
                    root.editor.onBlockRawChanged(root.blockData.bid, newRaw);
                    root.editor.insertParagraphAfter(root.blockData.bid);
                }
                event.accepted = true;
                return;
            }

            // Caso 3: Enter en una línea con texto -> continuar la cita en la siguiente línea sin recortar caracteres
            editInput.insert(pos, "\n");
            event.accepted = true;
        }

        Keys.onEnterPressed: (event) => {
            Keys.onReturnPressed(event);
        }

        Keys.onPressed: (event) => {
            if (root.editor && typeof root.editor.handleAutoPair === "function") {
                if (root.editor.handleAutoPair(editInput, event)) {
                    return;
                }
            }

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
                    if (root.editor.handlePaste(editInput)) {
                        event.accepted = true;
                        return;
                    }
                }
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
                if (editInput.cursorPosition === 0 && editInput.selectionStart === editInput.selectionEnd) {
                    if (root.editor && root.blockData) {
                        var curClean = Inline.plainText(editInput);
                        if (curClean.trim() === "") {
                            root.editor.convertBlockType(root.blockData.bid, "paragraph", "> ");
                            event.accepted = true;
                            return;
                        } else if (curClean.indexOf("\n") === -1) {
                            // Si es una sola línea con texto, quitar el formato de cita y volver a párrafo
                            root.editor.convertBlockType(root.blockData.bid, "paragraph", curClean);
                            event.accepted = true;
                            return;
                        }
                        root.editor.handleBlockBackspaceAtStart(root.blockData.bid);
                        event.accepted = true;
                        return;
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

        Keys.onUpPressed: (event) => {
            if (event.modifiers & Qt.ShiftModifier) {
                var curYShift = editInput.positionToRectangle(editInput.cursorPosition).y;
                var topYShift = editInput.positionToRectangle(0).y;
                if (curYShift <= topYShift + 4) {
                    if (editInput.cursorPosition === 0) {
                        if (root.editor && root.blockData && typeof root.editor.extendKeyboardSelectionUp === "function") {
                            root.editor.extendKeyboardSelectionUp(root.blockData.bid, editInput.cursorPosition);
                            event.accepted = true;
                            return;
                        }
                    } else {
                        var anchorUp = (editInput.selectionStart === editInput.cursorPosition) ? editInput.selectionEnd : editInput.selectionStart;
                        editInput.select(anchorUp, 0);
                        event.accepted = true;
                        return;
                    }
                }
                event.accepted = false;
                return;
            }
            var curY = editInput.positionToRectangle(editInput.cursorPosition).y;
            var topY = editInput.positionToRectangle(0).y;
            if (curY <= topY + 4) {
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

        Keys.onDownPressed: (event) => {
            if (event.modifiers & Qt.ShiftModifier) {
                var curYShiftDown = editInput.positionToRectangle(editInput.cursorPosition).y;
                var botYShiftDown = editInput.positionToRectangle(editInput.length).y;
                if (curYShiftDown >= botYShiftDown - 4) {
                    if (editInput.cursorPosition === editInput.length) {
                        if (root.editor && root.blockData && typeof root.editor.extendKeyboardSelectionDown === "function") {
                            root.editor.extendKeyboardSelectionDown(root.blockData.bid, editInput.cursorPosition);
                            event.accepted = true;
                            return;
                        }
                    } else {
                        var anchorDown = (editInput.selectionStart === editInput.cursorPosition) ? editInput.selectionEnd : editInput.selectionStart;
                        editInput.select(anchorDown, editInput.length);
                        event.accepted = true;
                        return;
                    }
                }
                event.accepted = false;
                return;
            }
            var curY = editInput.positionToRectangle(editInput.cursorPosition).y;
            var botY = editInput.positionToRectangle(editInput.length).y;
            if (curY >= botY - 4) {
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

        Keys.onLeftPressed: (event) => {
            if (event.modifiers & Qt.ShiftModifier) {
                event.accepted = false;
                return;
            }
            if (editInput.cursorPosition === 0 && editInput.selectionStart === editInput.selectionEnd) {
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
            if (editInput.cursorPosition === editInput.length && editInput.selectionStart === editInput.selectionEnd) {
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
                    editInput.forceActiveFocus();
                    root.editor.contextMenu.open(editInput);
                }
            }
        }
    }
}
