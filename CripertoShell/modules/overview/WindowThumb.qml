// WindowThumb.qml — preview live de un toplevel posicionado absoluto en el
// canvas (xOffset+xWithin). Drag.target=self → la ventana sigue al cursor.
// hotSpot dinámico desde mouse.x/y al press para que el cursor quede pegado
// al punto donde se clickeó (estilo end-4).
// Resize: hitbox EXTERNA (outerArea), en el gap entre thumbs. dragArea (interno)
// queda libre para mover/click.

import QtQuick
import QtQuick.Window
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "."
import CripertoShell 1.0

Item {
    id: root

    property var toplevel
    property var gridRef: null
    property string address: (toplevel && toplevel.address) ? toplevel.address : ""
    readonly property string normAddress: OverviewState.normalizeAddr(address)
    property bool inThisTile: true

    property double lastCaptureMs: 0
    readonly property bool _pickerMode: !!(gridRef && gridRef.pickerMode)
    readonly property bool _overviewShown: gridRef ? gridRef.windowVisible : OverviewState.visible
    readonly property bool canCapture: _overviewShown && root.visible && root.inThisTile && thumbBg._validForCapture && root.toplevel !== null
    readonly property bool canRefresh: (_pickerMode ? _overviewShown : OverviewState.visible) && canCapture && capture.captureSource !== null && capture.hasContent && capture.visible && matchesQuery && (!OverviewState.anyWindowInteracting || root.isResizing || root.dragActive)
    readonly property bool isPriorityThumb: dragArea.containsMouse || root.isFocused

    function refreshThumb() {
        if (capture.captureSource && capture.hasContent && !capture.live) {
            capture.captureFrame()
        }
    }

    // Posición/tamaño objetivo (set por WorkspaceGrid)
    property real initX: 0
    property real initY: 0
    property real initW: 100
    property real initH: 80

    property bool isResizing: false
    readonly property bool dragActive: dragArea.drag.active
    onDragActiveChanged: {
        if (dragActive) {
            OverviewState.interactingAddress = root.address
        } else if (!isResizing && OverviewState.interactingAddress === root.address) {
            OverviewState.interactingAddress = ""
        }
    }

    readonly property bool resizeAllowed: {
        if (root._pickerMode) return false
        if (!OverviewState.resizeEnabled) return false
        var wsId = (freshInfo && freshInfo.workspace) ? freshInfo.workspace.id : ((toplevel && toplevel.workspace) ? toplevel.workspace.id : -1)
        if (wsId < 0) return false
        if (gridRef) return gridRef.tiledCountForWs(wsId) <= 4
        return false
    }

    // Estado de resize (compartido por outerArea)
    property string _resizeEdge: ""
    property real _startGX: 0
    property real _startGY: 0
    property real _startX: 0
    property real _startY: 0
    property real _startW: 0
    property real _startH: 0
    // Cuánto extiende la hitbox externa hacia afuera del thumb.
    readonly property int _hitOut: 5

    x: initX
    y: initY
    width:  initW
    height: initH

    Behavior on x      { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (!dragArea.drag.active && !root.isResizing); NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    Behavior on y      { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (!dragArea.drag.active && !root.isResizing); NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    Behavior on width  { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (!dragArea.drag.active && !root.isResizing); NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (!dragArea.drag.active && !root.isResizing); NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    readonly property var ipc: (toplevel && toplevel.lastIpcObject) ? toplevel.lastIpcObject : ({})
    readonly property var freshInfo: normAddress ? (OverviewState.clientsByAddr[normAddress] || null) : null

    readonly property string windowClass: {
        var cls = (freshInfo && freshInfo["class"] !== undefined) ? freshInfo["class"].toString() : ((ipc && ipc["class"] !== undefined) ? ipc["class"].toString() : "")
        var ttl = (toplevel && toplevel.title) ? toplevel.title.toString() : ""
        if (OverviewState.virtualDesktopMap[ttl]) return ttl
        if (OverviewState.virtualDesktopMap[cls]) return cls
        return cls
    }

    readonly property bool matchesQuery: {
        if (root._pickerMode) return true
        var title = (toplevel && toplevel.title) ? toplevel.title : ""
        var base = OverviewState.windowSearchText(root.windowClass, title)
        return OverviewState.matchTokens(base, OverviewState.searchQuery)
    }

    opacity: matchesQuery ? 1.0 : 0.25
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
         NumberAnimation { duration: 150 } }

    Drag.active: dragArea.drag.active
    Drag.keys: ["overview-window"]
    Drag.supportedActions: Qt.MoveAction

    // Resize helpers — invocados por outerArea
    function _startResize(edge, gx, gy) {
        _resizeEdge = edge
        isResizing = true
        OverviewState.interactingAddress = root.address
        _startGX = gx
        _startGY = gy
        _startX = x
        _startY = y
        _startW = width
        _startH = height
    }

    function _updateResize(gx, gy) {
        if (!isResizing) return
        var dx = gx - _startGX
        var dy = gy - _startGY
        var e = _resizeEdge
        var nx = _startX, ny = _startY, nw = _startW, nh = _startH
        if (e.indexOf("r") !== -1) nw = Math.max(20, _startW + dx)
        if (e.indexOf("l") !== -1) { nx = _startX + dx; nw = Math.max(20, _startW - dx) }
        if (e.indexOf("b") !== -1) nh = Math.max(15, _startH + dy)
        if (e.indexOf("t") !== -1) { ny = _startY + dy; nh = Math.max(15, _startH - dy) }
        x = nx
        y = ny
        width = nw
        height = nh
    }

    // Encuentra la ventana adyacente (por edge-sharing) en el mismo workspace,
    // restringido al eje del resize. Para tiled dwindle, esta es la sibling
    // del split. Hyprland calcula la dirección del resize desde la ventana
    // focuseada, por eso necesitamos saber cuál de las 2 está más cerca de (0,0).
    //   dW ≠ 0 → busca solo siblings a izq/der (split vertical, ajusta ancho)
    //   dH ≠ 0 → busca solo siblings arriba/abajo (split horizontal, ajusta alto)
    function _findResizeSibling(targetKey, dW, dH) {
        if (dW === 0 && dH === 0) return null
        var clients = OverviewState.clientsByAddr || {}
        var target = clients[targetKey]
        if (!target || !target.at || !target.size) return null
        var tx = target.at[0], ty = target.at[1]
        var tw = target.size[0], th = target.size[1]
        var twsId = target.workspace ? target.workspace.id : -1
        var best = null
        var bestOverlap = 0
        var tol = 30
        var searchH = (dW !== 0)
        var searchV = (dH !== 0)
        for (var addr in clients) {
            if (addr === targetKey) continue
            var c = clients[addr]
            if (!c || !c.at || !c.size) continue
            if (c.floating) continue
            if (!c.workspace || c.workspace.id !== twsId) continue
            var cx = c.at[0], cy = c.at[1]
            var cw = c.size[0], ch = c.size[1]
            var overlap = 0
            if (searchH && (Math.abs(cx - (tx + tw)) <= tol || Math.abs((cx + cw) - tx) <= tol)) {
                var v = Math.min(ty + th, cy + ch) - Math.max(ty, cy)
                if (v > overlap) overlap = v
            }
            if (searchV && (Math.abs(cy - (ty + th)) <= tol || Math.abs((cy + ch) - ty) <= tol)) {
                var h = Math.min(tx + tw, cx + cw) - Math.max(tx, cx)
                if (h > overlap) overlap = h
            }
            if (overlap > bestOverlap) {
                bestOverlap = overlap
                best = c
            }
        }
        return best
    }

    function _endResize() {
        var wasResizing = isResizing
        // Reset SIEMPRE primero — aunque isResizing esté false por estado raro,
        // garantiza que _resizeEdge no quede colgado para el próximo press.
        isResizing = false
        _resizeEdge = ""
        if (OverviewState.interactingAddress === root.address) {
            OverviewState.interactingAddress = ""
        }
        if (!wasResizing) return
        var changed = Math.abs(width - _startW) > 1
                   || Math.abs(height - _startH) > 1
                   || Math.abs(x - _startX) > 1
                   || Math.abs(y - _startY) > 1
        var a = root.normAddress
        var wsId = (freshInfo && freshInfo.workspace) ? freshInfo.workspace.id : ((toplevel && toplevel.workspace) ? toplevel.workspace.id : -1)
        var tile = gridRef ? gridRef.getTile(wsId) : null
        var isFloat = !!(freshInfo && freshInfo.floating)
        if (changed && tile && a) {
            if (isFloat) {
                // Flotante: resize + move absolutos, ambos con window= filter
                // (move sí acepta window aunque la wiki lo omite — confirmado
                // en ConfigActions.hpp). Sin focus-first, sin cursor warp.
                var realW = Math.max(100, Math.round(width / tile.scale))
                var realH = Math.max(80, Math.round(height / tile.scale))
                var realX = Math.round(x / tile.scale + tile.monX)
                var realY = Math.round(y / tile.scale + tile.monY)
                Hyprland.dispatch("hl.dsp.window.resize({x=" + realW + ",y=" + realH + ",window=\"address:" + a + "\"})")
                Hyprland.dispatch("hl.dsp.window.move({x=" + realX + ",y=" + realY + ",window=\"address:" + a + "\"})")
            } else {
                // Tiled: delta resize. Hyprland calcula la dirección del split
                // desde la posición de la ventana focuseada en el árbol dwindle.
                // De las 2 ventanas en el split (target + sibling), la más
                // cercana a (0,0) — la "primera" en el árbol — da dirección
                // consistente. Focuseamos esa, resize, restauramos foco.
                var dW = Math.round((width - _startW) / tile.scale)
                var dH = Math.round((height - _startH) / tile.scale)
                if (dW !== 0 || dH !== 0) {
                    var sibling = _findResizeSibling(a, dW, dH)
                    var tInfo = freshInfo
                    var tDist = (tInfo && tInfo.at) ? ((tInfo.at[0] | 0) + (tInfo.at[1] | 0)) : 0
                    var sDist = (sibling && sibling.at) ? ((sibling.at[0] | 0) + (sibling.at[1] | 0)) : Infinity
                    var siblingIsCloser = (sDist < tDist)
                    var closer = siblingIsCloser ? sibling : tInfo
                    var closerAddr = OverviewState.normalizeAddr(closer ? closer.address : a)

                    var sendDW = siblingIsCloser ? -dW : dW
                    var sendDH = siblingIsCloser ? -dH : dH

                    var origFocused = OverviewState.normalizeAddr(HyprlandEvents.activeWindowAddress || "")

                    if (closerAddr === origFocused) {
                        Hyprland.dispatch(
                            'hl.dsp.window.resize({x=' + sendDW + ',y=' + sendDH +
                            ',relative=true})'
                        )
                    } else if (closerAddr) {
                        var swapCmds = [
                            "hyprctl dispatch \"hl.dsp.focus({window=\\\"address:" + closerAddr + "\\\"})\"",
                            "hyprctl dispatch \"hl.dsp.window.resize({x=" + sendDW + ",y=" + sendDH + ",relative=true})\""
                        ]
                        if (origFocused) {
                            swapCmds.push("hyprctl dispatch \"hl.dsp.focus({window=\\\"address:" + origFocused + "\\\"})\"")
                        }
                        OverviewState.exclusiveFocus = false
                        root._execHyprBatch(swapCmds, true)
                    }
                }
            }
        }
        x      = Qt.binding(() => initX)
        y      = Qt.binding(() => initY)
        width  = Qt.binding(() => initW)
        height = Qt.binding(() => initH)
    }

    function _resetInteraction() {
        tooltipTimer.stop()
        tiledReorderTimer.stop()
        yieldFocusTimer.stop()
        toggleSplitTimer.stop()
        crossWsMoveTimer.stop()
        if (isResizing || _resizeEdge !== "") {
            isResizing = false
            _resizeEdge = ""
        }
        x      = Qt.binding(() => initX)
        y      = Qt.binding(() => initY)
        width  = Qt.binding(() => initW)
        height = Qt.binding(() => initH)
        if (OverviewState.interactingAddress === root.address) {
            OverviewState.interactingAddress = ""
        }
    }

    Connections {
        target: OverviewState
        function onVisibleChanged() {
            if (!OverviewState.visible) root._resetInteraction()
        }
    }

    Component.onDestruction: {
        tooltipTimer.stop()
        tiledReorderTimer.stop()
        yieldFocusTimer.stop()
        toggleSplitTimer.stop()
        crossWsMoveTimer.stop()
        if (OverviewState.interactingAddress === root.address) {
            OverviewState.interactingAddress = ""
        }
    }

    function _execHyprBatch(cmds, preserveCursor) {
        var batch = []
        if (preserveCursor) {
            batch.push("pos=$(hyprctl cursorpos)")
            batch.push("cx=$(echo \"$pos\" | cut -d, -f1 | tr -d ' ')")
            batch.push("cy=$(echo \"$pos\" | cut -d, -f2 | tr -d ' ')")
        }
        for (var i = 0; i < cmds.length; i++) {
            batch.push(cmds[i])
        }
        if (preserveCursor) {
            batch.push("hyprctl dispatch \"hl.dsp.cursor.move({x=$cx,y=$cy})\"")
        }
        Quickshell.execDetached(["bash", "-c", batch.join("; ")])
        OverviewState.scheduleRestoreFocus(150)
    }

    Timer {
        id: tiledReorderTimer
        property string targetAddr: ""
        property string direction: ""
        property string direction2: ""
        interval: 50
        repeat: false
        onTriggered: {
            if (!targetAddr) return
            var cmds = [
                "hyprctl dispatch \"hl.dsp.focus({window=\\\"address:" + targetAddr + "\\\"})\"",
                "hyprctl dispatch \"hl.dsp.window.move({direction=\\\"" + direction + "\\\"})\""
            ]
            if (direction2 !== "") {
                cmds.push("hyprctl dispatch \"hl.dsp.window.move({direction=\\\"" + direction2 + "\\\"})\"")
            }
            root._execHyprBatch(cmds, true)
        }
    }

    // Custom payload accesible desde DropArea via drop.source
    property string windowAddress: root.address
    property int sourceWsId: {
        if (root.freshInfo && root.freshInfo.workspace && root.freshInfo.workspace.id !== undefined) {
            return root.freshInfo.workspace.id
        }
        if (root.ipc && root.ipc.workspace && root.ipc.workspace.id !== undefined) {
            return root.ipc.workspace.id
        }
        if (root.toplevel && root.toplevel.workspace && root.toplevel.workspace.id !== undefined) {
            return root.toplevel.workspace.id
        }
        return -1
    }

    Timer {
        id: yieldFocusTimer
        property string targetAddr: ""
        interval: 50
        repeat: false
        onTriggered: {
            if (!targetAddr) return
            // Shift+click: focus sin cerrar overview → restaurar cursor para
            // que no se warpee a la ventana focuseada (queda flotando en overview).
            root._execHyprBatch([
                "hyprctl dispatch \"hl.dsp.focus({window=\\\"address:" + targetAddr + "\\\"})\""
            ], true)
        }
    }

    Timer {
        id: toggleSplitTimer
        property string targetAddr: ""
        interval: 50
        repeat: false
        onTriggered: {
            if (!targetAddr) return
            root._execHyprBatch([
                "hyprctl dispatch \"hl.dsp.focus({window=\\\"address:" + targetAddr + "\\\"})\"",
                "hyprctl dispatch \"hl.dsp.layout(\\\"togglesplit\\\")\""
            ], true)
        }
    }

    Timer {
        id: crossWsMoveTimer
        property string targetAddr: ""
        property int targetWorkspace: -1  // -1 = solo reposición (mismo ws floating)
        property bool doFloat: false      // true = reposicionar flotante después del move
        property int floatX: 0
        property int floatY: 0
        property bool skipFocus: false
        property bool keepOpen: false     // true = mantener overview abierto + restaurar cursor
        interval: 50
        repeat: false
        onTriggered: {
            if (!targetAddr) return
            var cmds = []
            if (!skipFocus)
                cmds.push("hyprctl dispatch \"hl.dsp.focus({window=\\\"address:" + targetAddr + "\\\"})\"")
            if (targetWorkspace >= 0)
                cmds.push("hyprctl dispatch \"hl.dsp.window.move({workspace=" + targetWorkspace + "})\"")
            if (doFloat)
                cmds.push("hyprctl dispatch \"hl.dsp.window.move({x=" + floatX + ",y=" + floatY + "})\"")
            if (cmds.length > 0) root._execHyprBatch(cmds, keepOpen)
        }
    }

    // Es la ventana actualmente focuseada en Hyprland?
    readonly property bool isFocused: HyprlandEvents.activeWindowAddress !== "" && HyprlandEvents.activeWindowAddress === root.normAddress

    // Highlight Alt+Tab: la ventana apuntada por el cycle. Comparación contra
    // address normalizada con "0x" prefix.
    readonly property bool isTabSelected: TabCycle.active && TabCycle.address === root.normAddress

    // Capa exterior: borde estilo Hyprland (gradient si activo, plano si inactivo)
    Rectangle {
        id: borderLayer
        anchors.fill: parent
        radius: HyprlandConfig.rounding <= 0
            ? 0
            : Math.min(9, Math.max(2, Math.round(HyprlandConfig.rounding * 0.3)))

        readonly property bool useActive: root.isFocused || dragArea.drag.active || root.isResizing
        readonly property bool useTabSelected: root.isTabSelected

        // Tab-selected tiene prioridad visual: borde sólido accent para
        // diferenciar del focuseado real (gradient color1→color2).
        color: useTabSelected ? Theme.accent
             : useActive       ? "transparent"
             :                   Theme.background
        gradient: useTabSelected ? null : (useActive ? activeGrad : null)

        Gradient {
            id: activeGrad
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: Theme.color1 }
            GradientStop { position: 1.0; color: Theme.color2 }
        }

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
             ColorAnimation { duration: 150 } }
    }

    // Capa interior: contenido del thumb (preview + logo)
    Rectangle {
        id: thumbBg
        anchors.fill: parent
        anchors.margins: Math.min(6, Math.max(2, HyprlandConfig.borderSize))
        radius: Math.max(0, borderLayer.radius - anchors.margins)
        color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.35)
        clip: true

        readonly property real _dpr: (Screen.devicePixelRatio > 0)
            ? Screen.devicePixelRatio
            : 1.0

        // Tamaño válido del surface — gate de captura para no romper buffers SHM
        // cuando hyprctl reporta size <= 0 (dwindle con muchas divisiones) o
        // el item del thumb tiene dimensiones inválidas.
        readonly property bool _validForCapture: {
            if (width < 4 || height < 4) return false
            // Primary: hyprctl clients data
            var sz = root.freshInfo ? root.freshInfo.size : null
            if (sz && sz.length >= 2) {
                if (sz[0] <= 0 || sz[1] <= 0) return false
            } else {
                // Fallback: toplevel's own IPC object
                var ipcSz = root.ipc ? root.ipc.size : null
                if (ipcSz && ipcSz.length >= 2) {
                    if (ipcSz[0] <= 0 || ipcSz[1] <= 0) return false
                }
            }
            return true
        }

        readonly property bool validForCapture: _validForCapture

        // Preview a máx. 5 FPS (live: false) con blur smooth (estilo end-4)
        ScreencopyView {
            id: capture
            anchors.fill: parent
            constraintSize: Qt.size(
                Math.max(1, Math.round(root.initW * thumbBg._dpr)),
                Math.max(1, Math.round(root.initH * thumbBg._dpr))
            )
            captureSource: (root.canCapture && root.toplevel && root.toplevel.wayland) ? root.toplevel.wayland : null
            live: false
            paintCursor: false
            smooth: true

            onCaptureSourceChanged: {
                root.lastCaptureMs = (captureSource !== null) ? Date.now() : 0
            }
            onHasContentChanged: {
                if (hasContent) root.lastCaptureMs = Date.now()
            }

            readonly property bool _blurActive: root._overviewShown && root.visible && root.inThisTile && capture.hasContent && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive && OverviewState.blurStrength > 0
            layer.enabled: _blurActive
            layer.smooth: true
            layer.effect: MultiEffect {
                blurEnabled: capture._blurActive
                blurMax: HyprlandConfig.quickshellBlurMax
                blur: OverviewState.blurStrength
                blurMultiplier: 1.2
            }
        }

        // Logo de la app centrado encima del preview
        AppIcon {
            id: logo
            anchors.centerIn: parent
            readonly property real iconSize:
                Math.min(parent.width, parent.height) * 0.45
            width:  Math.max(20, Math.min(96, iconSize))
            height: width
            renderScale: 1.0
            appClass: root.windowClass
            visible: root.visible && root.inThisTile && width >= 20
        }
    }

    // Hitbox EXTERNA para resize — se extiende _hitOut px afuera del thumb,
    // ocupando el espacio del gap entre ventanas. No solapa con dragArea
    // (que cubre solo la zona visible del thumb).
    MouseArea {
        id: outerArea
        x: -root._hitOut
        y: -root._hitOut
        width: root.width + 2 * root._hitOut
        height: root.height + 2 * root._hitOut
        z: -1  // dragArea (z default = 0) gana en la zona interior
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton

        function edgeAt(mx, my) {
            var hi = root._hitOut
            var w = width, h = height
            // Si está dentro del thumb (no en el frame exterior), no resize.
            if (mx >= hi && mx < w - hi && my >= hi && my < h - hi) return ""
            var lZ = mx < hi
            var rZ = mx >= w - hi
            var tZ = my < hi
            var bZ = my >= h - hi
            if (tZ && lZ) return "tl"
            if (tZ && rZ) return "tr"
            if (bZ && lZ) return "bl"
            if (bZ && rZ) return "br"
            if (tZ) return "t"
            if (bZ) return "b"
            if (lZ) return "l"
            if (rZ) return "r"
            return ""
        }

        cursorShape: {
            if (!root.resizeAllowed) return Qt.ArrowCursor
            if (root.isResizing) {
                var er = root._resizeEdge
                if (er === "tl" || er === "br") return Qt.SizeFDiagCursor
                if (er === "tr" || er === "bl") return Qt.SizeBDiagCursor
                if (er === "t"  || er === "b")  return Qt.SizeVerCursor
                if (er === "l"  || er === "r")  return Qt.SizeHorCursor
            }
            if (!containsMouse) return Qt.ArrowCursor
            var e = edgeAt(mouseX, mouseY)
            if (e === "tl" || e === "br") return Qt.SizeFDiagCursor
            if (e === "tr" || e === "bl") return Qt.SizeBDiagCursor
            if (e === "t"  || e === "b")  return Qt.SizeVerCursor
            if (e === "l"  || e === "r")  return Qt.SizeHorCursor
            return Qt.ArrowCursor
        }

        onPressed: (mouse) => {
            if (!root.resizeAllowed) { mouse.accepted = false; return }
            var edge = edgeAt(mouse.x, mouse.y)
            if (edge === "") {
                mouse.accepted = false  // propagar a items debajo
                return
            }
            // Defensivo: si quedó estado del press anterior (release perdido,
            // re-render del Repeater, etc.), limpiarlo antes de arrancar.
            root.isResizing = false
            root._resizeEdge = ""
            var g = mapToGlobal(mouse.x, mouse.y)
            root._startResize(edge, g.x, g.y)
        }

        onPositionChanged: (mouse) => {
            if (!root.isResizing) return
            var g = mapToGlobal(mouse.x, mouse.y)
            root._updateResize(g.x, g.y)
        }

        onReleased: (mouse) => {
            // Llamar siempre — _endResize hace reset defensivo del state aunque
            // isResizing esté false (cubre paths donde isResizing se perdió).
            root._endResize()
        }

        onCanceled: {
            // Si el grab se pierde (ej. ventana destruida, focus change), resetear.
            root._resetInteraction()
        }
    }

    // Tooltip
    readonly property string tooltipContent: {
        var topTtl = (root.toplevel && root.toplevel.title) ? root.toplevel.title : ""
        var vInfo = OverviewState.virtualDesktopMap[topTtl] || OverviewState.virtualDesktopMap[root.windowClass]
        if (vInfo) {
            var vApp = AppService.appById(vInfo.desktopId)
            return vApp ? vApp.name : I18n.t(vInfo.fallbackKey, vInfo.fallbackName)
        }
        return topTtl || root.windowClass
    }

    Timer {
        id: tooltipTimer
        interval: 500
        repeat: false
        onTriggered: {
            var wpos = dragArea.mapToItem(null, dragArea.mouseX, dragArea.mouseY)
            OverviewState.showTooltip(root.tooltipContent, wpos.x, wpos.y)
        }
    }

    Connections {
        target: dragArea
        function onContainsMouseChanged() {
            if (dragArea.containsMouse) {
                if (OverviewState.tooltipVisible) {
                    // Tooltip ya visible en otro thumb: actualizar directo, sin delay
                    var wpos = dragArea.mapToItem(null, dragArea.mouseX, dragArea.mouseY)
                    OverviewState.showTooltip(root.tooltipContent, wpos.x, wpos.y)
                } else {
                    tooltipTimer.restart()
                }
            } else {
                tooltipTimer.stop()
                OverviewState.hideTooltip()
            }
        }
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root._pickerMode ? Qt.PointingHandCursor : (drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
        acceptedButtons: root._pickerMode ? Qt.LeftButton : (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton)
        drag.target: root._pickerMode ? null : parent
        drag.threshold: 4

        onPositionChanged: (mouse) => {
            if (OverviewState.tooltipVisible) {
                var wpos = mapToItem(null, mouse.x, mouse.y)
                OverviewState.updateTooltipPos(wpos.x, wpos.y)
            }
        }

        onPressed: (mouse) => {
            tooltipTimer.stop()
            OverviewState.showTooltip("", 0, 0)  // hide inmediato sin delay
            if (root.gridRef) {
                var srcWs = root.sourceWsId >= 0
                    ? root.sourceWsId
                    : ((root.toplevel && root.toplevel.workspace) ? root.toplevel.workspace.id : -1)
                root.gridRef.draggingFromWs = srcWs
                root.gridRef.draggingAddress = root.address
                // Default target = source. DropArea.onEntered no dispara si el drag
                // arranca ya dentro del área (caso same-ws reorder), por eso queda en -1.
                root.gridRef.draggingTargetWs = srcWs
            }
            // hotSpot dinámico — cursor queda pegado al punto donde clickeó
            root.Drag.hotSpot.x = mouse.x
            root.Drag.hotSpot.y = mouse.y
        }

        onReleased: (mouse) => {
            var grid = root.gridRef
            var targetWs = grid ? grid.draggingTargetWs : -1
            var fromWs = grid ? grid.draggingFromWs : -1
            var a = root.normAddress

            if (drag.active && grid && a) {
                var fresh = grid.freshClient(a)
                var isFloating = !!(fresh && fresh.floating)

                var fromTile = grid.getTile(fromWs)
                if (!fromTile) {
                    root.x = Qt.binding(() => root.initX)
                    root.y = Qt.binding(() => root.initY)
                    grid.resetDragging()
                    return
                }

                // Coords del thumb relativas al tile de origen → coords del monitor real.
                var monPxX = Math.round(root.x / fromTile.scale + fromTile.monX)
                var monPxY = Math.round(root.y / fromTile.scale + fromTile.monY)

                // Tiled cross-ws: usa DropArea (targetWs). Floating ignora DropArea —
                // calcula workspace destino desde posición geométrica del thumb en el canvas.
                // Así el thumb puede salir del tile (coords negativas) sin disparar cross-ws.
                var isCrossWs = !isFloating && targetWs !== -1 && targetWs !== fromWs

                if (isFloating) {
                    var fdx = root.x - root.initX
                    var fdy = root.y - root.initY
                    if (Math.abs(fdx) > 4 || Math.abs(fdy) > 4) {
                        var thumbCX = root.x + root.width  / 2
                        var thumbCY = root.y + root.height / 2
                        // Cross-ws solo si el centro está ≥50% del tileWidth adentro del tile adyacente.
                        // Así drags grandes off-screen no disparan cross-ws accidentalmente.
                        var deepThresh = fromTile.width * 0.5
                        var crossIntent = targetWs !== -1 && targetWs !== fromWs
                                       && (thumbCX < -deepThresh || thumbCX > fromTile.width + deepThresh
                                        || thumbCY < -deepThresh || thumbCY > fromTile.height + deepThresh)

                        if (crossIntent) {
                            var shiftHeldF = (mouse.modifiers & Qt.ShiftModifier) !== 0
                            var keepOpenF = OverviewState.dragFollowsWindowByDefault ? shiftHeldF : !shiftHeldF
                            OverviewState.exclusiveFocus = false
                            crossWsMoveTimer.targetAddr      = a
                            crossWsMoveTimer.targetWorkspace = targetWs
                            crossWsMoveTimer.doFloat         = false
                            crossWsMoveTimer.skipFocus       = root.isFocused
                            crossWsMoveTimer.keepOpen        = keepOpenF
                            crossWsMoveTimer.restart()
                            if (!keepOpenF) OverviewState.close()
                        } else {
                            // Same-ws: reposicionar (coords negativas = off-screen válido)
                            OverviewState.exclusiveFocus = false
                            crossWsMoveTimer.targetAddr      = a
                            crossWsMoveTimer.targetWorkspace = -1
                            crossWsMoveTimer.doFloat         = true
                            crossWsMoveTimer.floatX          = monPxX
                            crossWsMoveTimer.floatY          = monPxY
                            crossWsMoveTimer.skipFocus       = root.isFocused
                            crossWsMoveTimer.keepOpen        = true
                            crossWsMoveTimer.restart()
                        }
                    }
                } else if (isCrossWs) {
                    var shiftHeld = (mouse.modifiers & Qt.ShiftModifier) !== 0
                    var keepOpen = OverviewState.dragFollowsWindowByDefault ? shiftHeld : !shiftHeld
                    OverviewState.exclusiveFocus = false
                    crossWsMoveTimer.targetAddr      = a
                    crossWsMoveTimer.targetWorkspace = targetWs
                    crossWsMoveTimer.doFloat         = false
                    crossWsMoveTimer.skipFocus       = root.isFocused
                    crossWsMoveTimer.keepOpen        = keepOpen
                    crossWsMoveTimer.restart()
                    if (!keepOpen) OverviewState.close()
                } else if (targetWs !== -1) {
                    // Mismo workspace + tiled: movewindow direction (reorganiza dwindle).
                    var dx = root.x - root.initX
                    var dy = root.y - root.initY
                    var doX = Math.abs(dx) > 8
                    var doY = Math.abs(dy) > 8
                    if (doX || doY) {
                        var dirX = dx > 0 ? "r" : "l"
                        var dirY = dy > 0 ? "d" : "u"
                        OverviewState.exclusiveFocus = false
                        tiledReorderTimer.targetAddr = a
                        tiledReorderTimer.direction  = doX ? dirX : dirY
                        tiledReorderTimer.direction2 = (doX && doY) ? dirY : ""
                        tiledReorderTimer.restart()
                    }
                }
            }
            // Snap-back animado a init (refresh de hyprctl actualizará initX/Y)
            root.x = Qt.binding(() => root.initX)
            root.y = Qt.binding(() => root.initY)

            if (grid) {
                grid.resetDragging()
            }
        }

        onClicked: (event) => {
            if (root._pickerMode) {
                if (gridRef) {
                    var ws = (freshInfo && freshInfo.workspace) ? freshInfo.workspace.id : ((toplevel && toplevel.workspace) ? toplevel.workspace.id : -1)
                    if (ws >= 0) gridRef.workspaceSelected(ws)
                }
                event.accepted = true
                return
            }
            if (drag.active) return
            var addr = root.normAddress
            if (!addr) return
            if (event.button === Qt.MiddleButton) {
                Hyprland.dispatch("hl.dsp.window.close({window=\"address:" + addr + "\"})")
                event.accepted = true
                return
            }
            if (event.button === Qt.RightButton) {
                OverviewState.exclusiveFocus = false
                toggleSplitTimer.targetAddr = addr
                toggleSplitTimer.restart()
                event.accepted = true
                return
            }

            var shiftHeld = (event.modifiers & Qt.ShiftModifier) !== 0
            if (shiftHeld) {
                OverviewState.exclusiveFocus = false
                yieldFocusTimer.targetAddr = addr
                yieldFocusTimer.restart()
            } else {
                Hyprland.dispatch("hl.dsp.focus({window=\"address:" + addr + "\"})")
                OverviewState.close()
            }
        }
    }
}
