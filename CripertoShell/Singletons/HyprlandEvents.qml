// HyprlandEvents.qml — Distribuidor reactivo de eventos del socket2 de Hyprland
//                        y helpers compartidos de monitores y workspaces.
//
// Reemplaza a los `socat -U UNIX-CONNECT socket2.sock` manuales que vivían en
// NotificationStore (autoDndProcess) y KbLayout (layoutWatcher). Quickshell ya
// expone Hyprland.rawEvent(event) con event.name y event.data; este singleton
// reemite por signals tipadas para que cada consumidor se suscriba sin procesos
// hijos vivos ni sockets abiertos.
//
// Eventos distribuidos:
// • fullscreenChanged() — cualquier evento "fullscreen>>"
// • workspaceChanged() — "workspace>>" o "workspacev2>>"
// • focusedMonChanged() — "focusedmon>>"
// • monitorChanged() — "monitor>>" (add/remove/change)
// • windowStructureChanged() — "openwindow>>", "closewindow>>", "movewindow>>", "movewindowv2>>", "changefloatingmode>>"
// • activeWindowChanged() — "activewindow>>", "activewindowv2>>"
// • windowChanged() — alias legado emitido en cambios de estructura de ventanas
//   • activelayout(keyboard, layout) — "activelayout>>kb,layout"
//
// Helpers compartidos:
// • getMonitor(screenOrName) — Resuelve el HyprlandMonitor a partir de ShellScreen o string
// • getActiveWorkspaceId(screen, fb) — Obtiene el ID del workspace activo en ese monitor
// • getTotalWorkspaces(minCount) — Cantidad máxima de workspaces detectada (piso minCount)
// • getOccupiedWorkspacesMap() — Mapa { [id]: true } de workspaces con ventanas
// • getWorkspaceFraction(screen, min) — Fracción normalizada [-0.5, 0.5] para parallax

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0

