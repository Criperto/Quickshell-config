// OverviewState.qml — singleton del overview de workspaces.
//
// Lee ~/.config/quickshell/config/overview.conf vía ConfigIO.parseIni.
// Schema declarativo abajo es la fuente única de tipos/defaults/comentarios
// (consumido por ConfigRegistry para la Config App).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import quickshell 1.0

Singleton {
    id: root

    // ── Estado runtime ───────────────────────────────────────────────────
    property bool visible: false
    property bool exclusiveFocus: true
    property string searchQuery: ""
    property string interactingAddress: ""
    readonly property bool anyWindowInteracting: interactingAddress !== "" || isDragging

    // ── Estado de arrastre global (Cross-Monitor / Free Drag) ────────────
    property string draggingAddress: ""
    property var    draggingToplevel: null
    property string draggingAppClass: ""
    property int    draggingSourceWs: -1
    property string draggingSourceMon: ""
    property int    draggingTargetWs: -1
    property string draggingTargetMon: ""
    property real   dragGlobalX: 0
    property real   dragGlobalY: 0
    readonly property bool isDragging: draggingAddress !== ""

    function startDrag(addr, toplevel, appClass, sourceWs, sourceMon, gx, gy) {
        draggingAddress = addr || ""
        draggingToplevel = toplevel || null
        draggingAppClass = appClass || ""
        draggingSourceWs = sourceWs !== undefined ? sourceWs : -1
        draggingSourceMon = sourceMon || ""
        draggingTargetWs = sourceWs !== undefined ? sourceWs : -1
        draggingTargetMon = sourceMon || ""
        dragGlobalX = gx || 0
        dragGlobalY = gy || 0
    }

    function updateDragPos(gx, gy) {
        if (!isDragging) return
        dragGlobalX = gx
        dragGlobalY = gy
        var mon = getMonitorAt(gx, gy)
        if (mon && mon.name) {
            draggingTargetMon = mon.name
        }
    }

    function resetDragState() {
        draggingAddress = ""
        draggingToplevel = null
        draggingAppClass = ""
        draggingSourceWs = -1
        draggingSourceMon = ""
        draggingTargetWs = -1
        draggingTargetMon = ""
        dragGlobalX = 0
        dragGlobalY = 0
    }

    function finishDrop(shiftHeld) {
        if (!isDragging) return

        var a = draggingAddress
        if (a && !a.startsWith("0x")) a = "0x" + a

        var targetWs = draggingTargetWs
        var fromWs = draggingSourceWs
        var gx = dragGlobalX
        var gy = dragGlobalY
        var dropMon = getMonitorAt(gx, gy)
        var fresh = clientsByAddr[a] ?? null
        var isFloating = !!fresh?.floating

        var keepOpen = dragFollowsWindowByDefault ? !!shiftHeld : !shiftHeld

        exclusiveFocus = false

        if (targetWs !== -1 && targetWs !== fromWs) {
            // Caso 1: Soltado en un workspace específico (distinto al de origen)
            var cmds = [
                "hyprctl dispatch \"hl.dsp.window.move({workspace=" + targetWs + ",window=\\\"address:" + a + "\\\"})\""
            ]
            if (!keepOpen) {
                cmds.push("hyprctl dispatch \"hl.dsp.focus({window=\\\"address:" + a + "\\\"})\"")
            }
            Quickshell.execDetached(["bash", "-c", cmds.join("; ")])
            if (!keepOpen) close()
        } else if (targetWs === -1) {
            // Caso 2: Soltado en el escritorio libre de cualquier monitor
            var destWs = dropMon?.activeWorkspace?.id ?? Hyprland.focusedWorkspace?.id ?? 1
            var cmds2 = []
            if (destWs !== fromWs) {
                cmds2.push("hyprctl dispatch \"hl.dsp.window.move({workspace=" + destWs + ",window=\\\"address:" + a + "\\\"})\"")
            }
            if (isFloating) {
                var winW = fresh?.size?.[0] ?? 400
                var winH = fresh?.size?.[1] ?? 300
                var flX = Math.round(gx - winW / 2)
                var flY = Math.round(gy - winH / 2)
                cmds2.push("hyprctl dispatch \"hl.dsp.window.move({x=" + flX + ",y=" + flY + ",window=\\\"address:" + a + "\\\"})\"")
            }
            if (!keepOpen) {
                cmds2.push("hyprctl dispatch \"hl.dsp.focus({window=\\\"address:" + a + "\\\"})\"")
            }
            if (cmds2.length > 0) {
                Quickshell.execDetached(["bash", "-c", cmds2.join("; ")])
            }
            if (!keepOpen) close()
        }

        resetDragState()
    }

    function getMonitorAt(gx, gy) {
        var mons = Hyprland.monitors?.values ?? []
        for (var i = 0; i < mons.length; i++) {
            var m = mons[i]
            if (!m) continue
            var s = (m.scale > 0) ? m.scale : 1.0
            var mw = m.width / s
            var mh = m.height / s
            if (gx >= m.x && gx < (m.x + mw) && gy >= m.y && gy < (m.y + mh)) {
                return m
            }
        }
        return (mons.length > 0 ? mons[0] : null)
    }

    // Tooltip global (renderizado en PanelWindow, fuera del Flickable)
    property string tooltipText: ""
    property real tooltipX: 0
    property real tooltipY: 0
    readonly property bool tooltipVisible: tooltipText !== ""

    function showTooltip(text, x, y) {
        _tooltipHideTimer.stop()
        tooltipText = text
        tooltipX = x
        tooltipY = y
    }
    function hideTooltip() { _tooltipHideTimer.restart() }
    function updateTooltipPos(x, y) { tooltipX = x; tooltipY = y }

    Timer {
        id: _tooltipHideTimer
        interval: 120
        repeat: false
        onTriggered: root.tooltipText = ""
    }

    // ── Schema declarativo (config persistente) ──────────────────────────
    readonly property var schema: [
        { key: "gridCols",     type: "int",  min: 1, max: 10, default: 5,
          label: I18n.t("overview.grid_cols"),
          comment: I18n.t("overview.grid_cols_comment") },
        { key: "blurStrength", type: "real", min: 0, max: 1, step: 0.05, default: 0.45,
          label: I18n.t("overview.blur_strength"),
          comment: I18n.t("overview.blur_strength_comment") },
        { key: "dragFollowsWindowByDefault", type: "bool", default: true,
          label: I18n.t("overview.drag_follows"),
          comment: I18n.t("overview.drag_follows_comment") },
        { key: "resizeEnabled", type: "bool", default: false,
          label: I18n.t("overview.resize_enabled"),
          comment: I18n.t("overview.resize_enabled_comment") },
        { key: "tabCycleOrder", type: "enum", values: ["xy","yx","mru"], default: "yx",
          label: I18n.t("overview.tab_order"),
          comment: I18n.t("overview.tab_order_comment") },
        { key: "tabCycleReverse", type: "bool", default: false,
          label: I18n.t("overview.tab_reverse"),
          comment: I18n.t("overview.tab_reverse_comment") },
        { key: "searchAutoFocusInTabCycle", type: "bool", default: false,
          label: I18n.t("overview.search_autofocus"),
          comment: I18n.t("overview.search_autofocus_comment") },
        { key: "tabCycleRestoreCursor", type: "bool", default: false,
          label: I18n.t("overview.restore_cursor"),
          comment: I18n.t("overview.restore_cursor_comment") },
        { header: I18n.t("overview.header_appearance"),
          key: "bgOpacity", type: "real", min: 0.0, max: 1.0, default: 0.78,
          label: I18n.t("overview.bg_opacity") },
    ]

    // ── Properties tunables (consumers bindean acá) ──────────────────────
    property int gridCols: 5
    property real blurStrength: 0.45
    property bool dragFollowsWindowByDefault: true
    property bool resizeEnabled: false
    property string tabCycleOrder: "xy"
    property bool tabCycleReverse: false
    property bool searchAutoFocusInTabCycle: false
    property bool tabCycleRestoreCursor: false
    property real bgOpacity: 0.78

    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : bgOpacity

    // ── Cache hyprctl (runtime) ──────────────────────────────────────────
    property var clientsByAddr: ({})

    // ── Cache hyprctl workspacerules (lee config Lua/conf via hyprctl) ────
    property var workspaceMonitors: ({})
    property int workspaceCount: 10 // Dinámico desde hyprctl workspacerules

    ConfigBinder { target: root; configName: "overview" }

    function open()   { root.visible = true; root.exclusiveFocus = true; clientsRefresh.running = true }
    function close()  {
        root.visible = false
        root.searchQuery = ""
        root.resetDragState()
    }
    function toggle() { if (root.visible) close(); else open() }

    // Match tokenizado: AND de tokens (split por whitespace) sobre el haystack.
    // Tokens en cualquier orden — "fox moz" matchea "Mozilla Firefox".
    function matchTokens(haystack, query) {
        var q = (query || "").toLowerCase().trim()
        if (q.length === 0) return true
        var hay = (haystack || "").toLowerCase()
        var tokens = q.split(/\s+/).filter(function(t) { return t.length > 0 })
        for (var i = 0; i < tokens.length; i++) {
            if (hay.indexOf(tokens[i]) === -1) return false
        }
        return true
    }

    // ConfigBinder handles config file loading/saving/watching

    // Lee reglas vía hyprctl — agnóstico al formato (lua/conf) de Hyprland.
    Process {
        id: wsRulesRefresh
        command: ["hyprctl", "workspacerules", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root._parseHyprWorkspaces(text)
        }
    }

    // Reload cuando cambie el archivo de config (lua o conf), o al iniciar.
    FileView {
        id: hyprWorkspacesLuaFile
        path: (Quickshell.env("HOME") ?? "") + "/.config/hypr/workspaces.lua"
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); wsRulesRefresh.running = true }
    }
    FileView {
        id: hyprWorkspacesConfFile
        path: (Quickshell.env("HOME") ?? "") + "/.config/hypr/workspaces.conf"
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); wsRulesRefresh.running = true }
    }

    Component.onCompleted: wsRulesRefresh.running = true

    function _parseHyprWorkspaces(src) {
        var map = ({})
        var maxWs = 0
        try {
            var arr = JSON.parse(src || "[]")
            for (var i = 0; i < arr.length; i++) {
                var r = arr[i]
                var wsId = parseInt(r.workspaceString, 10)
                if (isNaN(wsId)) continue
                var monName = (r.monitor || "").trim()
                if (monName === "") continue
                map[wsId] = monName
                if (wsId > maxWs) maxWs = wsId
            }
        } catch (e) {
            console.warn("[Overview] workspacerules parse error:", e)
            return
        }
        root.workspaceMonitors = map
        if (maxWs > 0) root.workspaceCount = maxWs
    }

    function getWorkspacesForMonitor(monName) {
        var res = []
        for (var wsId in root.workspaceMonitors) {
            if (root.workspaceMonitors[wsId] === monName) {
                res.push(parseInt(wsId, 10))
            }
        }
        if (res.length === 0 && monName) {
            var hyprMons = Hyprland.monitors?.values ?? []
            for (var i = 0; i < hyprMons.length; i++) {
                if (hyprMons[i].name === monName && hyprMons[i].activeWorkspace?.id) {
                    res.push(hyprMons[i].activeWorkspace.id)
                    break
                }
            }
        }
        return res.sort(function(a,b){return a-b})
    }

    // ── Refresh hyprctl clients ──────────────────────────────────────────
    Process {
        id: clientsRefresh
        command: ["hyprctl", "clients", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var arr = JSON.parse(text)
                    var map = ({})
                    for (var i = 0; i < arr.length; i++) {
                        var c = arr[i]
                        var a = c.address
                        if (a && !a.startsWith("0x")) a = "0x" + a
                        map[a] = c
                    }
                    root.clientsByAddr = map
                } catch (e) {
                    console.warn("[Overview] hyprctl parse error:", e)
                }
            }
        }
    }

    Timer {
        id: debounceClientsTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (root.visible) clientsRefresh.running = true
        }
    }

    Connections {
        target: HyprlandEvents
        function onWindowChanged() {
            if (root.visible) debounceClientsTimer.restart()
        }
    }

    Component.onDestruction: {
        wsRulesRefresh.running = false
        clientsRefresh.running = false
    }
}

