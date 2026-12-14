// WorkspaceGrid.qml — canvas único estilo end-4. Todos los workspaces como
// fondos posicionados absolutos + capa superior con todas las ventanas como
// thumbs absolutos (xOffset por workspace + xWithin desde coords reales).
// Drag-drop natural: la ventana misma sigue al cursor.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import CripertoShell 1.0
import "."

Item {
    id: root

    property ShellScreen targetScreen: null
    property bool windowVisible: OverviewState.visible
    property bool pickerMode: false
    property real maxWidth: 1500
    property int tileRadius: 8
    signal workspaceSelected(int wsId)
    readonly property string currentMonitorName: (targetScreen && targetScreen.name)
        ? targetScreen.name
        : ((Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : "")
    readonly property var wsList: {
        var _trigger = OverviewState.workspaceMonitors
        var _wsVer = HyprlandEvents.workspacesVersion
        var _wsVals = (Hyprland.workspaces && Hyprland.workspaces.values) ? Hyprland.workspaces.values : []
        if (root.pickerMode) {
            var seen = ({})
            var all = []
            for (var wsIdStr in OverviewState.workspaceMonitors) {
                var wid = parseInt(wsIdStr, 10)
                if (!isNaN(wid) && wid > 0 && !seen[wid]) {
                    seen[wid] = true
                    all.push(wid)
                }
            }
            for (var i = 0; i < _wsVals.length; i++) {
                var w = _wsVals[i]
                if (w && w.id > 0 && !seen[w.id]) {
                    seen[w.id] = true
                    all.push(w.id)
                }
            }
            if (all.length > 0) {
                return all.sort(function(a, b) { return a - b })
            }
        }
        var list = OverviewState.getWorkspacesForMonitor(currentMonitorName)
        return list.length > 0 ? list : [1] // Fallback a 1 si no hay monitor asignado
    }

    readonly property int cols: OverviewState.gridCols
    readonly property int effectiveCols: Math.max(1, Math.min(cols, wsList.length))
    readonly property real spacing: 10
    
    implicitWidth: effectiveCols * tileWidth + Math.max(0, effectiveCols - 1) * spacing
    implicitHeight: canvas.implicitHeight

    readonly property real baseTileWidth: 260
    readonly property real tileWidth: maxWidth > 0
        ? Math.floor(Math.min(baseTileWidth, Math.max(80, (maxWidth - spacing * (effectiveCols - 1)) / effectiveCols)))
        : baseTileWidth

    // Estado global del drag
    property int draggingFromWs: -1
    property int draggingTargetWs: -1
    property string draggingAddress: ""

    readonly property var tiledCountByWs: {
        var counts = ({})
        if (!OverviewState.resizeEnabled) return counts
        var clients = OverviewState.clientsByAddr || ({})
        for (var addr in clients) {
            var c = clients[addr]
            if (c && !c.floating && c.workspace && c.workspace.id >= 0) {
                var wid = c.workspace.id
                counts[wid] = (counts[wid] || 0) + 1
            }
        }
        return counts
    }

    function tiledCountForWs(wsId) {
        return tiledCountByWs[wsId] || 0
    }

    property var _tiles: ({})
    property int _tilesRevision: 0
    function getTile(wsId) { return _tiles[wsId] }

    function freshClient(addr) {
        var a = OverviewState.normalizeAddr(addr)
        return a ? (OverviewState.clientsByAddr[a] || null) : null
    }

    function resolveWorkspaceMonitor(wsId) {
        if (OverviewState.workspaceMonitors[wsId]) return OverviewState.workspaceMonitors[wsId]
        var wsVals = (Hyprland.workspaces && Hyprland.workspaces.values) ? Hyprland.workspaces.values : []
        for (var i = 0; i < wsVals.length; i++) {
            var w = wsVals[i]
            if (w && w.id === wsId && w.monitor && w.monitor.name) {
                return w.monitor.name
            }
        }
        return root.currentMonitorName
    }

    function resetDragging() {
        draggingFromWs = -1
        draggingTargetWs = -1
        draggingAddress = ""
    }

    Connections {
        target: OverviewState
        function onVisibleChanged() {
            if (!OverviewState.visible) root.resetDragging()
        }
    }

    Grid {
        id: canvas
        z: 0
        columns: root.effectiveCols
        spacing: root.spacing

        // Un Item por workspace: únicamente backplate + drop target
        Repeater {
            model: root.wsList
            delegate: Item {
                id: wsTileRoot
                required property int modelData
                readonly property int wsId: modelData

                Component.onCompleted: {
                    root._tiles[wsId] = wsTileRoot
                    root._tilesRevision++
                }
                Component.onDestruction: {
                    if (root._tiles[wsId] === wsTileRoot) {
                        delete root._tiles[wsId]
                        root._tilesRevision++
                    }
                }

                // Lookup del monitor específico de este workspace
                readonly property string monitorName: root.resolveWorkspaceMonitor(wsId)
                readonly property var monObj: HyprlandEvents.getMonitor(monitorName) || (root.targetScreen ? HyprlandEvents.getMonitor(root.targetScreen) : null) || Hyprland.focusedMonitor
                
                readonly property real monScale: (monObj && monObj.scale > 0) ? monObj.scale : 1.0
                readonly property int monTransform: (monObj && monObj.lastIpcObject && typeof monObj.lastIpcObject.transform === "number")
                    ? monObj.lastIpcObject.transform
                    : 0
                readonly property bool _isRotated: (monTransform % 2) === 1
                readonly property real _rawW: ((monObj && monObj.width) ? monObj.width : 1920) / monScale
                readonly property real _rawH: ((monObj && monObj.height) ? monObj.height : 1080) / monScale
                readonly property real monW: _isRotated ? _rawH : _rawW
                readonly property real monH: _isRotated ? _rawW : _rawH
                readonly property real monX: (monObj && monObj.x !== undefined) ? monObj.x : 0
                readonly property real monY: (monObj && monObj.y !== undefined) ? monObj.y : 0
                
                readonly property real maxTileHeight: 220
                readonly property real _rawScale: monW > 0 ? (root.tileWidth / monW) : 1.0
                readonly property real scale: (monH > 0 && monH * _rawScale > maxTileHeight)
                    ? (maxTileHeight / monH)
                    : _rawScale
                readonly property alias backplateRef: backplate
                
                width: root.tileWidth
                height: Math.min(maxTileHeight, monH * scale)

                // Backplate
                WorkspaceTile {
                    id: backplate
                    anchors.fill: parent
                    wsId: wsTileRoot.wsId
                    gridRef: root
                }
            }
        }
    }

    // Capa única de ventanas O(N): instancia un único WindowThumb por toplevel abierto
    // en lugar de duplicarlo en cada tile de workspace (W × N → N).
    Item {
        id: thumbsLayer
        anchors.fill: canvas
        z: root.draggingAddress !== "" ? 3 : 1

        // Planificador escalonado a máx. 5 FPS para las miniaturas (live: false)
        ScreencopyScheduler {
            id: captureScheduler
            repeater: thumbsRepeater
            active: (root.pickerMode ? (root.windowVisible && root.visible) : OverviewState.visible) && thumbsRepeater.count > 0
            perWindowIntervalMs: 200
            minTickIntervalMs: 50
        }

        Repeater {
            id: thumbsRepeater
            model: (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []

            delegate: Item {
                id: tileClipWrapper
                required property var modelData

                readonly property string addrKey: OverviewState.normalizeAddr((modelData && modelData.address) ? modelData.address : "")
                readonly property var fresh: addrKey ? (OverviewState.clientsByAddr[addrKey] || null) : null
                readonly property int thumbWsId: (fresh && fresh.workspace)
                    ? fresh.workspace.id
                    : ((modelData && modelData.workspace) ? modelData.workspace.id : -1)

                readonly property var targetTile: {
                    void root._tilesRevision
                    return root._tiles[thumbWsId] || null
                }

                readonly property var atArr: (fresh && fresh.at) ? fresh.at : [0, 0]
                readonly property var szArr: (fresh && fresh.size) ? fresh.size : [0, 0]
                readonly property bool shouldShowThumb: targetTile !== null && fresh !== null && fresh.mapped !== false && fresh.hidden !== true && szArr[0] > 0 && szArr[1] > 0

                readonly property bool canRefresh: tileClipWrapper.visible && thumb.canRefresh
                readonly property alias isPriorityThumb: thumb.isPriorityThumb
                property alias lastCaptureMs: thumb.lastCaptureMs
                function refreshThumb() { thumb.refreshThumb() }

                x: targetTile ? targetTile.x : 0
                y: targetTile ? targetTile.y : 0
                width: targetTile ? targetTile.width : 0
                height: targetTile ? targetTile.height : 0

                clip: targetTile !== null && !thumb.Drag.active && !thumb.isResizing

                visible: shouldShowThumb

                z: (thumb.Drag.active || thumb.isResizing) ? 9999 : (
                    ((fresh && fresh.floating) ? 2000 : 1000) +
                    (thumb.isFocused ? 500 : 0) -
                    ((fresh && fresh.focusHistoryID !== undefined) ? fresh.focusHistoryID : 999)
                )

                WindowThumb {
                    id: thumb
                    toplevel: tileClipWrapper.modelData

                    readonly property real tileMonX: tileClipWrapper.targetTile ? tileClipWrapper.targetTile.monX : 0
                    readonly property real tileMonY: tileClipWrapper.targetTile ? tileClipWrapper.targetTile.monY : 0
                    readonly property real tileScale: tileClipWrapper.targetTile ? tileClipWrapper.targetTile.scale : 1.0

                    readonly property real rawX: (tileClipWrapper.atArr[0] - tileMonX) * tileScale
                    readonly property real rawY: (tileClipWrapper.atArr[1] - tileMonY) * tileScale
                    readonly property real rawW: Math.max(20, tileClipWrapper.szArr[0] * tileScale)
                    readonly property real rawH: Math.max(15, tileClipWrapper.szArr[1] * tileScale)

                    visible: tileClipWrapper.shouldShowThumb
                    inThisTile: tileClipWrapper.targetTile !== null

                    gridRef: root
                    initX: rawX
                    initY: rawY
                    initW: rawW
                    initH: rawH
                }
            }
        }
    }

    // Overlay de bordes por encima de las ventanas clipeadas (debajo cuando se arrastra)
    Item {
        id: bordersLayer
        anchors.fill: canvas
        z: 2
        enabled: false

        Repeater {
            model: root.wsList
            delegate: Rectangle {
                required property int modelData
                readonly property var tile: {
                    void root._tilesRevision
                    return root._tiles[modelData] || null
                }
                visible: tile !== null
                x: tile ? tile.x : 0
                y: tile ? tile.y : 0
                width: tile ? tile.width : 0
                height: tile ? tile.height : 0
                color: "transparent"
                radius: (tile && tile.backplateRef) ? tile.backplateRef.radius : root.tileRadius
                border.color: (tile && tile.backplateRef) ? tile.backplateRef.border.color : "transparent"
                border.width: (tile && tile.backplateRef) ? tile.backplateRef.border.width : 0
            }
        }
    }
}