Singleton {
    id: root

    // Signals reemitidas (tipadas por categoría)
    signal fullscreenChanged()
    signal workspaceChanged()
    signal focusedMonChanged()
    signal monitorChanged()
    signal configReloaded()
    signal windowChanged()
    signal windowStructureChanged()
    signal activeWindowChanged()
    signal windowOpened(string address, string workspace, string windowClass, string title)
    signal windowUrgent(string address)
    signal activelayout(string keyboard, string layout)

    // Contadores reactivos para bindings de QML
    property int monitorsVersion: 0
    property int workspacesVersion: 0
    property string activeWindowAddress: ""
    property string currentKbLayout: ""

    // Persistencia ultra-rápida de estado en tmpfs (0ms startup sync)
    readonly property string _cachePath: (Quickshell.env("XDG_RUNTIME_DIR") || ("/tmp/qs-runtime-" + (Quickshell.env("USER") || "user"))) + "/qs-hyprland-workspaces.json"
    property var _cachedState: null
    readonly property bool hasCachedState: _cachedState !== null

    FileView {
        id: cacheFileReader
        path: root._cachePath
        preload: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            var txt = text()
            if (txt && txt.trim() !== "") {
                try {
                    var parsed = JSON.parse(txt)
                    if (parsed && parsed.monitors && Object.keys(parsed.monitors).length > 0) {
                        root._cachedState = parsed
                        root.workspacesVersion++
                    }
                } catch(e) {}
            }
        }
    }

    FileView {
        id: stateWriter
        preload: false
        watchChanges: false
    }

    function saveState() {
        var mons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
        if (mons.length === 0) return // Nunca sobrescribir si no hay monitores detectados

        var fw = (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id) ? Hyprland.focusedWorkspace.id : null
        var data = {
            "focused": (fw && fw > 0) ? fw : 1,
            "total": root.getTotalWorkspaces(10),
            "monitors": {}
        }
        for (var i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name) {
                var mWs = (mons[i].activeWorkspace && mons[i].activeWorkspace.id) ? mons[i].activeWorkspace.id : data.focused
                data.monitors[mons[i].name] = mWs
            }
        }
        root._cachedState = data
        stateWriter.path = root._cachePath
        stateWriter.setText(JSON.stringify(data))
    }

    readonly property var _activeFocusedWs: Hyprland.focusedWorkspace
    on_ActiveFocusedWsChanged: {
        if (_activeFocusedWs && _activeFocusedWs.id > 0) {
            root.saveState()
        }
    }

    readonly property var _hyprMonitors: Hyprland.monitors
    on_HyprMonitorsChanged: {
        if (_hyprMonitors && _hyprMonitors.values && _hyprMonitors.values.length > 0) {
            root.saveState()
        }
    }

    Component.onCompleted: {
        if (((Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values.length : 0) > 0) {
            saveState()
        }
        if (root.currentKbLayout === "") {
            kbInitProc.running = true
        }
    }

    property int _fsRefreshStep: 0
    Timer {
        id: fsRefreshTimer
        interval: 45
        repeat: false
        onTriggered: {
            if (Hyprland.refreshWorkspaces) Hyprland.refreshWorkspaces()
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
            root.workspacesVersion++
            if (root._fsRefreshStep < 1) {
                root._fsRefreshStep = 1
                interval = 220
                restart()
            } else {
                root._fsRefreshStep = 0
                interval = 45
            }
        }
    }

    Component.onDestruction: {
        fsRefreshTimer.stop()
        if (kbInitProc.running) kbInitProc.running = false
    }

    Process {
        id: kbInitProc
        running: false
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                var txt = (text || "").trim()
                if (!txt || !txt.startsWith("{")) return
                try {
                    var obj = JSON.parse(txt)
                    var kbs = obj.keyboards || []
                    for (var i = 0; i < kbs.length; i++) {
                        if (kbs[i] && kbs[i].main && kbs[i].active_keymap) {
                            root.currentKbLayout = kbs[i].active_keymap
                            return
                        }
                    }
                    if (kbs.length > 0 && kbs[0].active_keymap) {
                        root.currentKbLayout = kbs[0].active_keymap
                    }
                } catch (e) {}
            }
        }
    }

    // Helpers unificados de Monitores y Workspaces

    function resolveFocusedScreen(): ShellScreen {
        var scrs = Quickshell.screens
        if (!scrs || scrs.length === 0) return null
        if (scrs.length === 1) return scrs[0]
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            var monName = Hyprland.focusedMonitor.name
            for (var i = 0; i < scrs.length; i++) {
                if (scrs[i] && scrs[i].name === monName) return scrs[i]
            }
        }
        return scrs[0]
    }

    // Resuelve el objeto HyprlandMonitor a partir de un ShellScreen o string con su nombre
    function getMonitor(screenOrName) {
        var _mv = root.monitorsVersion
        var sName = typeof screenOrName === "string" ? screenOrName : ((screenOrName && screenOrName.name) ? screenOrName.name : "")
        if (!sName) return null
        var mons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
        for (var i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name === sName) return mons[i]
        }
        return null
    }

    // Devuelve el ID del workspace activo en el monitor especificado
    function getActiveWorkspaceId(screenOrName, fallbackId) {
        var _wv = root.workspacesVersion
        var mon = getMonitor(screenOrName)
        var actWs = (mon && mon.activeWorkspace) ? mon.activeWorkspace.id : undefined
        if (actWs !== undefined && actWs > 0) return actWs

        // Si mon aún no resolvió (ej. socket de Hyprland conectando al iniciar proceso nuevo),
        // consultar la caché de RAM/tmpfs para no caer al fallback workspace 1 erróneo
        var sName = typeof screenOrName === "string" ? screenOrName : ((screenOrName && screenOrName.name) ? screenOrName.name : "")
        var cached = root._cachedState
        if (cached) {
            if (sName && cached.monitors && cached.monitors[sName] !== undefined && cached.monitors[sName] > 0) {
                return cached.monitors[sName]
            }
            if (cached.focused !== undefined && cached.focused > 0) {
                return cached.focused
            }
        }

        if (fallbackId !== undefined) return fallbackId
        return (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id) ? Hyprland.focusedWorkspace.id : 1
    }

    // Devuelve el ID máximo de workspace encontrado en Hyprland (con un piso mínimo como 10)
    function getTotalWorkspaces(minCount) {
        var _wv = root.workspacesVersion
        var floor = minCount !== undefined ? minCount : 10
        var ws = (Hyprland.workspaces && Hyprland.workspaces.values) ? Hyprland.workspaces.values : []
        var m = 0
        for (var i = 0; i < ws.length; i++) {
            var id = (ws[i] && ws[i].id !== undefined) ? ws[i].id : 0
            if (id > m) m = id
        }
        if (m === 0) {
            var cached = root._cachedState
            if (cached && cached.total !== undefined && cached.total > 0) {
                m = cached.total
            }
        }
        return Math.max(m, floor)
    }

    // Devuelve un mapa { [wsId]: true } de todos los workspaces ocupados/activos
    function getOccupiedWorkspacesMap() {
        var _wv = root.workspacesVersion
        var map = {}
        var list = (Hyprland.workspaces && Hyprland.workspaces.values) ? Hyprland.workspaces.values : []
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].id !== undefined) map[list[i].id] = true
        }
        return map
    }

    // Calcula la fracción de desplazamiento para parallax en el rango [-0.5, 0.5]
    function getWorkspaceFraction(screenOrName, minCount) {
        var _wv = root.workspacesVersion
        var _mv = root.monitorsVersion
        var sName = typeof screenOrName === "string" ? screenOrName : ((screenOrName && screenOrName.name) ? screenOrName.name : "")
        var wsList = (sName && typeof OverviewState !== "undefined") ? (OverviewState.getWorkspacesForMonitor(sName) || []) : []

        // Caso 1: El monitor tiene reglas explícitas de workspaces asignados
        if (wsList && wsList.length > 0) {
            if (wsList.length <= 1) return 0.0 // Solo 1 workspace asignado -> centro neutro
            var actWs = getActiveWorkspaceId(screenOrName, wsList[0])
            var idx = wsList.indexOf(actWs)
            if (idx < 0) return 0.0 // Workspace no pertenece a su conjunto asignado -> neutral
            var fWs = idx / Math.max(1, wsList.length - 1)
            return fWs - 0.5
        }

        // Caso 2: Monitor secundario/headless sin ningún workspace asignado (0 workspaces en config)
        var hasAnyRules = typeof OverviewState !== "undefined" && Object.keys(OverviewState.workspaceMonitors || {}).length > 0
        if (hasAnyRules) {
            return 0.0 // 0 workspaces asignados -> sin parallax, neutral
        }

        // Caso 3: Fallback sin reglas en todo el sistema (setup estándar de 1 solo monitor o sin workspaces.lua)
        var currentWs = getActiveWorkspaceId(screenOrName, 1)
        var totalWs = getTotalWorkspaces(minCount)
        var f = (currentWs - 1) / Math.max(1, totalWs - 1)
        return f - 0.5
    }

    // Receptor único del socket2 (API nativa de Quickshell.Hyprland)
    // event.name → nombre del evento sin ">>" (ej: "fullscreen", "activelayout")
    // event.data → payload tras ">>" (ej: "kb,Spanish", "2,1")
    Connections {
        target: Hyprland
        ignoreUnknownSignals: true

        function onRawEvent(event) {
            var name = event.name
            if (name === "fullscreen") {
                root.fullscreenChanged()
                root._fsRefreshStep = 0
                fsRefreshTimer.interval = 45
                fsRefreshTimer.restart()
            }
            else if (name === "workspace" || name === "workspacev2") {
                root.workspacesVersion++
                root.workspaceChanged()
                root.saveState()
            }
            else if (name === "focusedmon") {
                root.workspacesVersion++
                root.focusedMonChanged()
                root.saveState()
            }
            else if (name === "monitor" || name === "monitoradded" || name === "monitoraddedv2" || name === "monitorremoved") {
                root.monitorsVersion++
                root.monitorChanged()
                root.saveState()
            }
            else if (name === "dpms") {
                var dpmsParts = (event.data || "").split(",")
                var dpmsState = dpmsParts.length > 1 ? dpmsParts[1].trim() : ""
                if (dpmsState === "1") {
                    root.monitorsVersion++
                    root.monitorChanged()
                    root.saveState()
                }
            }
            else if (name === "configreloaded") {
                root.monitorsVersion++
                root.configReloaded()
                root.saveState()
            }
            else if (name === "openwindow") {
                root.windowStructureChanged()
                root.windowChanged()
                var d = event.data || ""
                var parts = d.split(",")
                if (parts.length >= 3) {
                    var wAddr = parts[0]
                    var wWs = parts[1]
                    var wCls = parts[2]
                    var wTitle = parts.slice(3).join(",")
                    root.windowOpened(wAddr, wWs, wCls, wTitle)
                }
            }
            else if (name === "activewindowv2") {
                var rawAddr = (event.data || "").trim()
                if (rawAddr !== "") {
                    root.activeWindowAddress = rawAddr.startsWith("0x") ? rawAddr : "0x" + rawAddr
                } else {
                    root.activeWindowAddress = ""
                }
                root.activeWindowChanged()
            }
            else if (name === "closewindow") {
                var closedAddr = (event.data || "").trim()
                if (closedAddr && (root.activeWindowAddress === closedAddr || root.activeWindowAddress === "0x" + closedAddr)) {
                    root.activeWindowAddress = ""
                }
                root.windowStructureChanged()
                root.windowChanged()
            }
            else if (name === "activewindow") {
                root.activeWindowChanged()
            }
            else if (name === "movewindow" || name === "movewindowv2" || name === "changefloatingmode") {
                root.windowStructureChanged()
                root.windowChanged()
            }
            else if (name === "urgent") {
                var urgAddr = (event.data || "").trim()
                if (urgAddr !== "") {
                    if (!urgAddr.startsWith("0x")) urgAddr = "0x" + urgAddr
                    root.windowUrgent(urgAddr)
                }
            }
            else if (name === "activelayout") {
                // data: "keyboard_name,layout_name" (coma como separador)
                var data = event.data || ""
                var comma = data.indexOf(",")
                if (comma > 0) {
                    var kb = data.substring(0, comma)
                    var layout = data.substring(comma + 1)
                    root.currentKbLayout = layout
                    root.activelayout(kb, layout)
                }
            }
        }
    }
}
