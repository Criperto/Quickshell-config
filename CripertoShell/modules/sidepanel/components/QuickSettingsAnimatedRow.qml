import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts

// QuickSettingsAnimatedRow.qml — Fila automática de grilla de 4 columnas (1..4 botones con spans variables).
// Sincroniza un ListModel in-place por tileId para que al agregar, reordenar o redimensionar
// botones con el handle diagonal, los botones restantes animen suavemente su x y width con SpringAnimation.
Item {
    id: rowRoot

    required property int rowIndex
    required property var itemsArr
    property var spansArr: []
    required property var catalog
    required property var dragController
    required property Item panelRoot
    property Item dragHost: null
    required property Item gridRoot
    required property bool editMode

    signal longPressEditRequested()
    signal tileMountChanged(string tileId, Item itemRef, bool unregister)
    signal tileGeomChanged(string tileId)
    signal spansCommitted(var nextSpans)

    Layout.fillWidth: true
    implicitHeight: 52
    height: 52

    property bool _layoutReady: false
    property var _previewSpans: null

    function _armLayoutReady() {
        if (!_layoutReady && rowRoot.width > 0 && rowListModel.count > 0 && !layoutReadyTimer.running) {
            layoutReadyTimer.start();
        }
    }

    Timer {
        id: layoutReadyTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (rowRoot.width > 0 && rowListModel.count > 0) {
                rowRoot._layoutReady = true;
            }
        }
    }

    Component.onDestruction: layoutReadyTimer.stop()

    onWidthChanged: _armLayoutReady()

    readonly property int itemCount: Math.max(1, rowListModel.count)
    readonly property int gridCols: SidePanelConfig.totalGridCols
    readonly property int minTileSpan: SidePanelConfig.minTileSpan
    readonly property real itemGap: 12
    readonly property real pitchWidth: rowRoot.width > 0
        ? Math.max(12, (rowRoot.width + itemGap) / gridCols)
        : 33.33

    readonly property bool isDropTargetRow: dragController
        && dragController.active
        && dragController.dropTargetZone === "grid_row"
        && dragController.dropRow === rowRoot.rowIndex

    ListModel {
        id: rowListModel
    }

    function syncModel() {
        var raw = SidePanelConfig.toJsArray(rowRoot.itemsArr);
        var target = [];
        for (var k = 0; k < raw.length; k++) {
            if (raw[k] !== undefined && raw[k] !== null) {
                target.push(String(raw[k]));
            }
        }
        var rawSpans = rowRoot._previewSpans ? rowRoot._previewSpans : rowRoot.spansArr;
        var normSpans = SidePanelConfig.normalizeRowSpans(target.length, rawSpans, gridCols);

        // 1. Quitar los que ya no pertenecen a esta fila
        for (var i = rowListModel.count - 1; i >= 0; i--) {
            var curId = rowListModel.get(i).tileId;
            if (target.indexOf(curId) === -1) {
                rowListModel.remove(i);
            }
        }
        // 2. Insertar o mover en el orden exacto y actualizar span / colOffset in-place
        var colCursor = 0;
        for (var t = 0; t < target.length; t++) {
            var wantId = String(target[t]);
            var wantSpan = normSpans[t] || rowRoot.minTileSpan;
            var wantCol = colCursor;
            colCursor += wantSpan;

            var foundIdx = -1;
            for (var j = t; j < rowListModel.count; j++) {
                if (rowListModel.get(j).tileId === wantId) {
                    foundIdx = j;
                    break;
                }
            }
            if (foundIdx === -1) {
                rowListModel.insert(t, { "tileId": wantId, "tileSpan": wantSpan, "colOffset": wantCol });
            } else {
                if (foundIdx !== t) {
                    rowListModel.move(foundIdx, t, 1);
                }
                var curRow = rowListModel.get(t);
                if (curRow.tileSpan !== wantSpan) {
                    rowListModel.setProperty(t, "tileSpan", wantSpan);
                }
                if (curRow.colOffset !== wantCol) {
                    rowListModel.setProperty(t, "colOffset", wantCol);
                }
            }
        }
        _armLayoutReady();
    }

    onItemsArrChanged: {
        _previewSpans = null;
        syncModel();
    }
    onSpansArrChanged: {
        _previewSpans = null;
        syncModel();
    }
    Component.onCompleted: syncModel()

    function computeDropIndex(localX) {
        var n = rowListModel.count;
        if (n <= 0 || rowRoot.width <= 0) return 0;
        for (var i = 0; i < n; i++) {
            var entry = rowListModel.get(i);
            var ix = entry.colOffset * rowRoot.pitchWidth;
            var iw = Math.max(40, entry.tileSpan * rowRoot.pitchWidth - rowRoot.itemGap);
            if (localX < ix + iw * 0.5) {
                return i;
            }
        }
        return n;
    }

    Repeater {
        model: rowListModel

        delegate: QuickSettingTile {
            id: tileDelegate
            required property string tileId
            required property int tileSpan
            required property int colOffset
            required property int index

            readonly property int slotIndex: index
            readonly property real targetX: colOffset * rowRoot.pitchWidth
            readonly property real targetW: Math.max(40, tileSpan * rowRoot.pitchWidth - rowRoot.itemGap)
            readonly property bool isBeingDragged: rowRoot.dragController
                && rowRoot.dragController.active
                && rowRoot.dragController.sourceOrigin === "grid"
                && rowRoot.dragController.tileId === tileDelegate.tileId

            y: 0
            x: targetX
            width: targetW
            height: 52
            z: isResizing ? 10 : 0

            tileSpec: rowRoot.catalog ? rowRoot.catalog.getTileSpec(tileDelegate.tileId) : null
            compactMode: tileSpan < 6
            span: tileSpan
            minSpan: rowRoot.minTileSpan
            maxSpan: Math.max(rowRoot.minTileSpan, rowRoot.gridCols - (rowRoot.itemCount - 1) * rowRoot.minTileSpan)
            resizeUnitStep: rowRoot.pitchWidth
            resizable: rowRoot.itemCount < 4
            interactive: true
            editMode: rowRoot.editMode
            dragHost: rowRoot.dragHost ? rowRoot.dragHost : rowRoot.panelRoot
            isDragSourceGhost: isBeingDragged

            Behavior on x {
                enabled: rowRoot._layoutReady && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring: SidePanelConfig.tileSpring
                    damping: SidePanelConfig.tileDamping
                    mass: SidePanelConfig.tileMass
                    epsilon: SidePanelConfig.tileEpsilon
                }
            }

            Behavior on width {
                enabled: rowRoot._layoutReady && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring: SidePanelConfig.tileSpring
                    damping: SidePanelConfig.tileDamping
                    mass: SidePanelConfig.tileMass
                    epsilon: SidePanelConfig.tileEpsilon
                }
            }

            Component.onCompleted: rowRoot.tileMountChanged(tileDelegate.tileId, tileDelegate, false)
            onVisibleChanged: rowRoot.tileMountChanged(tileDelegate.tileId, tileDelegate, !visible)
            Component.onDestruction: rowRoot.tileMountChanged(tileDelegate.tileId, tileDelegate, true)
            onXChanged: rowRoot.tileGeomChanged(tileDelegate.tileId)
            onYChanged: rowRoot.tileGeomChanged(tileDelegate.tileId)
            onWidthChanged: rowRoot.tileGeomChanged(tileDelegate.tileId)
            onHeightChanged: rowRoot.tileGeomChanged(tileDelegate.tileId)

            onPrimaryTriggered: if (rowRoot.catalog) rowRoot.catalog.triggerPrimary(tileDelegate.tileId)
            onSecondaryTriggered: if (rowRoot.catalog) rowRoot.catalog.triggerSecondary(tileDelegate.tileId)
            onLongPressEditRequested: rowRoot.longPressEditRequested()

            onResizeStarted: curSpan => {
                if (rowRoot.dragController) {
                    rowRoot.dragController.resizingActive = true;
                }
            }
            onResizeDesiredSpanChanged: desiredSpan => {
                rowRoot._previewSpans = SidePanelConfig.computeResizedRowSpans(
                    rowRoot.itemsArr,
                    rowRoot.spansArr,
                    tileDelegate.slotIndex,
                    desiredSpan,
                    rowRoot.gridCols
                );
                rowRoot.syncModel();
            }
            onResizeEnded: desiredSpan => {
                var committed = SidePanelConfig.computeResizedRowSpans(
                    rowRoot.itemsArr,
                    rowRoot.spansArr,
                    tileDelegate.slotIndex,
                    desiredSpan,
                    rowRoot.gridCols
                );
                var currentNorm = SidePanelConfig.normalizeRowSpans(rowRoot.itemsArr.length, rowRoot.spansArr, rowRoot.gridCols);
                if (JSON.stringify(committed) === JSON.stringify(currentNorm)) {
                    rowRoot._previewSpans = null;
                    rowRoot.syncModel();
                } else {
                    // Mantener _previewSpans hasta que spansArr confirme el commit y evitar rebote de 1 frame
                    rowRoot._previewSpans = committed;
                }
                if (rowRoot.dragController) {
                    rowRoot.dragController.resizingActive = false;
                }
                rowRoot.spansCommitted(committed);
            }
            onResizeCanceled: {
                rowRoot._previewSpans = null;
                rowRoot.syncModel();
                if (rowRoot.dragController) {
                    rowRoot.dragController.resizingActive = false;
                }
            }

            onDragStarted: (panelX, panelY, grabX, grabY, tileW, tileH, compact) => {
                if (rowRoot.dragController) {
                    rowRoot.dragController.beginDrag({
                        kind: "tile",
                        tileId: tileDelegate.tileId,
                        origin: "grid",
                        row: rowRoot.rowIndex,
                        idx: tileDelegate.slotIndex,
                        panelX: panelX,
                        panelY: panelY,
                        grabOffsetX: grabX,
                        grabOffsetY: grabY,
                        width: tileW,
                        height: tileH,
                        compact: compact
                    });
                }
            }
            onDragMoved: (panelX, panelY) => {
                if (rowRoot.dragController) rowRoot.dragController.updateDrag(panelX, panelY);
            }
            onDragEnded: (panelX, panelY) => {
                if (rowRoot.dragController) rowRoot.dragController.endDrag(panelX, panelY);
            }
            onDragCanceled: {
                if (rowRoot.dragController) rowRoot.dragController.cancelDrag();
            }
        }
    }

    // Indicador vertical de inserción al arrastrar dentro de esta fila
    Rectangle {
        visible: rowRoot.isDropTargetRow
        z: 30
        width: 4
        height: 40
        radius: 2
        y: 6
        x: {
            var slot = rowRoot.dragController ? rowRoot.dragController.dropSlot : 0;
            var n = rowListModel.count;
            if (n <= 0 || slot <= 0) return -2;
            if (slot >= n) {
                var last = rowListModel.get(n - 1);
                var endX = last.colOffset * rowRoot.pitchWidth + Math.max(40, last.tileSpan * rowRoot.pitchWidth - rowRoot.itemGap);
                return Math.min(rowRoot.width - 4, endX + 2);
            }
            var target = rowListModel.get(slot);
            return target.colOffset * rowRoot.pitchWidth - (rowRoot.itemGap * 0.5) - 2;
        }
        color: Theme.accent
    }
}
