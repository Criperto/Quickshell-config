import QtQuick
import CripertoShell 1.0

// QuickSettingsDragController.qml — Controlador compartido de drag & drop entre la grilla activa
// y el cajón inferior de disponibles (usado por SidePanelContent y ConfigApp SidePanelManager).
QtObject {
    id: ctrl

    property Item gridItem: null
    property Item poolItem: null

    property bool active: false
    property bool resizingActive: false
    property string dragKind: ""      // "tile" | "volume" | "brightness"
    property string tileId: ""
    property string sourceOrigin: ""  // "grid" | "pool"
    property int sourceRow: -1
    property int sourceIdx: -1
    property real pointerX: 0
    property real pointerY: 0
    property real grabOffsetX: 0
    property real grabOffsetY: 0
    property real ghostWidth: 160
    property real ghostHeight: 52
    property bool ghostCompact: false

    property string dropTargetZone: "" // "grid_row" | "grid_new_row" | "grid_slider_move" | "pool_remove" | "pool_blocked" | ""
    property int dropRow: -1
    property int dropSlot: -1
    property int dropNewRowIndex: -1
    property int dropVisualNewRowIndex: -1

    function isSliderKind(kind) {
        return kind === "volume" || kind === "brightness";
    }

    function beginDrag(info) {
        if (!info) return;
        dragKind = info.kind || "tile";
        tileId = info.tileId || "";
        sourceOrigin = info.origin || "grid";
        sourceRow = (info.row !== undefined) ? info.row : -1;
        sourceIdx = (info.idx !== undefined) ? info.idx : -1;
        pointerX = info.panelX || 0;
        pointerY = info.panelY || 0;
        grabOffsetX = info.grabOffsetX || 0;
        grabOffsetY = info.grabOffsetY || 0;
        ghostWidth = info.width || 160;
        ghostHeight = info.height || 52;
        ghostCompact = !!info.compact;
        dropTargetZone = "";
        dropRow = -1;
        dropSlot = -1;
        dropNewRowIndex = -1;
        dropVisualNewRowIndex = -1;
        active = true;
        updateDrag(pointerX, pointerY);
    }

    function updateDrag(hostX, hostY) {
        if (!active) return;
        pointerX = hostX;
        pointerY = hostY;

        if (poolItem && typeof poolItem.containsPanelPoint === "function" && poolItem.containsPanelPoint(hostX, hostY)) {
            if (sourceOrigin === "grid") {
                var activeCnt = (gridItem && gridItem.visibleActiveItemsCount !== undefined)
                    ? gridItem.visibleActiveItemsCount
                    : SidePanelConfig.activeItemsCount;
                dropTargetZone = (activeCnt > 1) ? "pool_remove" : "pool_blocked";
            } else {
                dropTargetZone = "";
            }
            dropRow = -1;
            dropSlot = -1;
            dropNewRowIndex = -1;
            dropVisualNewRowIndex = -1;
            return;
        }

        if (gridItem && typeof gridItem.hitTestDrop === "function") {
            var hit = gridItem.hitTestDrop(hostX, hostY, dragKind, sourceOrigin, sourceRow);
            dropTargetZone = (hit && hit.zone) ? hit.zone : "";
            dropRow = (hit && hit.row !== undefined) ? hit.row : -1;
            dropSlot = (hit && hit.slot !== undefined) ? hit.slot : -1;
            dropNewRowIndex = (hit && hit.newRowIdx !== undefined) ? hit.newRowIdx : -1;
            dropVisualNewRowIndex = (hit && hit.visualNewRowIdx !== undefined)
                ? hit.visualNewRowIdx
                : dropNewRowIndex;
        }
    }

    function endDrag(hostX, hostY) {
        if (!active) return;
        updateDrag(hostX, hostY);

        if (dropTargetZone === "pool_remove") {
            if (isSliderKind(dragKind)) {
                SidePanelConfig.removeSliderRow(dragKind);
            } else {
                SidePanelConfig.removeGridTile(sourceRow, sourceIdx);
            }
        } else if (dropTargetZone === "grid_row") {
            if (sourceOrigin === "pool") {
                SidePanelConfig.insertTileInRow(dropRow, dropSlot, tileId);
            } else {
                SidePanelConfig.moveGridTile(sourceRow, sourceIdx, dropRow, dropSlot, false);
            }
        } else if (dropTargetZone === "grid_new_row") {
            if (sourceOrigin === "pool") {
                SidePanelConfig.insertNewRowWithTile(dropNewRowIndex, tileId);
            } else {
                SidePanelConfig.moveGridTile(sourceRow, sourceIdx, dropNewRowIndex, 0, true);
            }
        } else if (dropTargetZone === "grid_slider_move") {
            if (sourceOrigin === "pool") {
                SidePanelConfig.addSliderRow(dragKind, dropNewRowIndex);
            } else if (sourceRow >= 0) {
                var targetIdx = dropNewRowIndex > sourceRow ? (dropNewRowIndex - 1) : dropNewRowIndex;
                SidePanelConfig.moveRow(sourceRow, targetIdx);
            }
        }

        cancelDrag();
    }

    function cancelDrag() {
        active = false;
        resizingActive = false;
        dragKind = "";
        tileId = "";
        sourceOrigin = "";
        sourceRow = -1;
        sourceIdx = -1;
        dropTargetZone = "";
        dropRow = -1;
        dropSlot = -1;
        dropNewRowIndex = -1;
        dropVisualNewRowIndex = -1;
    }
}
