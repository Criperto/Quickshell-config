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
    readonly property string currentMonitorName: (targetScreen && targetScreen.name)
        ? targetScreen.name
        : ((Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : "")
    readonly property var wsList: {
        var _trigger = OverviewState.workspaceMonitors
        var list = OverviewState.getWorkspacesForMonitor(currentMonitorName)
        return list.length > 0 ? list : [1] // Fallback a 1 si no hay monitor asignado
    }

    readonly property int cols: OverviewState.gridCols
    readonly property real spacing: 10
    
    implicitHeight: canvas.implicitHeight

    readonly property real baseTileWidth: 260
    readonly property real tileWidth: width > 0 ? Math.min(baseTileWidth, (width - spacing * (cols - 1)) / cols) : baseTileWidth

    // Estado global del drag
    property int draggingFromWs: -1
    property int draggingTargetWs: -1
    property string draggingAddress: ""

    property var _tiles: ({})
    property int _tilesRevision: 0
    function getTile(wsId) { return _tiles[wsId] }

    function freshClient(addr) {
        if (!addr) return null
        var a = addr.startsWith("0x") ? addr : "0x" + addr
        return OverviewState.clientsByAddr[a] || null
    }

    Flow {
        id: canvas
        z: 0
        width: root.width > 0 ? root.width : (root.cols * root.tileWidth + (root.cols - 1) * root.spacing)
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
                readonly property string monitorName: OverviewState.workspaceMonitors[wsId] || root.currentMonitorName
                readonly property var monObj: HyprlandEvents.getMonitor(monitorName) || (root.targetScreen ? HyprlandEvents.getMonitor(root.targetScreen) : null) || Hyprland.focusedMonitor
                
                readonly property real monScale: (monObj && monObj.scale > 0) ? monObj.scale : 1.0
                readonly property real monW: ((monObj && monObj.width) ? monObj.width : 1920) / monScale
                readonly property real monH: ((monObj && monObj.height) ? monObj.height : 1080) / monScale
                readonly property real monX: (monObj && monObj.x !== undefined) ? monObj.x : 0
                readonly property real monY: (monObj && monObj.y !== undefined) ? monObj.y : 0
                
                readonly property real scale: monW > 0 ? (root.tileWidth / monW) : 1.0
                readonly property alias backplateRef: backplate
                
                width: root.tileWidth
                height: monH * scale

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

        // Refresco round-robin de thumbs no focuseados/hovereadas cuando hay 4+ ventanas
        Timer {
            id: roundRobinTimer
            interval: 250
            repeat: true
            property int _rrIdx: 0
            running: OverviewState.visible && thumbsRepeater.count >= 4
            onTriggered: {
                var cnt = thumbsRepeater.count
                if (cnt < 4) return
                for (var tries = 0; tries < cnt; tries++) {
                    var idx = (_rrIdx + tries) % cnt
                    var w = thumbsRepeater.itemAt(idx)
                    if (w && w.isThumbVisible && w.canCapture && !w.isLive) {
                        w.refreshThumb()
                        _rrIdx = (idx + 1) % cnt
                        return
                    }
                }
            }
        }

        Repeater {
            id: thumbsRepeater
            model: (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []

            delegate: Item {
                id: tileClipWrapper
                required property var modelData

                readonly property string addrKey: {
                    var raw = (modelData && modelData.address) ? modelData.address : ""
                    if (!raw) return ""
                    return raw.startsWith("0x") ? raw : "0x" + raw
                }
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
                readonly property bool shouldShowThumb: targetTile !== null && fresh !== null && szArr[0] > 0 && szArr[1] > 0

                readonly property bool isThumbVisible: tileClipWrapper.visible
                readonly property alias canCapture: thumb.canCapture
                readonly property alias isLive: thumb.isLive
                function refreshThumb() { thumb.refreshThumb() }

                x: targetTile ? targetTile.x : 0
                y: targetTile ? targetTile.y : 0
                width: targetTile ? targetTile.width : 0
                height: targetTile ? targetTile.height : 0

                clip: targetTile !== null && (
                    root.draggingAddress === ""
                    || root.draggingTargetWs === tileClipWrapper.thumbWsId
                    || (root.draggingFromWs === tileClipWrapper.thumbWsId && root.draggingTargetWs === -1)
                )

                visible: shouldShowThumb

                z: (thumb.Drag.active || thumb.isResizing) ? 9999 : (
                    ((fresh && fresh.floating) ? 2000 : 1000) +
                    (thumb.isFocused ? 500 : 0) -
                    ((fresh && fresh.focusHistoryID !== undefined) ? fresh.focusHistoryID : 999)
                )

                WindowThumb {
                    id: thumb
                    toplevel: tileClipWrapper.modelData
                    totalWindowsCount: thumbsRepeater.count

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
                radius: (tile && tile.backplateRef) ? tile.backplateRef.radius : 10
                border.color: (tile && tile.backplateRef) ? tile.backplateRef.border.color : "transparent"
                border.width: (tile && tile.backplateRef) ? tile.backplateRef.border.width : 0
            }
        }
    }
}
