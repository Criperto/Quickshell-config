// ThisPCSpecCardContent.qml — Contenido reutilizable de tarjeta de specs en ThisPC.
// Permite seleccionar texto de forma continua entre título, etiquetas y valores
// ignorando divisores y espacios entre filas cuando está fijada, reutilizando
// CustomTextCursor y ContextMenu.

import QtQuick
import QtQuick.Layouts
import Quickshell
import CripertoShell 1.0

FocusScope {
    id: cardRoot

    property string title: ""
    property var rows: [] // [{ label, value }]
    property bool pinned: false
    property var contextMenu: null
    property int labelWidth: 105
    property int rowSpacing: 5
    property color dividerColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

    // Contrato compatible con ContextMenu.qml
    readonly property bool readOnly: true
    readonly property bool canUndo: false
    readonly property bool canRedo: false
    readonly property bool canPaste: false
    readonly property string text: _buildFullText()
    property string selectedText: ""
    readonly property bool hasSelection: selectedText !== ""

    property int _rangeStartSeg: -1
    property int _rangeStartPos: 0
    property int _rangeEndSeg: -1
    property int _rangeEndPos: 0
    property int _activeStartSeg: -1
    property int _activeEndSeg: -1

    implicitWidth: innerCol.implicitWidth
    implicitHeight: innerCol.implicitHeight

    onPinnedChanged: {
        if (!pinned) {
            clearSelection();
        }
    }

    onTitleChanged: _onModelUpdated()
    onRowsChanged: _onModelUpdated()

    function _onModelUpdated() {
        if (!pinned || _activeStartSeg === -1) return;
        Qt.callLater(function() {
            if (!cardRoot) return;
            var count = _segmentCount();
            if (_rangeEndSeg >= count) {
                clearSelection();
            } else {
                _syncSelectionState();
            }
        });
    }

    function _segmentCount() {
        return 1 + (rowsRepeater ? rowsRepeater.count : 0) * 2;
    }

    function _getSegEdit(segIdx) {
        if (segIdx === 0) return headerTitleText;
        if (!rowsRepeater || segIdx < 0) return null;
        var rowIdx = Math.floor((segIdx - 1) / 2);
        var isVal = ((segIdx - 1) % 2) === 1;
        var rowItem = rowsRepeater.itemAt(rowIdx);
        if (!rowItem) return null;
        return isVal ? rowItem.valEdit : rowItem.labelEdit;
    }

    function _buildFullText() {
        var lines = [];
        var t = String(cardRoot.title || "").trim();
        if (t !== "") lines.push(t);
        var list = cardRoot.rows || [];
        for (var i = 0; i < list.length; i++) {
            var r = list[i];
            if (!r) continue;
            var lbl = String(r.label || "").trim();
            var val = String(r.value || "—").trim();
            if (lbl !== "" && val !== "") {
                var cleanLbl = lbl.replace(/:$/, "");
                lines.push(cleanLbl + ": " + val);
            } else if (lbl !== "") {
                lines.push(lbl);
            } else if (val !== "") {
                lines.push(val);
            }
        }
        return lines.join("\n");
    }

    function _sliceSelected(ed) {
        if (!ed || ed.selectionStart === ed.selectionEnd) return "";
        return String(ed.text || "").substring(ed.selectionStart, ed.selectionEnd);
    }

    function _syncSelectionState() {
        var total = _segmentCount();
        var firstActive = -1;
        var lastActive = -1;

        for (var i = 0; i < total; i++) {
            var ed = _getSegEdit(i);
            if (ed && ed.selectionStart !== ed.selectionEnd) {
                if (firstActive === -1) firstActive = i;
                lastActive = i;
            }
        }
        _activeStartSeg = firstActive;
        _activeEndSeg = lastActive;

        if (firstActive === -1) {
            selectedText = "";
            return;
        }

        var parts = [];
        var tSel = _sliceSelected(headerTitleText);
        if (tSel !== "") parts.push(tSel);

        var rowCount = rowsRepeater ? rowsRepeater.count : 0;
        for (var r = 0; r < rowCount; r++) {
            var rowItem = rowsRepeater.itemAt(r);
            if (!rowItem) continue;
            var lSel = _sliceSelected(rowItem.labelEdit);
            var vSel = _sliceSelected(rowItem.valEdit);
            if (lSel !== "" && vSel !== "") {
                var trimmedL = lSel.replace(/\s+$/, "");
                var cleanL = /:$/.test(trimmedL) ? trimmedL : (trimmedL + ":");
                parts.push(cleanL + " " + vSel);
            } else if (lSel !== "") {
                parts.push(lSel);
            } else if (vSel !== "") {
                parts.push(vSel);
            }
        }

        selectedText = parts.join("\n");
    }

    function _clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    function _posInEdit(ed, x, y) {
        if (!ed) return 0;
        var pt = cardRoot.mapToItem(ed, x, y);
        var lx = _clamp(pt.x, 0, Math.max(0, ed.width));
        var ly = _clamp(pt.y, 0, Math.max(0, ed.height));
        return ed.positionAt(lx, ly);
    }

    function _findSegAndPosAt(x, y) {
        if (!headerTitleText) return null;
        var rowCount = rowsRepeater ? rowsRepeater.count : 0;

        if (y < 0) {
            return { seg: 0, pos: 0 };
        }

        var titleBottom = headerTitleText.y + headerTitleText.height;
        var splitHeaderY = rowCount > 0 ? (titleBottom + dividerLine.height / 2 + cardRoot.rowSpacing) : cardRoot.height;
        if (rowCount === 0 || y <= splitHeaderY) {
            return { seg: 0, pos: _posInEdit(headerTitleText, x, y) };
        }

        var lastRowItem = rowsRepeater.itemAt(rowCount - 1);
        if (lastRowItem && y > lastRowItem.y + lastRowItem.height + 2) {
            var lastEd = lastRowItem.valEdit;
            return { seg: 1 + (rowCount - 1) * 2 + 1, pos: lastEd ? lastEd.length : 0 };
        }

        var chosenIdx = rowCount - 1;
        for (var r = 0; r < rowCount; r++) {
            var item = rowsRepeater.itemAt(r);
            if (!item) continue;
            var nextItem = (r + 1 < rowCount) ? rowsRepeater.itemAt(r + 1) : null;
            var boundaryY = nextItem
                ? ((item.y + item.height + nextItem.y) / 2.0)
                : (item.y + item.height + 4);
            if (y <= boundaryY) {
                chosenIdx = r;
                break;
            }
        }

        var chosenRow = rowsRepeater.itemAt(chosenIdx);
        if (!chosenRow) return { seg: 0, pos: 0 };

        var ptRow = cardRoot.mapToItem(chosenRow, x, y);
        var splitColX = chosenRow.valEdit ? (chosenRow.valEdit.x - 4) : cardRoot.labelWidth;
        if (ptRow.x < splitColX && chosenRow.labelEdit) {
            return { seg: 1 + chosenIdx * 2, pos: _posInEdit(chosenRow.labelEdit, x, y) };
        }
        return { seg: 1 + chosenIdx * 2 + 1, pos: _posInEdit(chosenRow.valEdit, x, y) };
    }

    function _setRange(segA, posA, segB, posB) {
        var total = _segmentCount();
        if (total <= 0) return;

        var sSeg = segA;
        var sPos = posA;
        var eSeg = segB;
        var ePos = posB;

        if (sSeg > eSeg) {
            sSeg = segB;
            sPos = posB;
            eSeg = segA;
            ePos = posA;
        } else if (sSeg === eSeg && sPos > ePos) {
            var tmp = sPos;
            sPos = ePos;
            ePos = tmp;
        }

        _rangeStartSeg = sSeg;
        _rangeStartPos = sPos;
        _rangeEndSeg = eSeg;
        _rangeEndPos = ePos;

        for (var i = 0; i < total; i++) {
            var ed = _getSegEdit(i);
            if (!ed) continue;
            if (i < sSeg || i > eSeg) {
                ed.deselect();
            } else if (sSeg === eSeg) {
                if (sPos === ePos) {
                    ed.deselect();
                } else {
                    ed.select(_clamp(sPos, 0, ed.length), _clamp(ePos, 0, ed.length));
                }
            } else if (i === sSeg) {
                if (sPos >= ed.length) {
                    ed.deselect();
                } else {
                    ed.select(_clamp(sPos, 0, ed.length), ed.length);
                }
            } else if (i === eSeg) {
                if (ePos <= 0) {
                    ed.deselect();
                } else {
                    ed.select(0, _clamp(ePos, 0, ed.length));
                }
            } else {
                ed.selectAll();
            }
        }

        _syncSelectionState();
    }

    function selectAll() {
        var total = _segmentCount();
        if (total <= 0) return;
        var lastEd = _getSegEdit(total - 1);
        _setRange(0, 0, total - 1, lastEd ? lastEd.length : 0);
        cardRoot.forceActiveFocus();
    }

    function clearSelection() {
        var total = _segmentCount();
        for (var i = 0; i < total; i++) {
            var ed = _getSegEdit(i);
            if (ed && ed.selectionStart !== ed.selectionEnd) {
                ed.deselect();
            }
        }
        _rangeStartSeg = -1;
        _rangeStartPos = 0;
        _rangeEndSeg = -1;
        _rangeEndPos = 0;
        _activeStartSeg = -1;
        _activeEndSeg = -1;
        selectedText = "";
    }

    function copy() {
        if (selectedText === "") return;
        if (typeof Quickshell.clipboardText !== "undefined") {
            Quickshell.clipboardText = selectedText;
        }
        Quickshell.execDetached(["wl-copy", "--", selectedText]);
    }

    function handleTeardropDrag(isStart, segEdit, cursorObj, px, py) {
        if (!cardRoot.pinned || !cardRoot.hasSelection || !segEdit || !cursorObj) return;
        var pt = cardRoot.mapFromItem(segEdit, px - cursorObj.extraMargin, py);
        var hit = _findSegAndPosAt(pt.x, pt.y);
        if (!hit) return;
        if (isStart) {
            _setRange(hit.seg, hit.pos, _rangeEndSeg, _rangeEndPos);
        } else {
            _setRange(_rangeStartSeg, _rangeStartPos, hit.seg, hit.pos);
        }
    }

    Keys.onPressed: (event) => {
        if (!cardRoot.pinned) return;
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_C) {
            if (cardRoot.selectedText !== "") {
                cardRoot.copy();
                event.accepted = true;
            }
        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_A) {
            cardRoot.selectAll();
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape && cardRoot.hasSelection) {
            cardRoot.clearSelection();
            event.accepted = true;
        }
    }

    ColumnLayout {
        id: innerCol
        anchors.fill: parent
        spacing: cardRoot.rowSpacing

        // Cabecera
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            TextEdit {
                id: headerTitleText
                Layout.fillWidth: true
                text: cardRoot.title
                color: Theme.accent
                readOnly: true
                selectByMouse: false
                activeFocusOnPress: false
                wrapMode: TextEdit.NoWrap
                font {
                    pixelSize: 11
                    bold: true
                    family: Theme.fontFamilyDisplay
                }

                CustomTextCursor {
                    id: headerCursor
                    selectedTextColor: Theme.accent
                    multiSelectionMode: cardRoot.pinned && cardRoot.hasSelection
                    showStartBoundary: 0 === cardRoot._activeStartSeg
                    showEndBoundary: 0 === cardRoot._activeEndSeg
                    externalHandleDragCallback: function(isStart, px, py) {
                        cardRoot.handleTeardropDrag(isStart, headerTitleText, headerCursor, px, py);
                    }
                }
            }
        }

        Rectangle {
            id: dividerLine
            Layout.fillWidth: true
            height: 1
            color: cardRoot.dividerColor
        }

        // Filas de Especificaciones
        Repeater {
            id: rowsRepeater
            model: cardRoot.rows

            delegate: RowLayout {
                id: rowItem
                required property var modelData
                required property int index

                readonly property int labelSegIdx: 1 + index * 2
                readonly property int valSegIdx: 1 + index * 2 + 1
                property alias labelEdit: rowLabelEdit
                property alias valEdit: rowValEdit

                Layout.fillWidth: true
                spacing: 8

                TextEdit {
                    id: rowLabelEdit
                    Layout.preferredWidth: cardRoot.labelWidth
                    Layout.maximumWidth: cardRoot.labelWidth
                    text: rowItem.modelData ? (rowItem.modelData.label || "") : ""
                    color: Theme.muted
                    readOnly: true
                    selectByMouse: false
                    activeFocusOnPress: false
                    wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                    font {
                        pixelSize: 10
                        family: Theme.fontFamily
                    }

                    CustomTextCursor {
                        id: labelCursor
                        selectedTextColor: Theme.text
                        multiSelectionMode: cardRoot.pinned && cardRoot.hasSelection
                        showStartBoundary: rowItem.labelSegIdx === cardRoot._activeStartSeg
                        showEndBoundary: rowItem.labelSegIdx === cardRoot._activeEndSeg
                        externalHandleDragCallback: function(isStart, px, py) {
                            cardRoot.handleTeardropDrag(isStart, rowLabelEdit, labelCursor, px, py);
                        }
                    }
                }

                TextEdit {
                    id: rowValEdit
                    Layout.fillWidth: true
                    text: rowItem.modelData ? (rowItem.modelData.value || "—") : "—"
                    color: Theme.text
                    readOnly: true
                    selectByMouse: false
                    activeFocusOnPress: false
                    wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                    font {
                        pixelSize: 10
                        family: Theme.fontFamilyMonospace
                    }

                    CustomTextCursor {
                        id: valCursor
                        selectedTextColor: Theme.text
                        multiSelectionMode: cardRoot.pinned && cardRoot.hasSelection
                        showStartBoundary: rowItem.valSegIdx === cardRoot._activeStartSeg
                        showEndBoundary: rowItem.valSegIdx === cardRoot._activeEndSeg
                        externalHandleDragCallback: function(isStart, px, py) {
                            cardRoot.handleTeardropDrag(isStart, rowValEdit, valCursor, px, py);
                        }
                    }
                }
            }
        }
    }

    // Superficie unificada de selección continua al estar fijada
    MouseArea {
        id: selMouseArea
        anchors.fill: parent
        anchors.margins: -8
        z: 20
        enabled: cardRoot.pinned
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: cardRoot.pinned ? Qt.IBeamCursor : Qt.ArrowCursor
        preventStealing: true

        property bool _dragging: false
        property bool _didDrag: false
        property bool _doubleClickedRecently: false
        property bool _tripleClickedRecently: false
        property int _anchorSeg: -1
        property int _anchorPos: 0
        property real _pressX: 0
        property real _pressY: 0
        property double _lastDoubleClickMs: 0
        property real _lastDoubleX: 0
        property real _lastDoubleY: 0

        function _localPt(mouse) {
            return selMouseArea.mapToItem(cardRoot, mouse.x, mouse.y);
        }

        onPressed: (mouse) => {
            if (!cardRoot.pinned) return;
            cardRoot.forceActiveFocus();

            if (mouse.button === Qt.RightButton) {
                if (cardRoot.contextMenu) {
                    cardRoot.contextMenu.open(cardRoot);
                }
                return;
            }

            var now = Date.now();
            if ((now - _lastDoubleClickMs) < 350 && Math.hypot(mouse.x - _lastDoubleX, mouse.y - _lastDoubleY) < 8) {
                _tripleClickedRecently = true;
                _dragging = false;
                _didDrag = false;
                _lastDoubleClickMs = 0;
                cardRoot.selectAll();
                return;
            }

            _doubleClickedRecently = false;
            _tripleClickedRecently = false;
            _pressX = mouse.x;
            _pressY = mouse.y;
            _didDrag = false;

            var pt = _localPt(mouse);
            var hit = cardRoot._findSegAndPosAt(pt.x, pt.y);
            if (!hit) return;

            _anchorSeg = hit.seg;
            _anchorPos = hit.pos;
            _dragging = true;
            cardRoot.clearSelection();
        }

        onPositionChanged: (mouse) => {
            if (!_dragging || _anchorSeg < 0) return;
            if (!_didDrag && Math.abs(mouse.x - _pressX) < 3 && Math.abs(mouse.y - _pressY) < 3) return;
            _didDrag = true;

            var pt = _localPt(mouse);
            var curHit = cardRoot._findSegAndPosAt(pt.x, pt.y);
            if (!curHit) return;
            cardRoot._setRange(_anchorSeg, _anchorPos, curHit.seg, curHit.pos);
        }

        onDoubleClicked: (mouse) => {
            if (mouse.button !== Qt.LeftButton || !cardRoot.pinned) return;
            _doubleClickedRecently = true;
            _dragging = false;
            _didDrag = false;
            _lastDoubleClickMs = Date.now();
            _lastDoubleX = mouse.x;
            _lastDoubleY = mouse.y;

            var pt = _localPt(mouse);
            var hit = cardRoot._findSegAndPosAt(pt.x, pt.y);
            if (!hit) return;
            var ed = cardRoot._getSegEdit(hit.seg);
            if (!ed) return;

            cardRoot.clearSelection();
            ed.cursorPosition = hit.pos;
            ed.selectWord();
            cardRoot._rangeStartSeg = hit.seg;
            cardRoot._rangeEndSeg = hit.seg;
            cardRoot._rangeStartPos = ed.selectionStart;
            cardRoot._rangeEndPos = ed.selectionEnd;
            cardRoot._syncSelectionState();
        }

        onReleased: (mouse) => {
            if (mouse.button === Qt.RightButton) return;
            if (_tripleClickedRecently) {
                _tripleClickedRecently = false;
            } else if (_doubleClickedRecently) {
                _doubleClickedRecently = false;
            } else if (!_didDrag && _anchorSeg >= 0) {
                cardRoot.clearSelection();
                var ed = cardRoot._getSegEdit(_anchorSeg);
                if (ed) {
                    ed.forceActiveFocus();
                    ed.cursorPosition = _anchorPos;
                }
            }
            _dragging = false;
            _didDrag = false;
            _anchorSeg = -1;
        }

        onCanceled: {
            _dragging = false;
            _didDrag = false;
            _anchorSeg = -1;
        }
    }
}
