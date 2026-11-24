import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts

// QuickSettingsAnimatedRow.qml — Fila automática de 1..4 botones.
// Sincroniza un ListModel in-place por tileId para que al cambiar la cantidad de ítems
// (1 <-> 2 <-> 3 <-> 4), los botones restantes animen suavemente su x y width con SpringAnimation.
Item {
    id: rowRoot

    required property int rowIndex
    required property var itemsArr
    required property var catalog
    required property var dragController
    required property Item panelRoot
    property Item dragHost: null
    required property Item gridRoot
    required property bool editMode

    signal longPressEditRequested()
    signal tileMountChanged(string tileId, Item itemRef, bool unregister)
    signal tileGeomChanged(string tileId)

    Layout.fillWidth: true
    implicitHeight: 52
    height: 52

    property bool _layoutReady: false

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

    onWidthChanged: _armLayoutReady()

    readonly property int itemCount: Math.max(1, rowListModel.count)
    readonly property real itemGap: itemCount >= 4 ? 10 : 12
    readonly property bool isCompactRow: itemCount >= 3
    readonly property real slotWidth: rowRoot.width > 0
        ? Math.max(36, (rowRoot.width - itemGap * (itemCount - 1)) / itemCount)
        : 100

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
        // 1. Quitar los que ya no pertenecen a esta fila
        for (var i = rowListModel.count - 1; i >= 0; i--) {
            var curId = rowListModel.get(i).tileId;
            if (target.indexOf(curId) === -1) {
                rowListModel.remove(i);
            }
        }
        // 2. Insertar o mover en el orden exacto de target
        for (var t = 0; t < target.length; t++) {
            var wantId = String(target[t]);
            var foundIdx = -1;
            for (var j = t; j < rowListModel.count; j++) {
                if (rowListModel.get(j).tileId === wantId) {
                    foundIdx = j;
                    break;
                }
            }
            if (foundIdx === -1) {
                rowListModel.insert(t, { "tileId": wantId });
            } else if (foundIdx !== t) {
                rowListModel.move(foundIdx, t, 1);
            }
        }
        _armLayoutReady();
    }

    onItemsArrChanged: syncModel()
    Component.onCompleted: syncModel()

    function computeDropIndex(localX) {
        var n = rowListModel.count;
        if (n <= 0 || rowRoot.width <= 0) return 0;
        var step = rowRoot.slotWidth + rowRoot.itemGap;
        var idx = Math.floor((localX + rowRoot.itemGap * 0.5) / Math.max(1, step));
        return Math.max(0, Math.min(n, idx));
    }

    Repeater {
        model: rowListModel

        delegate: QuickSettingTile {
            id: tileDelegate
            required property string tileId
            required property int index

            readonly property int slotIndex: index
            readonly property real targetX: slotIndex * (rowRoot.slotWidth + rowRoot.itemGap)
            readonly property bool isBeingDragged: rowRoot.dragController
                && rowRoot.dragController.active
                && rowRoot.dragController.sourceOrigin === "grid"
                && rowRoot.dragController.tileId === tileDelegate.tileId

            y: 0
            x: targetX
            width: rowRoot.slotWidth
            height: 52

            tileSpec: rowRoot.catalog ? rowRoot.catalog.getTileSpec(tileDelegate.tileId) : null
            compactMode: rowRoot.isCompactRow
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
            if (slot <= 0) return -2;
            if (slot >= n) return Math.min(rowRoot.width - 4, n * rowRoot.slotWidth + (n - 1) * rowRoot.itemGap + 2);
            return slot * (rowRoot.slotWidth + rowRoot.itemGap) - (rowRoot.itemGap * 0.5) - 2;
        }
        color: Theme.accent
    }
}
