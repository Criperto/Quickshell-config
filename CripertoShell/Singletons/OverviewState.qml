// Singleton del overview de workspaces. Schema declarativo consumido por ConfigRegistry.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0

Singleton {
    id: root

    property bool visible: false
    property bool exclusiveFocus: true
    property string searchQuery: ""
    property string interactingAddress: ""
    readonly property bool anyWindowInteracting: interactingAddress !== ""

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

    property int gridCols: 5
    property real blurStrength: 0.45
    property bool dragFollowsWindowByDefault: true
    property bool resizeEnabled: false
    property string tabCycleOrder: "yx"
    property bool tabCycleReverse: false
    property bool searchAutoFocusInTabCycle: false
    property bool tabCycleRestoreCursor: false
    property real bgOpacity: 0.78

    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : bgOpacity

    property var clientsByAddr: ({})
    property bool clientsLoaded: false
    property var workspaceMonitors: ({})
    property var _rawWorkspaceRules: []
    property int workspaceCount: 10 // Dinámico desde hyprctl workspacerules

    readonly property string _xdgConfigHome: Quickshell.env("XDG_CONFIG_HOME") || ((Quickshell.env("HOME") ?? "") + "/.config")
    readonly property var virtualDesktopMap: ({
        "qs-config": { desktopId: "quickshell-config.desktop", fallbackKey: "config.schema.title", fallbackName: "Configuración" },
        "qs-shortcuts-viewer": { desktopId: "quickshell-shortcuts-viewer.desktop", fallbackKey: "launcher.shortcuts_viewer.title", fallbackName: "Atajos del sistema" }
    })

    function normalizeAddr(addr) {
        if (!addr) return ""
        return addr.startsWith("0x") ? addr : ("0x" + addr)
    }

    function windowSearchText(windowClass, title) {
        var cls = (windowClass || "").toString()
        var ttl = (title || "").toString()
        var base = ttl.toLowerCase() + " " + cls.toLowerCase()
        var vInfo = virtualDesktopMap[ttl] || virtualDesktopMap[cls]
        if (vInfo) {
            var vApp = AppService.appById(vInfo.desktopId)
            var vMeta = AppService.appMeta[vInfo.desktopId] || {}
            var vName = (vApp && vApp.name) ? vApp.name.toLowerCase() : ""
            var vGen = (vMeta && vMeta.generic) ? vMeta.generic.toLowerCase() : ""
            var vKw = (vMeta && vMeta.kw) ? vMeta.kw.join(" ").toLowerCase() : ""
            base += " " + vName + " " + vGen + " " + vKw
        }
        return base
    }

    function scheduleRestoreFocus(delayMs) {
        _restoreFocusTimer.interval = (delayMs !== undefined && delayMs > 0) ? delayMs : 150
        _restoreFocusTimer.restart()
    }

    Timer {
        id: _restoreFocusTimer
        interval: 150
        repeat: false
        onTriggered: root.exclusiveFocus = true
    }

    ConfigBinder { target: root; configName: "overview" }

    function refreshClients() {
        clientsRefresh.running = false
        clientsRefresh.running = true
    }

    function open()   { root.visible = true; root.exclusiveFocus = true; refreshClients() }
    function close()  {
        root.visible = false
        root.searchQuery = ""
        root.interactingAddress = ""
        _tooltipHideTimer.stop()
        root.tooltipText = ""
    }
    function toggle() { if (root.visible) close(); else open() }

    // AND de tokens en cualquier orden ("fox moz" matchea "Mozilla Firefox")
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

    // Agnóstico al formato (lua/conf) de Hyprland
    Process {
        id: wsRulesRefresh
        command: ["hyprctl", "workspacerules", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root._parseHyprWorkspaces(text)
        }
    }

    // Reload cuando cambie el archivo de config (local/*.local.lua, lua o conf), o al iniciar.
    FileView {
        id: hyprWorkspacesLocalLuaFile
        path: root._xdgConfigHome + "/hypr/local/workspaces.local.lua"
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); wsRulesDebounce.restart() }
    }
    FileView {
        id: hyprWorkspacesLuaFile
        path: root._xdgConfigHome + "/hypr/defaults/workspaces.lua"
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); wsRulesDebounce.restart() }
    }
    FileView {
        id: hyprWorkspacesConfFile
        path: root._xdgConfigHome + "/hypr/workspaces.conf"
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); wsRulesDebounce.restart() }
    }

    Component.onCompleted: {
        wsRulesRefresh.running = true
        clientsRefresh.running = true
    }

    function _resolveHyprMonitorName(rawMonitor, hyprMons) {
        var monName = (rawMonitor || "").trim()
        if (!monName) return ""
        if (monName.indexOf("desc:") !== 0) return monName

        var descVal = monName.substring(5).trim()
        for (var i = 0; i < hyprMons.length; i++) {
            var m = hyprMons[i]
            if (!m || !m.name) continue
            var d = (m.description || (m.lastIpcObject && m.lastIpcObject.description) || "").trim()
            if (d && d === descVal) return m.name
        }
        for (var j = 0; j < hyprMons.length; j++) {
            var m2 = hyprMons[j]
            if (!m2 || !m2.name) continue
            var d2 = (m2.description || (m2.lastIpcObject && m2.lastIpcObject.description) || "").trim()
            if (d2 && (d2.indexOf(descVal) >= 0 || descVal.indexOf(d2) >= 0)) return m2.name
        }
        return monName
    }

    function _rebuildWorkspaceMonitors() {
        var hyprMons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
        var map = ({})
        var maxWs = 0
        var rawList = root._rawWorkspaceRules || []
        for (var i = 0; i < rawList.length; i++) {
            var r = rawList[i]
            var wsId = parseInt(r.workspaceString, 10)
            if (isNaN(wsId)) continue
            var monName = _resolveHyprMonitorName(r.monitor, hyprMons)
            if (monName === "") continue
            map[wsId] = monName
            if (wsId > maxWs) maxWs = wsId
        }
        root.workspaceMonitors = map
        if (maxWs > 0) root.workspaceCount = maxWs
    }

    function _parseHyprWorkspaces(src) {
        try {
            var arr = JSON.parse(src || "[]")
            root._rawWorkspaceRules = Array.isArray(arr) ? arr : []
        } catch (e) {
            console.warn("[Overview] workspacerules parse error:", e)
            return
        }
        _rebuildWorkspaceMonitors()
    }

    function getWorkspacesForMonitor(monName) {
        var res = []
        for (var wsId in root.workspaceMonitors) {
            if (root.workspaceMonitors[wsId] === monName) {
                res.push(parseInt(wsId, 10))
            }
        }
        if (res.length === 0 && monName) {
            var seen = ({})
            var hyprWs = (Hyprland.workspaces && Hyprland.workspaces.values) ? Hyprland.workspaces.values : []
            for (var w = 0; w < hyprWs.length; w++) {
                var ws = hyprWs[w]
                if (ws && ws.id > 0 && ws.monitor && ws.monitor.name === monName && !seen[ws.id]) {
                    seen[ws.id] = true
                    res.push(ws.id)
                }
            }
            var hyprMons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
            for (var i = 0; i < hyprMons.length; i++) {
                if (hyprMons[i].name === monName && hyprMons[i].activeWorkspace && hyprMons[i].activeWorkspace.id) {
                    var actId = hyprMons[i].activeWorkspace.id
                    if (actId > 0 && !seen[actId]) {
                        seen[actId] = true
                        res.push(actId)
                    }
                    break
                }
            }
        }
        return res.sort(function(a,b){return a-b})
    }

    Process {
        id: clientsRefresh
        command: ["hyprctl", "clients", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text || text.trim() === "") return
                try {
                    var arr = JSON.parse(text)
                    var map = ({})
                    for (var i = 0; i < arr.length; i++) {
                        var c = arr[i]
                        var a = c.address
                        if (a && !a.startsWith("0x")) a = "0x" + a
                        map[a] = c
                        if (c.focusHistoryID === 0 && (!HyprlandEvents.activeWindowAddress || HyprlandEvents.activeWindowAddress === "")) {
                            HyprlandEvents.activeWindowAddress = a
                        }
                    }
                    root.clientsLoaded = true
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
            if (root.visible || SharePickerState.active) clientsRefresh.running = true
        }
    }

    Timer {
        id: wsRulesDebounce
        interval: 150
        repeat: false
        onTriggered: {
            wsRulesRefresh.running = false
            wsRulesRefresh.running = true
        }
    }

    readonly property var _hyprMonsRef: Hyprland.monitors
    on_HyprMonsRefChanged: _rebuildWorkspaceMonitors()

    Connections {
        target: HyprlandEvents
        function onWindowChanged() {
            if (root.visible || SharePickerState.active) debounceClientsTimer.restart()
        }
        function onMonitorChanged() {
            _rebuildWorkspaceMonitors()
            wsRulesDebounce.restart()
            if (root.visible || SharePickerState.active) debounceClientsTimer.restart()
        }
        function onConfigReloaded() {
            wsRulesDebounce.restart()
            if (root.visible || SharePickerState.active) debounceClientsTimer.restart()
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            wsRulesDebounce.restart()
            if (root.visible || SharePickerState.active) debounceClientsTimer.restart()
        }
    }

    Component.onDestruction: {
        _tooltipHideTimer.stop()
        _restoreFocusTimer.stop()
        debounceClientsTimer.stop()
        wsRulesDebounce.stop()
        wsRulesRefresh.running = false
        clientsRefresh.running = false
    }
}

