// WorkspaceGrid.qml — canvas único estilo end-4. Todos los workspaces como
// fondos posicionados absolutos + capa superior con todas las ventanas como
// thumbs absolutos (xOffset por workspace + xWithin desde coords reales).
// Drag-drop natural: la ventana misma sigue al cursor.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import quickshell 1.0
import "."

Item {
    id: root

    property ShellScreen targetScreen: null
    readonly property string currentMonitorName: targetScreen?.name ?? Hyprland.focusedMonitor?.name ?? ""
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
    function getTile(wsId) { return _tiles[wsId] }

    function freshClient(addr) {
        if (!addr) return null
        var a = addr.startsWith("0x") ? addr : "0x" + addr
        return OverviewState.clientsByAddr[a] ?? null
    }

    Connections {
        target: OverviewState
        function onDragGlobalXChanged() { root.checkHoveredTile(OverviewState.dragGlobalX, OverviewState.dragGlobalY) }
        function onDragGlobalYChanged() { root.checkHoveredTile(OverviewState.dragGlobalX, OverviewState.dragGlobalY) }
    }

    function checkHoveredTile(gx, gy) {
        if (!OverviewState.isDragging) return
        var mon = (root.targetScreen ? HyprlandEvents.getMonitor(root.targetScreen) : null) || Hyprland.focusedMonitor
        if (!mon) return
        var monX = mon.x ?? 0
        var monY = mon.y ?? 0
        var s = (mon.scale > 0) ? mon.scale : 1.0
        var monW = (mon.width ?? 1920) / s
        var monH = (mon.height ?? 1080) / s

        // Si el cursor está en este monitor
        if (gx >= monX && gx < monX + monW && gy >= monY && gy < monY + monH) {
            for (var wsId in root._tiles) {
                var tile = root._tiles[wsId]
                if (!tile) continue
                var p = tile.mapToItem(null, 0, 0)
                if (p && p.x !== undefined) {
                    var tgx = monX + p.x
                    var tgy = monY + p.y
                    if (gx >= tgx && gx <= tgx + tile.width && gy >= tgy && gy <= tgy + tile.height) {
                        OverviewState.draggingTargetWs = parseInt(wsId, 10)
                        OverviewState.draggingTargetMon = root.currentMonitorName
                        return
                    }
                }
            }
            // Está en este monitor pero fuera de todos los tiles (escritorio libre)
            OverviewState.draggingTargetWs = -1
            OverviewState.draggingTargetMon = root.currentMonitorName
        }
    }

    Flow {
        id: canvas
        width: root.width > 0 ? root.width : (root.cols * root.tileWidth + (root.cols - 1) * root.spacing)
        spacing: root.spacing

        // Un Item por workspace: backplate + ventanas propias con clip
        Repeater {
            model: root.wsList
            delegate: Item {
                id: wsTileRoot
                readonly property int wsId: modelData

                Component.onCompleted: root._tiles[wsId] = wsTileRoot
                Component.onDestruction: delete root._tiles[wsId]

                // Lookup del monitor específico de este workspace
                readonly property string monitorName: OverviewState.workspaceMonitors[wsId] || root.currentMonitorName
                readonly property var monObj: HyprlandEvents.getMonitor(monitorName) || (root.targetScreen ? HyprlandEvents.getMonitor(root.targetScreen) : null) || Hyprland.focusedMonitor
                
                readonly property real monScale: (monObj && monObj.scale > 0) ? monObj.scale : 1.0
                readonly property real monW: (monObj?.width ?? 1920) / monScale
                readonly property real monH: (monObj?.height ?? 1080) / monScale
                readonly property real monX: monObj?.x ?? 0
                readonly property real monY: monObj?.y ?? 0
                
                readonly property real scale: monW > 0 ? (root.tileWidth / monW) : 1.0
                
                width: root.tileWidth
                height: monH * scale
                // Elevar la capa del workspace entero si estamos arrastrando
                // una ventana desde aquí, para que flote por encima de los demás.
                z: root.draggingFromWs === wsTileRoot.wsId ? 999 : 0

                // Backplate
                WorkspaceTile {
                    id: backplate
                    anchors.fill: parent
                    wsId: wsTileRoot.wsId
                    gridRef: root
                }

                // Contenedor con clip: las ventanas flotantes que salen de la
                // pantalla se recortan igual que en la pantalla real.
                // Durante un drag, se mantiene recortado MIENTRAS el mouse esté
                // sobre el workspace original. Al salir (para mover a otro WS),
                // el clip se desactiva para que la ventana se vea por encima.
                Item {
                    id: windowsClip
                    anchors.fill: parent
                    // Desclipear solo cuando el thumb entró en OTRO tile (cross-ws intencional).
                    // Si targetWs==-1 (thumb en gap o fuera de todos los tiles), mantener clip.
                    clip: root.draggingAddress === ""
                       || root.draggingTargetWs === wsTileRoot.wsId
                       || (root.draggingFromWs === wsTileRoot.wsId && root.draggingTargetWs === -1)

                    Repeater {
                        model: Hyprland.toplevels?.values ?? []
                        delegate: WindowThumb {
                            id: thumb
                            required property var modelData
                            toplevel: modelData

                            readonly property string addrKey: (modelData?.address ?? "").startsWith("0x") 
                                ? (modelData?.address ?? "") 
                                : "0x" + (modelData?.address ?? "")
                            readonly property var fresh: OverviewState.clientsByAddr[addrKey] ?? null

                            readonly property int thumbWsId: fresh?.workspace?.id
                                                          ?? (modelData?.workspace?.id ?? -1)
                            readonly property bool _isMyTile: thumbWsId === wsTileRoot.wsId

                            readonly property var atArr: fresh?.at ?? [0, 0]
                            readonly property var szArr: fresh?.size ?? [0, 0]

                            readonly property real rawX: (atArr[0] - wsTileRoot.monX) * wsTileRoot.scale
                            readonly property real rawY: (atArr[1] - wsTileRoot.monY) * wsTileRoot.scale
                            readonly property real rawW: Math.max(20, szArr[0] * wsTileRoot.scale)
                            readonly property real rawH: Math.max(15, szArr[1] * wsTileRoot.scale)

                            visible: _isMyTile && fresh && szArr[0] > 0 && szArr[1] > 0
                            inThisTile: _isMyTile

                            // Z-order: Dragging/Resizing = topmost
                            // Floating windows = siempre encima de las tiled (+1000 base)
                            // isFocused = +500 extra para asegurar que la ventana activa le gane a focusHistoryID
                            // focusHistoryID: 0 = más reciente; mayor = atrás.
                            z: (Drag.active || thumb.isResizing) ? 9999 : (
                                (fresh?.floating ? 2000 : 1000) +
                                (thumb.isFocused ? 500 : 0) -
                                (fresh?.focusHistoryID ?? 999)
                            )

                            gridRef: root
                            initX: rawX
                            initY: rawY
                            initW: rawW
                            initH: rawH
                        }
                    }
                }

                // Overlay de borde: se dibuja por encima del windowsClip para 
                // asegurar que el contorno del grid "pise" o "coma" el borde de la ventana
                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    radius: backplate.radius
                    border.color: backplate.border.color
                    border.width: backplate.border.width
                    enabled: false // Ignora clicks para no bloquear el drag-and-drop ni el MouseArea del fondo
                }
            }
        }
    }
}
