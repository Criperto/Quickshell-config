// Dock estilo macOS por pantalla (Variants). Combina pinnedItems + runningItems.

import CripertoShell 1.0
import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "DockMagnification.js" as DockMag

Scope {
    id: root

    // Mapa address→client desde hyprctl clients -j
    // lastIpcObject?.class no es confiable en Quickshell 0.3.0: puede estar
    // vacío si refreshToplevels() no fue llamado. Mantenemos nuestro propio
    // mapa y lo actualizamos cada vez que cambia el conteo de toplevels.
    property var _clientsMap: ({})
    property var _dockClientsMap: ({})
    property bool _clientsMapLoaded: false

    readonly property var _unreadByAppId: {
        if (!DockConfig.showNotificationBadges) return ({})
        var _uc = NotificationStore.unreadCount
        var _mc = NotificationStore.model ? NotificationStore.model.count : 0
        var _ts = NotificationStore._persistedTs || ({})
        var map = ({})
        var m = NotificationStore.model
        if (!m) return map
        for (var i = 0; i < m.count; i++) {
            var r = m.get(i)
            if (!r || !r.appName) continue
            var nidKey = String(r.notifId)
            var tsObj = _ts[nidKey]
            if (tsObj && tsObj.unread) {
                var k = String(r.appName).trim().toLowerCase()
                if (k) map[k] = (map[k] || 0) + 1
            }
        }
        return map
    }

    function unreadCountForItem(item) {
        if (!DockConfig.showNotificationBadges || !item || item.isSeparator || item.isLauncher || item.isStack) return 0
        var map = root._unreadByAppId
        if (!map) return 0
        var keys = []
        if (item.app && item.app.name) keys.push(String(item.app.name).trim().toLowerCase())
        if (item.app && item.app.id) keys.push(String(item.app.id).replace(/\.desktop$/i, "").trim().toLowerCase())
        if (item.appId) keys.push(String(item.appId).replace(/^__cls:/, "").replace(/\.desktop$/i, "").trim().toLowerCase())
        if (item.windowClass) keys.push(String(item.windowClass).trim().toLowerCase())
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            if (k && map[k] > 0) return map[k]
        }
        return 0
    }

    property var urgentAppIds: ({})
    Connections {
        target: HyprlandEvents
        enabled: DockConfig.enabled && DockConfig.urgentBounce
        function onWindowUrgent(addr) {
            if (!addr) return
            var norm = String(addr)
            if (!norm.startsWith("0x")) norm = "0x" + norm
            var c = root._clientsMap[norm]
            var cls = c ? (c["class"] || c.initialClass || "") : ""
            if (!cls && Hyprland.toplevels && Hyprland.toplevels.values) {
                var tls = Hyprland.toplevels.values
                for (var i = 0; i < tls.length; i++) {
                    var ta = String(tls[i].address || "")
                    if (ta && !ta.startsWith("0x")) ta = "0x" + ta
                    if (ta === norm && tls[i].lastIpcObject) {
                        cls = tls[i].lastIpcObject["class"] || tls[i].lastIpcObject.initialClass || ""
                        break
                    }
                }
            }
            if (!cls) return
            var matched = AppService.appByWindowClass(cls)
            var appKey = (matched && matched.id) ? matched.id : ("__cls:" + cls.toLowerCase())
            var copy = Object.assign({}, root.urgentAppIds)
            copy[appKey] = true
            copy[cls.toLowerCase()] = true
            root.urgentAppIds = copy
            _urgentClearTimer.restart()
        }
    }
    Timer {
        id: _urgentClearTimer
        interval: 2200
        repeat: false
        onTriggered: root.urgentAppIds = ({})
    }

    function isItemUrgent(item) {
        if (!DockConfig.urgentBounce || !item || item.isSeparator || item.isLauncher || item.isStack) return false
        var map = root.urgentAppIds
        if (!map) return false
        if (item.appId && map[item.appId]) return true
        if (item.windowClass && map[String(item.windowClass).toLowerCase()]) return true
        return false
    }

    // valuesChanged dispara en cada openwindow/closewindow (count no notifica).
    // Debounce 40ms: openwindow + workspace move fire en ráfaga; un solo hyprctl
    // basta para capturar estado final.
    Connections {
        target: Hyprland.toplevels
        enabled: DockConfig.enabled
        function onValuesChanged() {
            _refreshDebounce.restart()
        }
    }
    Connections {
        target: HyprlandEvents
        enabled: DockConfig.enabled
        function onWindowStructureChanged() {
            _refreshDebounce.restart()
        }
        function onFullscreenChanged() {
            _refreshDebounce.restart()
        }
    }
    Timer {
        id: _refreshDebounce
        interval: 40
        repeat: false
        onTriggered: {
            if (!DockConfig.enabled) return
            if (OverviewState.visible && OverviewState.clientsLoaded) {
                root._applyClientsMap(OverviewState.clientsByAddr)
                return
            }
            _clientsProc.running = false
            _clientsProc.running = true
        }
    }
    Connections {
        target: OverviewState
        enabled: DockConfig.enabled && OverviewState.visible
        function onClientsByAddrChanged() {
            if (OverviewState.clientsLoaded) {
                root._applyClientsMap(OverviewState.clientsByAddr)
            }
        }
    }
    Component.onCompleted: {
        if (!DockConfig.enabled) return
        if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
        _clientsProc.running = true
        _pinnedReadProc.running = true
    }

    function _applyClientsMap(map) {
        if (!map) return
        var oldGeom = root._clientsMap || ({})
        var oldStruct = root._dockClientsMap || ({})
        var newKeys = Object.keys(map)
        var geomChanged = !root._clientsMapLoaded || (Object.keys(oldGeom).length !== newKeys.length)
        var structChanged = !root._clientsMapLoaded || (Object.keys(oldStruct).length !== newKeys.length)

        for (var k = 0; k < newKeys.length && (!geomChanged || !structChanged); k++) {
            var addrKey = newKeys[k]
            var nc = map[addrKey]
            if (!geomChanged) {
                var oc = oldGeom[addrKey]
                if (!oc) {
                    geomChanged = true
                } else {
                    var oAt = oc.at || []
                    var nAt = nc.at || []
                    var oSz = oc.size || []
                    var nSz = nc.size || []
                    var oWs = (oc.workspace && oc.workspace.id !== undefined) ? oc.workspace.id : -1
                    var nWs = (nc.workspace && nc.workspace.id !== undefined) ? nc.workspace.id : -1
                    if ((oc["class"] || "") !== (nc["class"] || "")
                        || (oc.initialClass || "") !== (nc.initialClass || "")
                        || !!oc.floating !== !!nc.floating
                        || Number(oc.fullscreen || 0) !== Number(nc.fullscreen || 0)
                        || oWs !== nWs
                        || oAt[0] !== nAt[0] || oAt[1] !== nAt[1]
                        || oSz[0] !== nSz[0] || oSz[1] !== nSz[1]) {
                        geomChanged = true
                    }
                }
            }
            if (!structChanged) {
                var sc = oldStruct[addrKey]
                if (!sc) {
                    structChanged = true
                } else {
                    var oSws = (sc.workspace && sc.workspace.id !== undefined) ? sc.workspace.id : -1
                    var nSws = (nc.workspace && nc.workspace.id !== undefined) ? nc.workspace.id : -1
                    var oldVirtual = (sc.title === "qs-config" || sc.title === "qs-shortcuts-viewer") ? sc.title : ""
                    var newVirtual = (nc.title === "qs-config" || nc.title === "qs-shortcuts-viewer") ? nc.title : ""
                    if ((sc["class"] || "") !== (nc["class"] || "")
                        || (sc.initialClass || "") !== (nc.initialClass || "")
                        || oSws !== nSws
                        || oldVirtual !== newVirtual) {
                        structChanged = true
                    }
                }
            }
        }

        if (geomChanged) {
            root._clientsMap = map
        }
        if (structChanged) {
            root._dockClientsMap = map
        }
        if (!root._clientsMapLoaded) {
            root._clientsMapLoaded = true
        }
    }

    Process {
        id: _clientsProc
        command: ["hyprctl", "clients", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var str = (text || "").toString().trim()
                if (!str || !str.startsWith("[")) return
                try {
                    var arr = JSON.parse(str)
                    var map = ({})
                    for (var i = 0; i < arr.length; i++) {
                        var c = arr[i]
                        var a = (c.address || "")
                        if (a && !a.startsWith("0x")) a = "0x" + a
                        if (a) map[a] = c
                    }
                    root._applyClientsMap(map)
                } catch(e) {
                    console.warn("[Dock] Failed to parse hyprctl clients JSON:", e.message)
                }
            }
        }
    }

    // Persistencia de pinnedApps entre reloads
    // DockConfig.pinnedApps se respalda en ~/.local/share/quickshell/dock_pinned.json
    // (además de los defaults/config en dock.conf).
    // _pinnedLoaded evita que la escritura corra antes de que la lectura
    // inicial termine (si dock_pinned.json no existe, preservamos DockConfig.pinnedApps).
    readonly property string _dataDir: (Quickshell.env("XDG_DATA_HOME") || ((Quickshell.env("HOME") || "") + "/.local/share")) + "/quickshell"
    readonly property string _pinnedFile: _dataDir + "/dock_pinned.json"
    property bool _pinnedLoaded: false

    Process {
        id: _pinnedReadProc
        command: ["/bin/sh", "-c",
            'if [ -f "$0" ]; then cat "$0"; else echo "__MISSING__"; fi',
            root._pinnedFile]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = (text || "").trim()
                if (raw !== "__MISSING__") {
                    try {
                        var arr = JSON.parse(raw)
                        if (Array.isArray(arr)) {
                            var synced = arr.slice()
                            if (DockConfig._configLoaded) {
                                if (DockConfig.showLauncherButton) {
                                    if (synced.indexOf("__launcher__") === -1) {
                                        if (DockConfig.launcherPosition === "end") synced.push("__launcher__")
                                        else synced.unshift("__launcher__")
                                    }
                                } else {
                                    synced = synced.filter(function(it) { return it !== "__launcher__" })
                                }
                            }
                            if (JSON.stringify(DockConfig.pinnedApps) !== JSON.stringify(synced))
                                DockConfig.pinnedApps = synced
                        }
                    } catch(e) {
                        console.warn("[Dock] Failed to load pinned apps:", e.message)
                    }
                }
                root._pinnedLoaded = true
            }
        }
    }

    // Readiness global para inicialización limpia
    // Evita renderizar estados intermedios, iconos fallback o duplicados
    // durante los primeros milisegundos del boot de Quickshell.
    property bool _readyForced: false
    Timer {
        id: _readyFallbackTimer
        interval: 1500
        repeat: false
        running: true
        onTriggered: root._readyForced = true
    }
    readonly property bool _isReady: _readyForced || (AppService.ready && root._clientsMapLoaded && root._pinnedLoaded)

    Process {
        id: _pinnedWriteProc
        running: false
    }

    Connections {
        target: DockConfig
        function onEnabledChanged() {
            if (DockConfig.enabled) {
                if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
                _clientsProc.running = false
                _clientsProc.running = true
                if (!root._pinnedLoaded) {
                    _pinnedReadProc.running = false
                    _pinnedReadProc.running = true
                }
            }
        }
        function onAutoHideChanged() {
            if (typeof HyprlandConfig !== "undefined" && HyprlandConfig.snapWindowMove) {
                HyprlandConfig.snapWindowMove()
            }
        }
        function onPinnedAppsChanged() {
            if (!root._pinnedLoaded) return
            var apps = DockConfig.pinnedApps || []

            // Validación defensiva: rechazar si array contiene elementos no-string o null bytes
            for (var i = 0; i < apps.length; i++) {
                if (typeof apps[i] !== 'string' || apps[i].includes('\0')) {
                    console.warn("[Dock] Invalid appId rejected:", apps[i])
                    return
                }
            }

            var json = JSON.stringify(apps)

            _pinnedWriteProc.command = [
                "/bin/sh", "-c",
                'mkdir -p "$0" && printf "%s" "$2" > "$1.tmp" && mv "$1.tmp" "$1"',
                root._dataDir,
                root._pinnedFile,
                json
            ]
            _pinnedWriteProc.running = false
            _pinnedWriteProc.running = true
        }
    }

    // Poll periódico mientras autoHide=true para detectar arrastres de
    // ventanas flotantes (no disparan valuesChanged → necesario refresh
    // continuo de at/size en _clientsMap).
    // Optimización: Solo corre si realmente hay ventanas flotantes en un workspace actualmente visible.
    readonly property bool _hasFloatingWindows: {
        var _wv = HyprlandEvents.workspacesVersion
        var _mv = HyprlandEvents.monitorsVersion
        var activeWsIds = ({})
        var hasAnyActiveWs = false
        var mons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
        for (var m = 0; m < mons.length; m++) {
            if (mons[m] && mons[m].activeWorkspace && mons[m].activeWorkspace.id !== undefined) {
                activeWsIds[mons[m].activeWorkspace.id] = true
                hasAnyActiveWs = true
            }
        }
        var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        for (var i = 0; i < tls.length; i++) {
            var addr = tls[i].address || ""
            if (addr && !addr.startsWith("0x")) addr = "0x" + addr
            var c = root._clientsMap[addr] || tls[i].lastIpcObject
            if (c && c.floating) {
                if (!hasAnyActiveWs) return true
                var wsId = (c.workspace && c.workspace.id !== undefined) ? c.workspace.id : undefined
                if (wsId !== undefined && activeWsIds[wsId]) return true
            }
        }
        return false
    }

    Timer {
        id: _autohidePoll
        interval: 2500
        repeat: true
        running: DockConfig.autoHide && DockConfig.enabled && root._hasFloatingWindows
        onTriggered: {
            if (OverviewState.visible && OverviewState.clientsLoaded) {
                root._applyClientsMap(OverviewState.clientsByAddr)
                return
            }
            if (!_clientsProc.running) {
                _clientsProc.running = true
            }
        }
    }

    Variants {
        model: DockConfig.enabled ? Quickshell.screens : []

        Scope {
            id: screenScope
            required property ShellScreen modelData

            readonly property string _screenName: (modelData && modelData.name) ? modelData.name : ""
            readonly property bool _screenEnabled: DockConfig.isEnabledOnScreen(_screenName, Quickshell.screens)
            readonly property var _screenCfg: DockConfig.effectiveConfigForScreen(_screenName)
            readonly property string _effPosition: (_screenCfg && _screenCfg.position) ? _screenCfg.position : DockConfig.position
            readonly property string _effStyle: (_screenCfg && _screenCfg.dockStyle) ? _screenCfg.dockStyle : DockConfig.dockStyle
            readonly property string _effAlignment: (_screenCfg && _screenCfg.alignment) ? _screenCfg.alignment : DockConfig.alignment
            readonly property bool _effAutoHide: (_screenCfg && _screenCfg.autoHide !== undefined) ? !!_screenCfg.autoHide : DockConfig.autoHide
            readonly property int _effIconSize: (_screenCfg && _screenCfg.iconSize !== undefined) ? _screenCfg.iconSize : DockConfig.iconSize
            readonly property real _effBgOpacity: GamemodeService.gamemodeActive ? 1.0 : ((_screenCfg && _screenCfg.bgOpacity !== undefined) ? _screenCfg.bgOpacity : DockConfig.bgOpacity)
            readonly property int _effEdgeGap: (_effStyle === "attached" || _effStyle === "panel") ? 0 : DockConfig.effectiveEdgeGap

            function unreadCountForItem(item) { return root.unreadCountForItem(item) }
            function isItemUrgent(item) { return root.isItemUrgent(item) }

            // Popup unificado de vistas previas y menú contextual. Uno por monitor.
            DockItemPreview {
                id: previewMenu
                clientsMap: root._clientsMap
                isHoveringIcons: screenScope._isHoveringDock
                baseOffset: screenScope._previewBaseOffset
                hoverOffset: screenScope._previewHoverOffset
            }

            DockStackPopup {
                id: stackPopup
            }

            function tooltipAnchorForIndex(idx) {
                var items = screenScope.visibleItems || []
                if (idx < 0 || idx >= items.length) return ({ valid: false })
                var mag = screenScope._magData
                var isHoriz = screenScope.isHorizontal
                var scrW = (screenScope.modelData && screenScope.modelData.width > 0) ? screenScope.modelData.width : 1920
                var scrH = (screenScope.modelData && screenScope.modelData.height > 0) ? screenScope.modelData.height : 1080
                var extraLen = (DockConfig.macosAnimation && mag) ? Math.round(mag.totalExpansion) : 0
                var maxAxis = isHoriz ? screenScope._maxHorizontalLen : screenScope._maxVerticalLen
                var baseLen = screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen
                var cardLen = Math.min(maxAxis, Math.max(screenScope._baseThick, baseLen + extraLen))

                var restLen = 0
                if (mag && mag.w0) {
                    for (var w = 0; w < mag.w0.length; w++) {
                        restLen += mag.w0[w] + screenScope._effectiveIconSpacing
                    }
                    if (restLen > 0) restLen -= screenScope._effectiveIconSpacing
                }
                var startOff = screenScope._isOverflowingFloor
                    ? (screenScope._pad - screenScope._animatedScrollOffset)
                    : Math.max(screenScope._pad, (cardLen - restLen) / 2)

                var iconCenterInCard = (mag && mag.centers && idx < mag.centers.length)
                    ? (startOff + mag.centers[idx])
                    : (cardLen / 2)
                var iconScale = (DockConfig.macosAnimation && mag && mag.scales && idx < mag.scales.length)
                    ? mag.scales[idx]
                    : 1.0

                var cardOrigin
                if (isHoriz) {
                    if (screenScope._effAlignment === "start") cardOrigin = screenScope._effEdgeGap
                    else if (screenScope._effAlignment === "end") cardOrigin = scrW - screenScope._effEdgeGap - cardLen
                    else cardOrigin = (scrW - cardLen) / 2
                } else {
                    if (screenScope._effAlignment === "start") cardOrigin = screenScope._topBarClearance + screenScope._effEdgeGap
                    else if (screenScope._effAlignment === "end") cardOrigin = scrH - screenScope._bottomBarClearance - screenScope._effEdgeGap - cardLen
                    else cardOrigin = ((scrH - cardLen) / 2) + screenScope._verticalCenterOffset
                }

                var axisPos = cardOrigin + iconCenterInCard
                var reach = screenScope._effEdgeGap + (
                    DockConfig.macosAnimation
                        ? (screenScope._baselineMargin + Math.round((screenScope._effectiveIconSize + 8) * iconScale) + 8)
                        : (screenScope._baseThick + 8)
                )
                return {
                    valid: true,
                    axisPos: axisPos,
                    offset: reach
                }
            }

            DockTooltip {
                id: tooltipPopup
                dockScreenScope: screenScope
                dockOffset: screenScope._previewOffset
                dockBorderColor: screenScope._dockBorderColor
            }

            // Workspace activo de este monitor
            readonly property var _monitor: HyprlandEvents.getMonitor(modelData)
            readonly property int _activeWsId: HyprlandEvents.getActiveWorkspaceId(modelData, -1)
            property int _fsTick: 0
            Connections {
                target: HyprlandEvents
                function onFullscreenChanged() { screenScope._fsTick++ }
            }
            readonly property bool _hasFullscreenWindow: {
                var _t = HyprlandEvents.monitorsVersion + HyprlandEvents.workspacesVersion + screenScope._fsTick
                if (_monitor && _monitor.activeWorkspace && _monitor.activeWorkspace.hasFullscreen !== undefined) {
                    return !!_monitor.activeWorkspace.hasFullscreen
                }
                if (_activeWsId > 0) {
                    var map = root._clientsMap
                    var tls = screenScope._currentWsToplevels
                    for (var i = 0; i < tls.length; i++) {
                        var t = tls[i]
                        var addr = t.address || ""
                        if (addr && !addr.startsWith("0x")) addr = "0x" + addr
                        var c = map[addr] || t.lastIpcObject
                        if (c && Number(c.fullscreen) >= 1) return true
                    }
                }
                return false
            }
            on_HasFullscreenWindowChanged: {
                if (_hasFullscreenWindow) {
                    edgeDwellTimer.stop()
                    hideDebounce.stop()
                    revealGuard.stop()
                    screenScope._hovered = false
                    screenScope.isEdgeSensorHovered = false
                    screenScope.isDockHovered = false
                    screenScope._isHoveringDock = false
                    if (previewMenu.active) previewMenu.active = false
                    if (stackPopup.active) stackPopup.active = false
                    tooltipPopup.closeImmediate()
                }
            }

            // Toplevels filtrados según DockConfig.scope
            //  current_workspace: solo del workspace activo del monitor.
            // all_workspaces: de todos los workspaces del monitor (usa
            //                     workspace.monitor.name; si no hay info,
            //                     incluye todos como fallback single-monitor).
            readonly property var _wsToplevels: {
                var _trigger = (Hyprland.toplevels ? Hyprland.toplevels.count : 0)
                var out = []
                var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
                var allWs = DockConfig.scope === "all_workspaces"
                var monName = (modelData && modelData.name) ? modelData.name : ""
                for (var i = 0; i < tls.length; i++) {
                    var ws = tls[i].workspace
                    if (allWs) {
                        var mon = (ws && ws.monitor) ? ws.monitor.name : ""
                        if (!mon || mon === monName) out.push(tls[i])
                    } else {
                        var wsId = (ws && ws.id !== undefined) ? ws.id : -2
                        if (wsId === _activeWsId) out.push(tls[i])
                    }
                }
                return out
            }

            // Toplevels del workspace ACTIVO del monitor, independiente de
            // DockConfig.scope. Solo se usa para la lógica de auto-hide
            // (overlap detection) — los iconos del dock siguen usando _wsToplevels.
            readonly property var _currentWsToplevels: {
                var out = []
                var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
                for (var i = 0; i < tls.length; i++) {
                    var wsId = (tls[i].workspace && tls[i].workspace.id !== undefined) ? tls[i].workspace.id : -2
                    if (wsId === _activeWsId) out.push(tls[i])
                }
                return out
            }

            // Position efectiva (bar prioridad ya resuelta en DockConfig + overrides por monitor)
            readonly property string effectivePosition: _effPosition
            readonly property bool isHorizontal: effectivePosition === "bottom" || effectivePosition === "top"

            // Duraciones de animación (desde config)
            readonly property int _animSpawnCloseDuration: DockConfig.animSpawnCloseDuration
            readonly property int _animSlideResizeDuration: DockConfig.animSlideResizeDuration
            readonly property int _animDragHoverDuration: DockConfig.animDragHoverDuration

            // Parámetros de física derivados analíticamente de la configuración
            // omega = 5.0 / T_seconds => k = mass * (omega^2) con mass = 0.05
            // Garantiza que la transición se complete en los milisegundos exactos configurados.
            readonly property real _dragSpringK: {
                var tSec = Math.max(0.035, _animDragHoverDuration / 1000.0)
                var omega = 5.0 / tSec
                return Math.max(2.0, Math.min(800.0, 0.05 * (omega * omega)))
            }
            readonly property real _sepSpringK: {
                var tSec = Math.max(0.035, _animDragHoverDuration / 1000.0)
                var omega = 5.0 / tSec
                return Math.max(2.0, Math.min(800.0, 0.05 * (omega * omega)))
            }

            // Set de appIds que ya ejecutaron spawn anim. Repeater recrea
            // delegates en cada re-eval de dockItems → sin esto, todos los
            // items animarían cada vez que aparece uno nuevo. Se purgan
            // los appIds que dejan de estar presentes (app cerrada) para
            // que al reabrir la misma app vuelva a animarse.
            property var _animatedIds: ({})
            property var _overlayAnimatedIds: ({})

            // Ventana de settle inicial: al cargar/reload, dockItems pasa por
            // estados transitorios (lastIpcObject stale, _clientsMap vacío)
            // que pueden producir falsos ghosts y spawn anims. Mientras
            // _settled=false: ítems nuevos se marcan como animados sin
            // ejecutar la anim, y los desaparecidos no generan ghost.
            // FIX: Timer dinámico que espera _clientsMapLoaded en vez de timeout fijo.
            // En sistemas lentos, el timer fijo de 800ms puede expirar antes de que
            // hyprctl clients termine. Usamos restart del timer cuando detecta
            // updates frescos del _clientsMap para asegurar que settle ocurre
            // DESPUÉS de que los datos estén disponibles.
            property bool _settled: false
            readonly property bool isFullyShown: _shouldShow && (_slide > -5)

            onIsFullyShownChanged: {
                if (!isFullyShown) {
                    _closingItems = []
                    _purgeGuard = ({})
                }
            }

            Timer {
                id: _settleTimer
                interval: 800
                repeat: false
                onTriggered: screenScope._settled = true
            }
            // FIX: Trackear cambios en _isReady y _clientsMap para reiniciar el settle timer
            // si los datos terminan de cargar mientras aún no estamos settled.
            // Esto extiende el período de gracia en sistemas lentos.
            Connections {
                target: root
                function on_ClientsMapLoadedChanged() {
                    if (root._clientsMapLoaded && !screenScope._settled) {
                        _settleTimer.restart()
                    }
                }
                function on_IsReadyChanged() {
                    if (root._isReady && !screenScope._settled) {
                        _settleTimer.restart()
                    }
                }
            }

            // Tracking de items previos (appId → item completo) para detectar
            // cuáles se cerraron y montar la animación de salida.
            property var _prevItemsByAppId: ({})

            // Lista ordenada del ciclo anterior de dockItems — usada para
            // detectar qué item era el último running (borde del dock) al cerrar.
            property var _prevItemsList: []

            // Items "fantasma" en proceso de cerrarse. Se renderizan por encima
            // de dockItems vía visibleItems, animan hacia afuera, y se purgan
            // cuando termina la transición.
            property var _closingItems: []

            // Modelo final que ve el Repeater: dockItems + ghosts en su posición original.
            // Los ghosts se insertan en el índice donde estaban (closingIndex) para que
            // la animación de cierre ocurra en el slot correcto, no al final.
            readonly property var visibleItems: {
                var arr = []
                var seen = ({})
                for (var i = 0; i < dockItems.length; i++) {
                    arr.push(dockItems[i])
                    seen[dockItems[i].appId] = true
                }
                for (var k = 0; k < _closingItems.length; k++) {
                    var ghost = _closingItems[k]
                    if (seen[ghost.appId]) continue
                    var insertAt = (ghost.closingIndex >= 0)
                        ? Math.min(ghost.closingIndex, arr.length)
                        : arr.length
                    arr.splice(insertAt, 0, ghost)
                    seen[ghost.appId] = true
                }
                return arr
            }

            onDockItemsChanged: {
                var present = ({})
                var currentById = ({})
                for (var i = 0; i < dockItems.length; i++) {
                    present[dockItems[i].appId] = true
                    currentById[dockItems[i].appId] = dockItems[i]
                }

                // Purga _animatedIds y _overlayAnimatedIds de appIds ya no presentes.
                var kept = ({})
                var keptOverlay = ({})
                for (var k in _animatedIds)
                    if (present[k]) kept[k] = true
                for (var ko in _overlayAnimatedIds)
                    if (present[ko]) keptOverlay[ko] = true
                _animatedIds = kept
                _overlayAnimatedIds = keptOverlay

                // Detecta items que desaparecieron desde la última eval.
                // Solo unpinned animan de salida (pinned siempre presente).
                // Durante settle inicial NO se crean ghosts — los "desapariciones"
                // ahí son artefactos de la convergencia de _clientsMap, no cierres reales.
                if (_settled && isFullyShown) {
                    // Último running item (no pinned, no separador) en el ciclo
                    // previo → es el que estaba en el borde del dock.
                    var lastRunId = null
                    for (var li = 0; li < _prevItemsList.length; li++) {
                        var pit = _prevItemsList[li]
                        if (pit && !pit.isSeparator && !pit.pinned && !pit.isLauncher && !pit.isStack) lastRunId = pit.appId
                    }

                    var newClosing = _closingItems.slice()
                    for (var prevId in _prevItemsByAppId) {
                        if (!present[prevId]) {
                            var prev = _prevItemsByAppId[prevId]
                            if (prev && !prev.pinned && !prev.isLauncher && !prev.isSeparator && !prev.isStack) {
                                var ghost = ({
                                    appId: prev.appId,
                                    app: prev.app,
                                    windowClass: prev.windowClass,
                                    toplevels: [],
                                    pinned: false,
                                    closing: true,
                                    closingEdge: (prevId === lastRunId),
                                    closingIndex: (function() {
                                        for (var pi = 0; pi < _prevItemsList.length; pi++)
                                            if (_prevItemsList[pi].appId === prevId) return pi
                                        return -1
                                    })()
                                })
                                // No duplicar si ya está como ghost.
                                var dup = false
                                for (var c = 0; c < newClosing.length; c++)
                                    if (newClosing[c].appId === ghost.appId) { dup = true; break }
                                if (!dup) newClosing.push(ghost)
                            }
                        }
                    }
                    // Si una app que estaba cerrándose vuelve a abrirse, sacarla
                    // del set de closing (el item "vivo" la representa).
                    newClosing = newClosing.filter(function(it) { return !present[it.appId] })
                    // dockItems ya no lee _closingItems (el separador es siempre estable),
                    // así que actualizar sincrónicamente es seguro — sin binding loop,
                    // sin el frame intermedio que causaba el glitch de ancho.
                    if (!_sameClosingContent(_closingItems, newClosing))
                        _closingItems = newClosing
                }

                _prevItemsByAppId = currentById
                _prevItemsList = dockItems.slice()
            }


            function _sameClosingContent(a, b) {
                if (a.length !== b.length) return false
                for (var i = 0; i < a.length; i++)
                    if (a[i].appId !== b[i].appId) return false
                return true
            }

            function _purgeClosing(appId) {
                _closingItems = _closingItems.filter(function(it) { return it.appId !== appId })
                // Limpiar la guard para que el próximo cierre de la misma app
                // pueda purgarse normalmente.
                var g = _purgeGuard
                delete g[appId]
                _purgeGuard = g
            }

            // Flag para evitar doble purge cuando ambas animaciones (X e Y) terminan.
            property var _purgeGuard: ({})

            // Drag-reorder de pinned
            // Click y arrastre o press-and-hold sobre un icono pinned activa modo reorden.
            // Source/target son índices dentro de dockItems (= visibleItems
            // mientras no haya cambios). El target se clampea a [_pinnedIndexStart, _pinnedIndexEnd].
            property int dragSourceIdx: -1
            property int dragTargetIdx: -1
            readonly property bool dragActive: dragSourceIdx >= 0
            property bool _dragMode: false
            property real dragAxisOffset: 0
            property real dragPerpOffset: 0
            property real dragRawPerpDelta: 0
            property bool dragSnapping: false
            property real dragSnapTarget: 0

            // Limita el desplazamiento de drag al rango válido de íconos pineados
            // (con un pequeño colchón de 6px) para que nunca sobresalga del fondo del dock.
            function _clampDragAxisOffset(rawDelta, srcIdx) {
                if (srcIdx < 0 || _pinnedIndexStart > _pinnedIndexEnd) return 0
                var minOff = (_pinnedIndexStart - srcIdx) * _cellPitch - 6
                var maxOff = (_pinnedIndexEnd - srcIdx) * _cellPitch + 6
                return Math.max(minOff, Math.min(maxOff, rawDelta))
            }

            function _resetDragState() {
                dropCommitTimer.stop()
                dropCommitTimer.srcAppId = ""
                dropCommitTimer.tgtAppId = ""
                dragSnapping = false
                dragSnapTarget = 0
                dragSourceIdx = -1
                dragTargetIdx = -1
                dragAxisOffset = 0
                dragPerpOffset = 0
                dragRawPerpDelta = 0
                _dragMode = false
            }

            function _snapDragTo(snapDelta) {
                dragSnapping = true
                dragSnapTarget = snapDelta
                dragAxisOffset = snapDelta
                dragPerpOffset = 0
            }

            Behavior on dragAxisOffset {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && screenScope.dragSnapping
                NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
            }
            Behavior on dragPerpOffset {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && screenScope.dragSnapping
                NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
            }

            // Process separado para obtener posición del cursor sin bash inline.
            // FIX: Parsing robusto locale-aware con regex liberal para hyprctl cursorpos.
            // hyprctl devuelve "x,y" (puede ser float con locale decimal . o -)
            Process {
                id: cursorPosProc
                running: false
                property string pendingAddr: ""
                stdout: StdioCollector {
                    onStreamFinished: {
                        var txt = text.trim()
                        // Regex liberal: acepta x,y donde x e y pueden ser:
                        // Números negativos o positivos
                        // Float o integer
                        // Formato con . o sin decimales
                        // Acepta también espacios alrededor de la coma
                        var match = txt.match(/^(-?\d+(?:[.,]\d+)?)\s*[xX,]?\s*(-?\d+(?:[.,]\d+)?)$/)
                        if (match) {
                            // Normalizar decimales: locale puede dar "." o ","
                            var sx = match[1].replace(',', '.')
                            var sy = match[2].replace(',', '.')
                            var cx = parseFloat(sx)
                            var cy = parseFloat(sy)
                            if (!isNaN(cx) && !isNaN(cy) && pendingAddr) {
                                Hyprland.dispatch("hl.dsp.focus({window=\"address:" + pendingAddr + "\"})")
                                Hyprland.dispatch("hl.dsp.cursor.move({x=" + cx + ",y=" + cy + "})")
                            }
                        } else {
                            console.warn("[Dock] Failed to parse cursorpos:", txt)
                        }
                        pendingAddr = ""
                    }
                }
            }

            // Pitch entre slots: tamaño efectivo de un slot + spacing efectivo.
            readonly property int _cellPitch: (screenScope._effectiveIconSize + 8) + screenScope._effectiveIconSpacing

            // Commit reorder: reescribe DockConfig.pinnedApps con el nuevo orden.
            // Recibe appIds capturados en el momento del drop para evitar race
            // conditions donde dockItems se re-evalúa y los índices cambian.
            function _commitReorder(srcId, tgtId) {
                if (!srcId || !tgtId || srcId === tgtId) return
                var ids = (DockConfig.pinnedApps || []).slice()
                if (DockConfig.showLauncherButton && ids.indexOf("__launcher__") < 0 && (srcId === "__launcher__" || tgtId === "__launcher__")) {
                    if (DockConfig.launcherPosition === "end") ids.push("__launcher__")
                    else ids.unshift("__launcher__")
                }
                var si = ids.indexOf(srcId)
                var ti = ids.indexOf(tgtId)
                if (si < 0 || ti < 0) return
                var moved = ids.splice(si, 1)[0]
                ids.splice(ti, 0, moved)
                DockConfig.pinnedApps = ids
            }

            // Timer de commit a nivel screenScope: sobrevive a la destrucción
            // del delegate arrastrado (que ocurre cuando pinnedApps cambia y el
            // Repeater recicla delegates). Mantenerlo dentro del delegate
            // provocaba race conditions donde el timer moría antes de disparar,
            // dejando el icono fantasma o desapareciéndolo visualmente.
            Timer {
                id: dropCommitTimer
                interval: Math.max(60, Math.round(screenScope._animDragHoverDuration * 0.98))
                repeat: false
                property string srcAppId: ""
                property string tgtAppId: ""
                onTriggered: {
                    var s = srcAppId
                    var t = tgtAppId
                    srcAppId = ""
                    tgtAppId = ""
                    screenScope.dragSnapping = false
                    screenScope.dragSourceIdx = -1
                    screenScope.dragTargetIdx = -1
                    screenScope.dragAxisOffset = 0
                    screenScope.dragPerpOffset = 0
                    screenScope.dragRawPerpDelta = 0
                    screenScope._dragMode = false
                    screenScope._commitReorder(s, t)
                }
            }

            // Modelo de items (pinned + separator + running)
            readonly property var dockItems: {
                if (!root._isReady) return []

                // Leer _appsVer y _dockClientsMap aquí garantiza que este binding se re-evalúa
                // solo ante cambios estructurales (clases/ventanas/workspace), no por cambios de foco o movimiento.
                var _appsVer = AppService.appsVersion
                var _map = root._dockClientsMap
                var items = []
                var seen = ({})
                var localClassCache = ({})

                // 1. Pinned (orden estable según DockConfig.pinnedApps)
                var pinned = DockConfig.pinnedApps || []
                var pinnedItems = []
                for (var i = 0; i < pinned.length; i++) {
                    var id = pinned[i]
                    if (!id || seen[id]) continue
                    if (id === "__launcher__") {
                        if (!DockConfig.showLauncherButton) continue
                        seen[id] = true
                        pinnedItems.push({
                            appId: "__launcher__",
                            isLauncher: true,
                            pinned: true,
                            toplevels: []
                        })
                        continue
                    }
                    if (id.indexOf("__sep__") === 0) {
                        seen[id] = true
                        pinnedItems.push({
                            appId: id,
                            isSeparator: true,
                            isUserSeparator: true,
                            pinned: true,
                            toplevels: []
                        })
                        continue
                    }
                    var app = AppService.appById(id)
                    if (!app) {
                        var lookupCls = id.replace(/^__cls:/, "")
                        if (lookupCls in localClassCache) app = localClassCache[lookupCls]
                        else { app = AppService.appByWindowClass(lookupCls); localClassCache[lookupCls] = app }
                    }
                    var tls = _toplevelsForApp(id, app, _map, localClassCache)
                    
                    seen[id] = true
                    seen[id.toLowerCase()] = true
                    var normId = id.replace(/\.desktop$/i, "").toLowerCase()
                    seen[normId] = true
                    seen["__cls:" + normId] = true
                    if (app && app.id) {
                        seen[app.id] = true
                        seen[app.id.toLowerCase()] = true
                        seen[app.id.replace(/\.desktop$/i, "").toLowerCase()] = true
                        seen["__cls:" + app.id.replace(/\.desktop$/i, "").toLowerCase()] = true
                    }
                    if (app && app.isVirtual && app.startupClass) {
                        var vScLower = app.startupClass.toLowerCase()
                        seen[app.startupClass] = true
                        seen[vScLower] = true
                        seen["__cls:" + vScLower] = true
                    }

                    for (var t = 0; t < tls.length; t++) {
                        var tCls = _clsFromMap(tls[t], _map)
                        if (tCls) {
                            var tClsLower = tCls.toLowerCase()
                            seen[tClsLower] = true
                            seen[tClsLower.replace(/\.desktop$/i, "")] = true
                            seen["__cls:" + tClsLower] = true
                        }
                    }

                    pinnedItems.push({
                        appId: id,
                        app: app,
                        windowClass: id,
                        toplevels: tls,
                        pinned: true
                    })
                }

                if (DockConfig.showLauncherButton && !seen["__launcher__"]) {
                    seen["__launcher__"] = true
                    var fallbackLauncher = {
                        appId: "__launcher__",
                        isLauncher: true,
                        pinned: true,
                        toplevels: []
                    }
                    if (DockConfig.launcherPosition === "end") {
                        pinnedItems.push(fallbackLauncher)
                    } else {
                        pinnedItems.unshift(fallbackLauncher)
                    }
                }

                // Stacks de DockConfig
                var stacks = DockConfig.dockStacks || []
                for (var si = 0; si < stacks.length; si++) {
                    var st = stacks[si]
                    if (!st || !st.id) continue
                    var stId = "__stack:" + st.id
                    if (seen[stId]) continue
                    seen[stId] = true
                    pinnedItems.push({
                        appId: stId,
                        isStack: true,
                        stackData: st,
                        pinned: true,
                        toplevels: []
                    })
                }
                var pinnedCount = pinnedItems.length

                // 2. Running no fijadas (omitido si !DockConfig.showUnpinnedApps)
                var running = []
                if (DockConfig.showUnpinnedApps) {
                    for (var j = 0; j < _wsToplevels.length; j++) {
                        var tl = _wsToplevels[j]
                        var ident = _identFromMap(tl, _map)
                        if (!ident.cls) {
                            if (root._clientsMapLoaded) continue
                        }

                        var matched = localClassCache[ident.cls]
                        if (typeof matched === "undefined") {
                            matched = AppService.appByWindowClass(ident.cls, ident.title)
                            localClassCache[ident.cls] = matched
                        }
                        var key = (matched && matched.id) ? matched.id : ("__cls:" + ident.cls.toLowerCase())
                        var normKey = key.replace(/\.desktop$/i, "").toLowerCase()
                        var clsKey = ident.cls.toLowerCase()

                        if (seen[key] || seen[normKey] || seen[clsKey] || seen["__cls:" + clsKey]) continue
                        seen[key] = true
                        seen[normKey] = true
                        seen[clsKey] = true
                        seen["__cls:" + clsKey] = true

                        running.push({
                            appId: key,
                            app: matched,
                            windowClass: ident.cls,
                            windowTitle: ident.title,
                            toplevels: _toplevelsForApp(key, matched, _map, localClassCache),
                            pinned: false
                        })
                    }
                }

                // Separador: siempre presente cuando hay pinned items.
                var sepItem = (pinnedCount > 0) ? { appId: "__sep__", isSeparator: true, pinned: false } : null

                if (DockConfig.invertOrder) {
                    for (var k = 0; k < running.length; k++) items.push(running[k])
                    if (sepItem) items.push(sepItem)
                    for (var i2 = 0; i2 < pinnedItems.length; i2++) items.push(pinnedItems[i2])
                } else {
                    for (var i3 = 0; i3 < pinnedItems.length; i3++) items.push(pinnedItems[i3])
                    if (sepItem) items.push(sepItem)
                    for (var k2 = 0; k2 < running.length; k2++) items.push(running[k2])
                }
                return items
            }

            function _toplevelsForApp(appId, appObj, map, localClassCache) {
                var out = []
                if (!appId) return out
                var appIdClean = appId.toLowerCase().replace(/\.desktop$/i, "").replace(/^__cls:/, "")
                var objIdClean = appObj && appObj.id ? appObj.id.toLowerCase().replace(/\.desktop$/i, "") : ""
                var objScClean = appObj && appObj.startupClass ? appObj.startupClass.toLowerCase().replace(/\.desktop$/i, "") : ""

                for (var i = 0; i < _wsToplevels.length; i++) {
                    var tl = _wsToplevels[i]
                    var cls = _clsFromMap(tl, map)
                    if (!cls) continue
                    var clsClean = cls.toLowerCase().replace(/\.desktop$/i, "")

                    // 1. Direct match with class vs appId, appObj.id, or startupClass
                    if (clsClean === appIdClean || (objIdClean && clsClean === objIdClean) || (objScClean && clsClean === objScClean)) {
                        out.push(tl)
                        continue
                    }

                    // 2. AppService desktop entry match
                    var matched = localClassCache ? localClassCache[cls] : undefined
                    if (typeof matched === "undefined") {
                        matched = AppService.appByWindowClass(cls)
                        if (localClassCache) localClassCache[cls] = matched
                    }
                    if (matched) {
                        var mIdClean = (matched.id || "").toLowerCase().replace(/\.desktop$/i, "")
                        if (mIdClean && (mIdClean === appIdClean || (objIdClean && mIdClean === objIdClean))) {
                            out.push(tl)
                            continue
                        }
                    }
                }
                return out
            }

            // Cantidad total de items pinned
            readonly property int _pinnedCount: {
                var n = 0
                for (var i = 0; i < dockItems.length; i++) {
                    var it = dockItems[i]
                    if (it && it.pinned && !it.isSeparator && !it.isStack) n++
                }
                return n
            }

            readonly property int _pinnedIndexStart: {
                for (var i = 0; i < dockItems.length; i++) {
                    var it = dockItems[i]
                    if (it && it.pinned && !it.isSeparator && !it.isStack) return i
                }
                return 0
            }

            readonly property int _pinnedIndexEnd: {
                for (var i = dockItems.length - 1; i >= 0; i--) {
                    var it = dockItems[i]
                    if (it && it.pinned && !it.isSeparator && !it.isStack) return i
                }
                return -1
            }

            readonly property var _virtualWindowIds: ["qs-config", "qs-shortcuts-viewer"]

            function _matchVirtualIdent(cls, initCls, title) {
                for (var i = 0; i < _virtualWindowIds.length; i++) {
                    var vid = _virtualWindowIds[i]
                    if (title === vid || cls === vid || initCls === vid) {
                        return { cls: vid, title: vid }
                    }
                }
                return null
            }

            // Retorna {cls, title} donde cls es el mejor identificador
            // disponible: class → initialClass → título. Solo cls="" cuando
            // la address no existe en _clientsMap (proceso muerto).
            function _identFromMap(tl, map) {
                var addr = (tl.address || "")
                if (addr && !addr.startsWith("0x")) addr = "0x" + addr
                var fresh = map ? map[addr] : null
                if (fresh) {
                    var cls = fresh["class"] ? fresh["class"].toString() : ""
                    var initCls = fresh["initialClass"] ? fresh["initialClass"].toString() : ""
                    var title = fresh["title"] ? fresh["title"].toString() : ""
                    var virt = _matchVirtualIdent(cls, initCls, title)
                    if (virt) return virt
                    // Prioridad: class → initialClass → título (apps Java/Minecraft
                    // con mods no setean class ni initialClass).
                    var best = cls || initCls || title
                    return { cls: best, title: title }
                }
                // Si _clientsMap ya cargó y la address no está, el proceso murió
                // aunque Hyprland.toplevels no lo haya purgado. No caer al
                // fallback de lastIpcObject — eso causaría fantasmas vivos.
                if (addr && root._clientsMapLoaded) return { cls: "", title: "" }
                var ipc = tl.lastIpcObject
                var iCls = (ipc && ipc["class"]) ? ipc["class"].toString() : ""
                var iInitCls = (ipc && ipc["initialClass"]) ? ipc["initialClass"].toString() : ""
                var iTitle = (ipc && ipc["title"]) ? ipc["title"].toString() : (tl.title || "")
                var iVirt = _matchVirtualIdent(iCls, iInitCls, iTitle)
                if (iVirt) return iVirt
                return { cls: iCls || iInitCls || iTitle, title: iTitle }
            }

            // Compat wrapper: retorna solo la class/ident string.
            function _clsFromMap(tl, map) {
                return _identFromMap(tl, map).cls
            }



            // Presupuesto de pantalla y auto-escalado proporcional (macOS floor 20px)
            // Incluye _closingItems para que el tamaño no cambie hasta que el ghost termine.
            // Excluye el separador del conteo — su espacio se maneja aparte via _showSep.
            readonly property int _runningCount: {
                var n = 0
                for (var i = 0; i < dockItems.length; i++)
                    if (!dockItems[i].isSeparator) n++
                return n + _closingItems.length
            }

            // El separador se muestra cuando hay pinned Y running apps reales.
            // Los ghosts (closing items) SÍ cuentan para _showSep: mientras animan
            // su salida, el separador sigue ocupando espacio en _contentLen → evita
            // que _animLen se reduzca antes de que el ghost termine, lo que causaba
            // un shrink prematuro que descentraba el dock visualmente.
            readonly property bool _showSep: {
                var hasPinned = false
                var hasRunning = false
                for (var i = 0; i < dockItems.length; i++) {
                    if (dockItems[i].isSeparator) continue
                    if (dockItems[i].pinned) hasPinned = true
                    else hasRunning = true
                }
                // Ghosts no fijados todavía visibles → contar como running
                if (!hasRunning) {
                    for (var c = 0; c < _closingItems.length; c++) {
                        if (!_closingItems[c].pinned) { hasRunning = true; break }
                    }
                }
                return hasPinned && hasRunning
            }

            readonly property int _barVisualHeight: BarStyleConfig.effectiveBarStyle === "floating"
                ? (BarStyleConfig.barHeight + (BarStyleConfig.effectiveFloatingMargin * 2))
                : BarStyleConfig.barHeight
            readonly property int _topBarClearance: (!BarStyleConfig.autoHide && BarStyleConfig.barPosition === "top") ? _barVisualHeight : 0
            readonly property int _bottomBarClearance: (!BarStyleConfig.autoHide && BarStyleConfig.barPosition === "bottom") ? _barVisualHeight : 0
            // Alineación con ventanas tiled estilo SidePanel: reserva de barra + gapsOut en el lado con barra, gapsOut en el opuesto.
            readonly property int _topWinGap: (!BarStyleConfig.autoHide && BarStyleConfig.barPosition === "top")
                ? Math.max(_topBarClearance, BarStyleConfig.effectiveExclusionZone + HyprlandConfig.gapsOut)
                : HyprlandConfig.gapsOut
            readonly property int _bottomWinGap: (!BarStyleConfig.autoHide && BarStyleConfig.barPosition === "bottom")
                ? Math.max(_bottomBarClearance, BarStyleConfig.effectiveExclusionZone + HyprlandConfig.gapsOut)
                : HyprlandConfig.gapsOut

            readonly property int _maxVerticalLen: Math.max(200, ((modelData && modelData.height) ? modelData.height : 1080) - _topBarClearance - _bottomBarClearance)
            readonly property int _maxHorizontalLen: Math.max(200, Math.round((modelData && modelData.width) ? modelData.width : 1920))
            readonly property int _horizGapTotal: Math.max(0, HyprlandConfig.gapsOut * 2)
            readonly property int _vertMaxGapTotal: Math.max(0, (_topWinGap - _topBarClearance) + (_bottomWinGap - _bottomBarClearance))
            readonly property bool _useGapCentering: DockConfig.widthMode === "dynamic" || DockConfig.usesGapSpec(DockConfig.fixedSize)
            readonly property int _verticalCenterOffset: _useGapCentering
                ? Math.round((_topWinGap - _bottomWinGap) / 2)
                : Math.round((_topBarClearance - _bottomBarClearance) / 2)

            readonly property int _maxAvailLen: (_effStyle === "panel")
                ? (isHorizontal ? _maxHorizontalLen : _maxVerticalLen)
                : (DockConfig.widthMode === "fixed"
                    ? (isHorizontal
                        ? DockConfig.resolveLengthSpec(DockConfig.fixedSize, _maxHorizontalLen, _horizGapTotal, _horizGapTotal)
                        : DockConfig.resolveLengthSpec(DockConfig.fixedSize, _maxVerticalLen, _vertMaxGapTotal, _horizGapTotal))
                    : (isHorizontal
                        ? Math.max(200, _maxHorizontalLen - _horizGapTotal)
                        : Math.max(200, _maxVerticalLen - _vertMaxGapTotal)))

            readonly property var _fitMetrics: DockMag.computeFitMetrics(
                _runningCount,
                _showSep,
                _maxAvailLen,
                _effIconSize,
                DockConfig.iconSpacing,
                DockConfig.minIconSizeFloor
            )
            readonly property int _effectiveIconSize: _fitMetrics.iconSize
            readonly property int _effectiveIconSpacing: _fitMetrics.iconSpacing
            readonly property bool _isOverflowingFloor: _fitMetrics.overflows

            // Dimensiones efectivas del dock (overlap check + render)
            readonly property int _pad: Math.max(4, Math.round(_effectiveIconSpacing * 0.5))
            readonly property int _itemH: _effectiveIconSize + 8
            readonly property int _sepSize: Math.max(2, Math.round(_effectiveIconSpacing * 0.5))
            readonly property int _contentLen: DockMag.calcContentLen(_runningCount, _showSep, _effectiveIconSize, _effectiveIconSpacing)

            readonly property int _dynLen: (_effStyle === "panel" || DockConfig.widthMode === "fixed")
                ? _maxAvailLen
                : Math.min(_contentLen, _maxAvailLen)

            // Scroll fallback cuando aún al piso de 20px hay overflow
            readonly property int _overflowExcess: Math.max(0, _contentLen - _maxAvailLen)
            property real _rawScrollOffset: 0
            readonly property real _scrollOffset: _isOverflowingFloor
                ? Math.max(0, Math.min(_overflowExcess, _rawScrollOffset))
                : 0
            property real _animatedScrollOffset: _scrollOffset
            Behavior on _animatedScrollOffset {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && screenScope._isOverflowingFloor
                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
            }
            on_OverflowExcessChanged: {
                if (!_isOverflowingFloor) {
                    _rawScrollOffset = 0
                } else if (_rawScrollOffset > _overflowExcess) {
                    _rawScrollOffset = _overflowExcess
                }
            }

            // Magnificación macOS (efecto onda parabólica)
            property real _mouseCoordFromCenter: 0
            property bool _isHoveringDock: false
            property int pressedIndex: -1
            readonly property int _baseThick: screenScope._itemH + 6
            readonly property int _extraHeadroom: Math.round((_effectiveIconSize + 8) * (DockConfig.macosScale - 1.0)) + 48
            readonly property int _thick: _baseThick + (DockConfig.macosAnimation ? screenScope._extraHeadroom : 0)
            readonly property real _iconTargetScale: DockConfig.macosAnimation ? Math.max(1.0, DockConfig.macosScale) : 1.0
            readonly property int _baselineMargin: Math.round((screenScope._baseThick - screenScope._itemH) / 2)
            readonly property int _maxVisualIconReach: _baselineMargin + Math.round((_effectiveIconSize + 8) * _iconTargetScale)
            readonly property int _maxHitHeadroom: Math.max(0, _maxVisualIconReach - _baseThick)

            readonly property int _previewBaseOffset: screenScope._effEdgeGap + screenScope._baseThick + 6
            readonly property int _previewHoverOffset: Math.max(
                _previewBaseOffset,
                screenScope._effEdgeGap + _baselineMargin + Math.round((_effectiveIconSize + 8) * _iconTargetScale) + 6
            )
            readonly property int _previewOffset: (DockConfig.macosAnimation && screenScope._isHoveringDock && !previewMenu.isMenuMode)
                ? _previewHoverOffset
                : _previewBaseOffset

            readonly property real _magHoverTarget: (DockConfig.macosAnimation && (_isHoveringDock || dragActive) && !previewMenu.isMenuMode) ? 1.0 : 0.0
            property real _magHoverProgress: _magHoverTarget
            Behavior on _magHoverProgress {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            readonly property var _magData: DockMag.computeMagData({
                items: screenScope.visibleItems,
                isHorizontal: screenScope.isHorizontal,
                effectiveIconSize: screenScope._effectiveIconSize,
                effectiveIconSpacing: screenScope._effectiveIconSpacing,
                showSep: screenScope._showSep,
                sepSize: screenScope._sepSize,
                macosAnimation: DockConfig.macosAnimation,
                macosSpread: DockConfig.macosSpread,
                macosScale: DockConfig.macosScale,
                magHoverProgress: screenScope._magHoverProgress,
                maxHorizontalLen: screenScope._maxHorizontalLen,
                maxVerticalLen: screenScope._maxVerticalLen,
                baseThick: screenScope._baseThick,
                animLen: screenScope._animLen,
                dynLen: screenScope._dynLen,
                isOverflowingFloor: screenScope._isOverflowingFloor,
                pad: screenScope._pad,
                animatedScrollOffset: screenScope._animatedScrollOffset,
                mouseCoordFromCenter: screenScope._mouseCoordFromCenter
            })

            // Longitud animada con timing diferenciado por dirección
            // Grow (apertura): _animLen sube de inmediato → el fondo se expande
            //   antes de que el icono empiece a aparecer (50ms después, via _spawnDelayTimer).
            // Shrink (cierre): _animLen baja 50ms DESPUÉS de que el ghost termina de animar
            //   y es purgado → el reflow de iconos y el encogimiento del fondo ocurren
            //   con un leve offset perceptible respecto al fin de la animación del icono.
            // Durante _settled=false: sin delay (convergencia inicial sin artefactos).
            property real _targetAnimLen: _dynLen
            property real _animLen: _dynLen   // binding solo para valor inicial

            Component.onCompleted: {
                // Romper el binding sin animar (delta = 0). A partir de aquí,
                // on_DynLenChanged maneja todos los updates de forma direction-aware.
                var v = _dynLen
                _targetAnimLen = v
                _animLen = v
                _settledPos = screenScope._effPosition
                _posReady = true
                if (!_screenEnabled) {
                    _aActive = false
                    _bActive = false
                }
            }

            on_DynLenChanged: {
                if (!_settled || !isFullyShown) {
                    // Antes del settle o si el dock no está completamente visible: aplicar directo, sin delay.
                    _animLenShrinkTimer.stop()
                    _targetAnimLen = _dynLen
                    _animLen = _dynLen
                    return
                }
                if (_dynLen > _targetAnimLen) {
                    // Grow: inmediato. Cancela cualquier shrink pendiente.
                    _animLenShrinkTimer.stop()
                    _targetAnimLen = _dynLen
                    _animLen = _dynLen
                } else if (_dynLen < _targetAnimLen) {
                    // Shrink: espera 50ms → reflow + shrink del fondo juntos
                    _targetAnimLen = _dynLen
                    _animLenShrinkTimer.pendingLen = _dynLen
                    _animLenShrinkTimer.restart()
                }
            }

            Timer {
                id: _animLenShrinkTimer
                interval: 50
                repeat: false
                property real pendingLen: 0
                onTriggered: screenScope._animLen = pendingLen
            }

            Behavior on _animLen {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && screenScope._settled
                SpringAnimation {
                    spring:  10.00
                    damping: 0.50
                    mass:    1.00
                    epsilon: 1.00
                }
            }

            // Rect del dock en coordenadas globales (para overlap con toplevels)
            // Incluye edgeGap para que el calculo de overlap sea preciso.
            readonly property rect _dockRect: {
                var monX = (_monitor && _monitor.x !== undefined) ? _monitor.x : 0
                var monY = (_monitor && _monitor.y !== undefined) ? _monitor.y : 0
                var sw = (modelData && modelData.width) ? modelData.width : 1920
                var sh = (modelData && modelData.height) ? modelData.height : 1080
                var thick = _itemH + 8
                var len = screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen
                var gap = screenScope._effEdgeGap
                var horizX = monX + (sw - len) / 2
                if (screenScope._effAlignment === "start") horizX = monX + gap
                else if (screenScope._effAlignment === "end") horizX = monX + sw - len - gap
                var vertY = monY + (sh - len) / 2 + _verticalCenterOffset
                if (screenScope._effAlignment === "start") vertY = monY + _topBarClearance + gap
                else if (screenScope._effAlignment === "end") vertY = monY + sh - _bottomBarClearance - len - gap
                switch (effectivePosition) {
                    case "top":    return Qt.rect(horizX,                monY + gap,               len,   thick)
                    case "bottom": return Qt.rect(horizX,                monY + sh - thick - gap, len,   thick)
                    case "left":   return Qt.rect(monX + gap,            vertY,                   thick, len)
                    case "right":  return Qt.rect(monX + sw - thick - gap, vertY,                 thick, len)
                }
                return Qt.rect(0,0,0,0)
            }

            // Proximidad de ventanas flotantes y rebote de luz ambiental (macOS)
            readonly property real _windowProximityRaw: {
                if (!DockConfig.borderEnabled || DockConfig.borderColorMode === "custom") return 0.0
                // Cortocircuito: costo cero si el dock está oculto por auto-hide
                if (!screenScope._shouldShow) return 0.0

                var tls = screenScope._currentWsToplevels
                if (!tls || tls.length === 0) return 0.0
                var _map = root._clientsMap
                var dr = screenScope._dockRect
                if (dr.width <= 0 || dr.height <= 0) return 0.0

                var maxSenseDist = 180.0
                var minDistance = maxSenseDist
                var floatingCount = 0

                for (var i = 0; i < tls.length; i++) {
                    var t = tls[i]
                    var addr = t.address || ""
                    if (addr && !addr.startsWith("0x")) addr = "0x" + addr
                    var c = _map[addr] || t.lastIpcObject
                    if (!c || !c.at || !c.size || c.at.length < 2 || c.size.length < 2) continue

                    // Solo ventanas flotantes, no fullscreen ni ocultas
                    if (c.fullscreen || !c.floating) continue

                    var wx = c.at[0]
                    var wy = c.at[1]
                    var ww = c.size[0]
                    var wh = c.size[1]
                    if (ww <= 0 || wh <= 0) continue

                    floatingCount++

                    var dx = 0
                    if (dr.x > wx + ww) dx = dr.x - (wx + ww)
                    else if (wx > dr.x + dr.width) dx = wx - (dr.x + dr.width)

                    var dy = 0
                    if (dr.y > wy + wh) dy = dr.y - (wy + wh)
                    else if (wy > dr.y + dr.height) dy = wy - (dr.y + dr.height)

                    var dist = Math.sqrt(dx * dx + dy * dy)
                    if (dist < minDistance) {
                        minDistance = dist
                        if (minDistance <= 0) break
                    }
                }

                if (floatingCount === 0 || minDistance >= maxSenseDist) return 0.0
                return Math.max(0.0, Math.min(1.0, 1.0 - (minDistance / maxSenseDist)))
            }

            property real _windowProximity: _windowProximityRaw
            Behavior on _windowProximity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
            }

            readonly property bool _dockBorderIsGradient: DockConfig.borderEnabled
                && DockConfig.borderGradientEnabled
                && DockConfig.borderColorMode !== "ambient"

            function _resolveDockBorderColor(customColor, accentKey, fallbackColor, prox) {
                if (!DockConfig.borderEnabled) return "transparent"
                var mode = DockConfig.borderColorMode || "ambient"
                if (mode === "custom") return customColor
                if (mode === "accent") {
                    var acc = Theme[accentKey] || fallbackColor
                    var a = Math.min(1.0, (Theme.isDark ? 0.35 : 0.45) + 0.30 * prox)
                    return Qt.rgba(acc.r, acc.g, acc.b, a)
                }
                var baseH = Math.max(0, Theme.accent.hsvHue)
                var baseS = Math.max(0.08, Math.min(0.35, Theme.accent.hsvSaturation))
                var baseV = Math.min(1.0, (Theme.isDark ? 0.85 : 0.92) + 0.15 * prox)
                var baseA = Math.min(1.0, (Theme.isDark ? 0.22 : 0.35) + 0.28 * prox)
                return Qt.hsva(baseH, baseS, baseV, baseA)
            }

            readonly property color _dockBorderColor: _resolveDockBorderColor(
                DockConfig.customBorderColor,
                DockConfig.borderAccentColor1 || "color1",
                Theme.accent,
                screenScope._windowProximity
            )

            readonly property color _dockBorderColor1: _resolveDockBorderColor(
                DockConfig.customBorderColor,
                DockConfig.borderAccentColor1 || "color1",
                Theme.accent,
                screenScope._windowProximity
            )

            readonly property color _dockBorderColor2: _resolveDockBorderColor(
                DockConfig.customBorderColor2,
                DockConfig.borderAccentColor2 || "color2",
                Theme.color2,
                screenScope._windowProximity
            )

            // Auto-hide inteligente
            property bool _hovered: false
            // Hide condicional al workspace ACTIVO solamente, usando datos
            // frescos de root._clientsMap (lastIpcObject es unreliable).
            //   • cualquier tiled en current ws → ocultar
            //   • flotante que solapa _dockRect → ocultar
            //   • 0 ventanas o todas flotantes lejos → mostrar
            readonly property bool _rawOverlap: {
                var _map = root._clientsMap
                for (var i = 0; i < _currentWsToplevels.length; i++) {
                    var t = _currentWsToplevels[i]
                    var addr = t.address || ""
                    if (addr && !addr.startsWith("0x")) addr = "0x" + addr
                    var c = _map[addr] || t.lastIpcObject
                    if (!c) continue
                    var floating = !!c.floating
                    if (!floating) return true
                    var at = c.at
                    var sz = c.size
                    if (!at || !sz || at.length < 2 || sz.length < 2) continue
                    var r = Qt.rect(at[0], at[1], sz[0], sz[1])
                    if (r.x + r.width  > _dockRect.x && r.x < _dockRect.x + _dockRect.width
                     && r.y + r.height > _dockRect.y && r.y < _dockRect.y + _dockRect.height)
                        return true
                }
                return false
            }

            // Debounce de confirmación de overlap: evita que ventanas recién creadas
            // (ej. flotantes como ConfigApp) provoquen un hide-and-show rápido mientras
            // hyprctl clients -j lee su geometría y floating status real.
            property bool _stableOverlap: _rawOverlap

            Timer {
                id: _overlapDebounceTimer
                interval: 100
                repeat: false
                onTriggered: screenScope._stableOverlap = screenScope._rawOverlap
            }

            on_RawOverlapChanged: {
                if (_rawOverlap) {
                    _overlapDebounceTimer.restart()
                } else {
                    _overlapDebounceTimer.stop()
                    _stableOverlap = false
                }
            }

            // Slide & Visibility
            readonly property bool _shouldShow: root._isReady && screenScope._screenEnabled && !screenScope._hasFullscreenWindow && !WallpaperConfig.selectorActive && !WallpaperConfig.selectorExiting && !DockConfig.forceHidden && (!screenScope._effAutoHide || _hovered || !_stableOverlap || previewMenu.active || stackPopup.active)

            Connections {
                target: WallpaperConfig
                function onSelectorActiveChanged() {
                    if (WallpaperConfig.selectorActive) {
                        screenScope._hovered = false
                        screenScope.isEdgeSensorHovered = false
                        screenScope.isDockHovered = false
                        if (previewMenu.active) previewMenu.active = false
                    }
                }
                function onSelectorExitingChanged() {
                    if (WallpaperConfig.selectorExiting) {
                        screenScope._hovered = false
                        screenScope.isEdgeSensorHovered = false
                        screenScope.isDockHovered = false
                        if (previewMenu.active) previewMenu.active = false
                    }
                }
            }
            readonly property real _hideTarget: -(screenScope._baseThick + screenScope._effEdgeGap + 8)
            property real _slide: screenScope._shouldShow ? 0 : _hideTarget
            Behavior on _slide {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation {
                    duration: screenScope._animSlideResizeDuration
                    easing.type: Easing.OutCubic
                }
            }

            property bool isDockHovered: false
            property bool isEdgeSensorHovered: false

            // Retardo de dwell/debounce para multimonitor (evita aperturas accidentales al cruzar entre pantallas)
            readonly property int _effectiveDwellInterval: {
                if (Quickshell.screens.length > 1 && screenScope._effAutoHide) {
                    return Math.max(0, DockConfig.multiMonitorDebounce)
                }
                return 0
            }

            function _activateHover() {
                hideDebounce.stop()
                revealGuard.restart()
                screenScope._hovered = true
            }

            Timer {
                id: edgeDwellTimer
                interval: screenScope._effectiveDwellInterval
                repeat: false
                onTriggered: {
                    var fMon = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : ""
                    var isThisMon = !fMon || fMon === ((screenScope.modelData && screenScope.modelData.name) ? screenScope.modelData.name : "")
                    if (screenScope.isEdgeSensorHovered && isThisMon) {
                        screenScope._activateHover()
                    }
                }
            }

            Timer {
                id: hideDebounce
                interval: 400
                repeat: false
                onTriggered: {
                    if (!screenScope.dragActive && !screenScope.dragSnapping) {
                        screenScope._hovered = false
                    }
                }
            }

            Connections {
                target: DockConfig
                function onPinnedAppsChanged() {
                    if (screenScope.dragActive && !dropCommitTimer.running) {
                        screenScope._resetDragState()
                    }
                }
                function onForceHiddenChanged() {
                    if (DockConfig.forceHidden) {
                        edgeDwellTimer.stop()
                        hideDebounce.stop()
                        revealGuard.stop()
                        screenScope._hovered = false
                        screenScope.isEdgeSensorHovered = false
                        screenScope.isDockHovered = false
                        screenScope._isHoveringDock = false
                        if (previewMenu.active) previewMenu.active = false
                    }
                }
            }

            // Cuando el popup se cierra, reiniciar el hideDebounce si el cursor NO está sobre el dock.
            Connections {
                target: previewMenu
                function onActiveChanged() {
                    if (!previewMenu.active) {
                        if (!screenScope.isDockHovered && !screenScope.isEdgeSensorHovered) {
                            hideDebounce.restart()
                        } else {
                            hideDebounce.stop()
                            screenScope._hovered = true
                        }
                    }
                }
            }

            // Si el foco de monitor pasa a otra pantalla, cancelar aperturas pendientes y ocultar si estaba abierto por hover
            Connections {
                target: HyprlandEvents
                function onFocusedMonChanged() {
                    var currentMon = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : ""
                    if (currentMon && currentMon !== ((screenScope.modelData && screenScope.modelData.name) ? screenScope.modelData.name : "")) {
                        edgeDwellTimer.stop()
                        if (screenScope._hovered && !previewMenu.active) {
                            screenScope.isEdgeSensorHovered = false
                            hideDebounce.restart()
                        }
                    }
                }
            }

            // Bloquea el debounce durante la animación de slide-in (slide duration + buffer).
            Timer {
                id: revealGuard
                interval: Math.max(100, Math.round(screenScope._animSlideResizeDuration * 1.5))
                repeat: false
                onTriggered: {
                    // Al terminar la animación de apertura, si el mouse ya no está en el dock ni en el sensor, ocultar
                    if (!screenScope.isDockHovered && !screenScope.isEdgeSensorHovered && !previewMenu.active) {
                        hideDebounce.restart()
                    }
                }
            }

            // Dual Loaders para Transición Limpia de Posición
            property bool _posReady: false
            property string _settledPos: ""
            property bool _hadPositionChange: false
            property bool _aActive: true
            property bool _bActive: false
            property string _activeSlot: "a"

            function _triggerPositionTransition(nextPos) {
                if (!_posReady || !_screenEnabled) return
                if (!nextPos || nextPos === _settledPos) return
                _settledPos = nextPos
                _hadPositionChange = true

                var outgoingSlot = _activeSlot
                var incomingSlot = (outgoingSlot === "a") ? "b" : "a"
                _activeSlot = incomingSlot

                if (incomingSlot === "b") {
                    _bActive = false
                    _bActive = true
                } else {
                    _aActive = false
                    _aActive = true
                }

                Qt.callLater(() => {
                    var outLoader = (outgoingSlot === "a") ? dockLoaderA : dockLoaderB
                    if (outLoader.item && !outLoader.item._exiting) {
                        outLoader.item.startExitAnimation()
                    } else {
                        if (outgoingSlot === "a") screenScope._aActive = false
                        else screenScope._bActive = false
                    }
                })
            }

            on_EffPositionChanged: _triggerPositionTransition(screenScope._effPosition)

            on_ScreenEnabledChanged: {
                if (!_screenEnabled) {
                    _aActive = false
                    _bActive = false
                } else {
                    _settledPos = screenScope._effPosition
                    _activeSlot = "a"
                    _aActive = true
                    _bActive = false
                }
            }

            // Componente Reutilizable de Superficie de Dock
            Component {
                id: dockSurfaceComponent

                Item {
                    id: surfaceRoot

                    property string myPosition: screenScope._effPosition
                    readonly property bool isHorizontal: myPosition === "bottom" || myPosition === "top"
                    property bool _exiting: false
                    readonly property real _offscreenTarget: -(screenScope._baseThick + screenScope._effEdgeGap + 30)
                    property real _hiddenFactor: 0.0
                    readonly property real _posOffset: _offscreenTarget * _hiddenFactor
                    readonly property real _effectiveSlide: screenScope._slide + _posOffset

                    NumberAnimation {
                        id: entryPosAnim
                        target: surfaceRoot
                        property: "_hiddenFactor"
                        to: 0.0
                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 280 : 0
                        easing.type: Easing.OutCubic
                        onFinished: {
                            if (!surfaceRoot._exiting) surfaceRoot._hiddenFactor = 0.0
                        }
                    }

                    NumberAnimation {
                        id: exitPosAnim
                        target: surfaceRoot
                        property: "_hiddenFactor"
                        to: 1.0
                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 240 : 0
                        easing.type: Easing.InCubic
                        onFinished: {
                            surfaceRoot._hiddenFactor = 1.0
                            if (dockLoaderA.item === surfaceRoot) screenScope._aActive = false
                            else if (dockLoaderB.item === surfaceRoot) screenScope._bActive = false
                        }
                    }

                    function startExitAnimation() {
                        if (_exiting) return
                        _exiting = true
                        entryPosAnim.stop()
                        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                            _hiddenFactor = 1.0
                            if (dockLoaderA.item === surfaceRoot) screenScope._aActive = false
                            else if (dockLoaderB.item === surfaceRoot) screenScope._bActive = false
                            return
                        }
                        exitPosAnim.from = _hiddenFactor
                        exitPosAnim.to = 1.0
                        exitPosAnim.restart()
                    }

                    Component.onCompleted: {
                        myPosition = screenScope._effPosition // Snapshot inmutable al instanciar
                        if (screenScope._hadPositionChange) {
                            if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                                _hiddenFactor = 0.0
                            } else {
                                _hiddenFactor = 1.0
                                entryPosAnim.from = 1.0
                                entryPosAnim.to = 0.0
                                entryPosAnim.restart()
                            }
                        }
                    }

                    // Edge sensor invisible
                    LazyLoader {
                        id: edgeSensorLoader
                        active: root._isReady && screenScope._screenEnabled && !screenScope._hasFullscreenWindow && !WallpaperConfig.selectorActive && !DockConfig.forceHidden && screenScope._effAutoHide && DockConfig.enabled && screenScope.visibleItems.length > 0 && !surfaceRoot._exiting

                        PanelWindow {
                            id: edgeSensor
                            screen: screenScope.modelData
                            visible: true
                            color: "transparent"
                            WlrLayershell.namespace: "qs-dock-edge"
                            WlrLayershell.exclusiveZone: 0
                            exclusionMode: ExclusionMode.Ignore

                            anchors.top:    surfaceRoot.myPosition === "top"    || !surfaceRoot.isHorizontal
                            anchors.bottom: surfaceRoot.myPosition === "bottom" || !surfaceRoot.isHorizontal
                            anchors.left:   surfaceRoot.myPosition === "left"   || surfaceRoot.isHorizontal
                            anchors.right:  surfaceRoot.myPosition === "right"  || surfaceRoot.isHorizontal

                            implicitWidth:  surfaceRoot.isHorizontal ? 0 : Math.max(4, screenScope._effEdgeGap + 4)
                            implicitHeight: surfaceRoot.isHorizontal ? Math.max(4, screenScope._effEdgeGap + 4) : 0

                            onVisibleChanged: {
                                if (!visible) {
                                    screenScope.isEdgeSensorHovered = false
                                    edgeDwellTimer.stop()
                                }
                            }
                            Component.onDestruction: {
                                screenScope.isEdgeSensorHovered = false
                                edgeDwellTimer.stop()
                            }

                            Item {
                                id: edgeHoverItem
                                width:  surfaceRoot.isHorizontal ? Math.max(screenScope._thick, (screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen) + 24) : parent.width
                                height: surfaceRoot.isHorizontal ? parent.height : Math.max(screenScope._thick, (screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen) + 24)
                                anchors.horizontalCenter: (surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? parent.horizontalCenter : undefined
                                anchors.left: (surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? parent.left : undefined
                                anchors.leftMargin: (surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? screenScope._effEdgeGap : 0
                                anchors.right: (surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? parent.right : undefined
                                anchors.rightMargin: (surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? screenScope._effEdgeGap : 0
                                anchors.verticalCenter:   (!surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? parent.verticalCenter : undefined
                                anchors.verticalCenterOffset: (!surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? screenScope._verticalCenterOffset : 0
                                anchors.top: (!surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? parent.top : undefined
                                anchors.topMargin: (!surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? (screenScope._topBarClearance + screenScope._effEdgeGap) : 0
                                anchors.bottom: (!surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? parent.bottom : undefined
                                anchors.bottomMargin: (!surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? (screenScope._bottomBarClearance + screenScope._effEdgeGap) : 0

                                HoverHandler {
                                    id: edgeHoverHandler
                                    onHoveredChanged: {
                                        screenScope.isEdgeSensorHovered = hovered
                                        if (hovered) {
                                            hideDebounce.stop()
                                            if (screenScope._hovered || screenScope._effectiveDwellInterval <= 0) {
                                                screenScope._activateHover()
                                            } else {
                                                edgeDwellTimer.restart()
                                            }
                                        } else {
                                            edgeDwellTimer.stop()
                                            if (!screenScope.isDockHovered && !revealGuard.running && !previewMenu.active)
                                                hideDebounce.restart()
                                        }
                                    }
                                }
                            }

                            mask: Region {
                                item: edgeHoverItem
                            }
                        }
                    }

                    // Dock principal
                    PanelWindow {
                        id: dockWin
                        screen: screenScope.modelData
                        visible: root._isReady && screenScope._screenEnabled && !screenScope._hasFullscreenWindow && screenScope.visibleItems.length > 0
                        color: "transparent"
                        WlrLayershell.namespace: "qs-dock"
                        WlrLayershell.layer: WlrLayer.Top
                        exclusionMode: screenScope._effAutoHide ? ExclusionMode.Ignore : ExclusionMode.Normal
                        WlrLayershell.exclusiveZone: {
                            if (surfaceRoot._exiting || screenScope._hasFullscreenWindow) return 0
                            if (screenScope._effAutoHide) return 0
                            if (WallpaperConfig.selectorActive || WallpaperConfig.selectorExiting || DockConfig.forceHidden) return 0
                            return screenScope._baseThick + screenScope._effEdgeGap
                        }
                        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                        anchors.top:    surfaceRoot.myPosition === "top"    || !surfaceRoot.isHorizontal
                        anchors.bottom: surfaceRoot.myPosition === "bottom" || !surfaceRoot.isHorizontal
                        anchors.left:   surfaceRoot.myPosition === "left"   || surfaceRoot.isHorizontal
                        anchors.right:  surfaceRoot.myPosition === "right"  || surfaceRoot.isHorizontal

                        implicitWidth:  surfaceRoot.isHorizontal ? (screenScope.modelData ? screenScope.modelData.width : 1920) : screenScope._thick
                        implicitHeight: surfaceRoot.isHorizontal ? screenScope._thick : (screenScope.modelData ? screenScope.modelData.height : 1080)

                        mask: Region {
                            item: dockHitArea
                        }

                        WlrLayershell.margins.bottom: surfaceRoot.myPosition === "bottom" ? Math.round(screenScope._effEdgeGap + surfaceRoot._effectiveSlide) : 0
                        WlrLayershell.margins.top:    surfaceRoot.myPosition === "top"    ? Math.round(screenScope._effEdgeGap + surfaceRoot._effectiveSlide) : 0
                        WlrLayershell.margins.left:   surfaceRoot.myPosition === "left"   ? Math.round(screenScope._effEdgeGap + surfaceRoot._effectiveSlide) : 0
                        WlrLayershell.margins.right:  surfaceRoot.myPosition === "right"  ? Math.round(screenScope._effEdgeGap + surfaceRoot._effectiveSlide) : 0

                        onVisibleChanged: {
                            if (!visible) screenScope.isDockHovered = false
                        }
                        Component.onDestruction: {
                            screenScope.isDockHovered = false
                        }

                        // Contenedor interactivo unificado
                        Item {
                            id: dockHitArea
                            anchors.horizontalCenter: (surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? parent.horizontalCenter : undefined
                            anchors.verticalCenter:   (!surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? parent.verticalCenter : undefined
                            anchors.verticalCenterOffset: (!surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? screenScope._verticalCenterOffset : 0
                            anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : ((!surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? parent.bottom : undefined)
                            anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : ((!surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? parent.top : undefined)
                            anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : ((surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? parent.left : undefined)
                            anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : ((surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? parent.right : undefined)
                            anchors.leftMargin:   (surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? screenScope._effEdgeGap : 0
                            anchors.rightMargin:  (surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? screenScope._effEdgeGap : 0
                            anchors.topMargin:    (!surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? (screenScope._topBarClearance + screenScope._effEdgeGap) : 0
                            anchors.bottomMargin: (!surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? (screenScope._bottomBarClearance + screenScope._effEdgeGap) : 0

                            readonly property real _extraHitHeadroom: (DockConfig.macosAnimation && (screenScope._magHoverProgress > 0.01 || screenScope.dragActive))
                                ? Math.round((screenScope._maxHitHeadroom + (screenScope.dragActive ? 18 : 0)) * Math.max(screenScope._magHoverProgress, screenScope.dragActive ? 1.0 : 0.0))
                                : 0

                            width:  surfaceRoot.isHorizontal ? card.width : (card.width + _extraHitHeadroom)
                            height: surfaceRoot.isHorizontal ? (card.height + _extraHitHeadroom) : card.height

                            HoverHandler {
                                id: dockHoverHandler

                                function _coordFromScene(pt) {
                                    return surfaceRoot.isHorizontal
                                        ? (pt.x - (dockHitArea.x + dockHitArea.width / 2))
                                        : (pt.y - (dockHitArea.y + dockHitArea.height / 2))
                                }

                                function _perpFromScene(pt) {
                                    return surfaceRoot.isHorizontal
                                        ? (surfaceRoot.myPosition === "bottom" ? (dockWin.height - pt.y) : pt.y)
                                        : (surfaceRoot.myPosition === "right"  ? (dockWin.width - pt.x)  : pt.x)
                                }

                                onPointChanged: {
                                    var perp = _perpFromScene(point.scenePosition)

                                    var maxAllowedReach = screenScope._maxVisualIconReach + (screenScope.dragActive ? 18 : 2)
                                    if (DockConfig.macosAnimation && !screenScope.dragActive && perp > maxAllowedReach) {
                                        if (screenScope._isHoveringDock) {
                                            screenScope._isHoveringDock = false
                                            screenScope.isDockHovered = false
                                            if (!screenScope.isEdgeSensorHovered && !revealGuard.running && !previewMenu.active)
                                                hideDebounce.restart()
                                            if (previewMenu.active)
                                                previewMenu.scheduleClose()
                                        }
                                        return
                                    }

                                    if (!screenScope._isHoveringDock) {
                                        screenScope._isHoveringDock = true
                                        screenScope.isDockHovered = true
                                        hideDebounce.stop()
                                    }

                                    var nextCoord = _coordFromScene(point.scenePosition)
                                    if (screenScope._mouseCoordFromCenter !== nextCoord)
                                        screenScope._mouseCoordFromCenter = nextCoord
                                }
                                onHoveredChanged: {
                                    if (hovered) {
                                        var perp = _perpFromScene(point.scenePosition)
                                        var maxAllowedReach = screenScope._maxVisualIconReach + (screenScope.dragActive ? 18 : 2)
                                        if (DockConfig.macosAnimation && !screenScope.dragActive && perp > maxAllowedReach) {
                                            screenScope._isHoveringDock = false
                                            screenScope.isDockHovered = false
                                            return
                                        }

                                        edgeDwellTimer.stop()
                                        hideDebounce.stop()
                                        revealGuard.stop()
                                        screenScope._hovered = true
                                        screenScope._isHoveringDock = true
                                        screenScope.isDockHovered = true
                                        var nextCoord = _coordFromScene(point.scenePosition)
                                        if (screenScope._mouseCoordFromCenter !== nextCoord)
                                            screenScope._mouseCoordFromCenter = nextCoord
                                    } else {
                                        screenScope._isHoveringDock = false
                                        screenScope.isDockHovered = false
                                        screenScope.pressedIndex = -1
                                        if (!screenScope.isEdgeSensorHovered && !revealGuard.running && !previewMenu.active && !screenScope.dragActive && !screenScope.dragSnapping)
                                            hideDebounce.restart()

                                        if (previewMenu.active)
                                            previewMenu.scheduleClose()
                                    }
                                }
                            }

                            WheelHandler {
                                id: dockScrollWheel
                                enabled: screenScope._isOverflowingFloor
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: (event) => {
                                    if (!screenScope._isOverflowingFloor) {
                                        event.accepted = false
                                        return
                                    }
                                    var delta = Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x)
                                        ? event.angleDelta.y
                                        : event.angleDelta.x
                                    if (delta === 0) {
                                        event.accepted = false
                                        return
                                    }
                                    var step = -(delta / 120.0) * Math.max(24, screenScope._cellPitch * 1.5)
                                    screenScope._rawScrollOffset = Math.max(
                                        0,
                                        Math.min(screenScope._overflowExcess, screenScope._rawScrollOffset + step)
                                    )
                                    event.accepted = true
                                }
                            }

                            // Fondo visual de la barra (tarjeta translúcida con blur)
                            Rectangle {
                                id: card
                                radius: screenScope._effStyle === "panel" ? 0 : DockConfig.radius
                                clip: !DockConfig.macosAnimation
                                color: Qt.hsva(Theme.surface.hsvHue,
                                               Math.min(1, Theme.surface.hsvSaturation * 1.05),
                                               Math.min(1, Theme.surface.hsvValue + 0.1),
                                               screenScope._effBgOpacity)
                                border.width: (DockConfig.borderEnabled && !screenScope._dockBorderIsGradient) ? DockConfig.borderWidth : 0
                                border.color: screenScope._dockBorderColor
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: screenScope._animDragHoverDuration }
                                }
                                Behavior on border.color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 220 }
                                }

                                readonly property real _extraCardLen: (DockConfig.macosAnimation && screenScope._magData) ? Math.round(screenScope._magData.totalExpansion) : 0
                                readonly property real _maxAxisCardLen: surfaceRoot.isHorizontal ? screenScope._maxHorizontalLen : screenScope._maxVerticalLen
                                width:  surfaceRoot.isHorizontal ? Math.min(_maxAxisCardLen, Math.max(screenScope._baseThick, (screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen) + _extraCardLen)) : screenScope._baseThick
                                height: surfaceRoot.isHorizontal ? screenScope._baseThick : Math.min(_maxAxisCardLen, Math.max(screenScope._baseThick, (screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen) + _extraCardLen))

                                anchors.horizontalCenter: (surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? parent.horizontalCenter : undefined
                                anchors.verticalCenter:   (!surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? parent.verticalCenter : undefined
                                anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : ((!surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? parent.bottom : undefined)
                                anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : ((!surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? parent.top : undefined)
                                anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : ((surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? parent.left : undefined)
                                anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : ((surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? parent.right : undefined)

                                readonly property real _gradAngleRad: ((DockConfig.borderGradientAngle !== undefined ? DockConfig.borderGradientAngle : 90) % 360) * Math.PI / 180.0
                                readonly property real _gradUx: Math.cos(_gradAngleRad)
                                readonly property real _gradUy: Math.sin(_gradAngleRad)

                                Shape {
                                    id: cardBorderGradient
                                    anchors.fill: parent
                                    visible: DockConfig.borderEnabled && screenScope._dockBorderIsGradient

                                    ShapePath {
                                        strokeWidth: 0
                                        strokeColor: "transparent"
                                        fillRule: ShapePath.OddEvenFill
                                        fillGradient: LinearGradient {
                                            x1: (card.width / 2.0) - card._gradUx * (card.width / 2.0)
                                            y1: (card.height / 2.0) - card._gradUy * (card.height / 2.0)
                                            x2: (card.width / 2.0) + card._gradUx * (card.width / 2.0)
                                            y2: (card.height / 2.0) + card._gradUy * (card.height / 2.0)
                                            GradientStop {
                                                position: 0.0
                                                color: screenScope._dockBorderColor1
                                            }
                                            GradientStop {
                                                position: 1.0
                                                color: screenScope._dockBorderColor2
                                            }
                                        }
                                        PathRectangle {
                                            x: 0; y: 0
                                            width: card.width; height: card.height
                                            radius: card.radius
                                        }
                                        PathRectangle {
                                            x: DockConfig.borderWidth; y: DockConfig.borderWidth
                                            width: Math.max(0, card.width - 2 * DockConfig.borderWidth)
                                            height: Math.max(0, card.height - 2 * DockConfig.borderWidth)
                                            radius: Math.max(0, card.radius - DockConfig.borderWidth)
                                        }
                                    }
                                }

                                // Bisel interno de refracción óptica (Liquid Glass)
                                Shape {
                                    id: innerGlassBevel
                                    anchors.fill: parent
                                    anchors.margins: DockConfig.borderEnabled ? DockConfig.borderWidth : 0
                                    visible: DockConfig.borderEnabled && (DockConfig.borderColorMode === "ambient")
                                    z: 1

                                    ShapePath {
                                        strokeWidth: 0
                                        strokeColor: "transparent"
                                        fillRule: ShapePath.OddEvenFill
                                        fillGradient: LinearGradient {
                                            x1: surfaceRoot.isHorizontal ? (innerGlassBevel.width / 2) : (surfaceRoot.myPosition === "left" ? innerGlassBevel.width : 0)
                                            y1: surfaceRoot.isHorizontal ? (surfaceRoot.myPosition === "top" ? innerGlassBevel.height : 0) : (innerGlassBevel.height / 2)
                                            x2: surfaceRoot.isHorizontal ? (innerGlassBevel.width / 2) : (surfaceRoot.myPosition === "left" ? 0 : innerGlassBevel.width)
                                            y2: surfaceRoot.isHorizontal ? (surfaceRoot.myPosition === "top" ? 0 : innerGlassBevel.height) : (innerGlassBevel.height / 2)
                                            GradientStop {
                                                position: 0.0
                                                color: Qt.rgba(1.0, 1.0, 1.0, (Theme.isDark ? 0.12 : 0.22) + 0.15 * screenScope._windowProximity)
                                            }
                                            GradientStop {
                                                position: 0.35
                                                color: "transparent"
                                            }
                                            GradientStop {
                                                position: 1.0
                                                color: Qt.rgba(0.0, 0.0, 0.0, Theme.isDark ? 0.10 : 0.05)
                                            }
                                        }
                                        PathRectangle {
                                            x: 0; y: 0
                                            width: innerGlassBevel.width; height: innerGlassBevel.height
                                            radius: Math.max(0, card.radius - (DockConfig.borderEnabled ? DockConfig.borderWidth : 0))
                                        }
                                        PathRectangle {
                                            x: 2; y: 2
                                            width: Math.max(0, innerGlassBevel.width - 4)
                                            height: Math.max(0, innerGlassBevel.height - 4)
                                            radius: Math.max(0, card.radius - (DockConfig.borderEnabled ? DockConfig.borderWidth : 0) - 2)
                                        }
                                    }
                                }

                                // Destello especular cenital (macOS Specular Rim)
                                Rectangle {
                                    id: specularHighlightLine
                                    visible: DockConfig.borderEnabled
                                             && (DockConfig.borderColorMode === "ambient")
                                             && DockConfig.specularHighlight
                                             && (surfaceRoot.isHorizontal ? (card.width > 0) : (card.height > 0))
                                    z: 2

                                    anchors.top: surfaceRoot.isHorizontal ? (surfaceRoot.myPosition === "bottom" ? parent.top : undefined) : parent.top
                                    anchors.bottom: surfaceRoot.isHorizontal ? (surfaceRoot.myPosition === "top" ? parent.bottom : undefined) : parent.bottom
                                    anchors.left: surfaceRoot.isHorizontal ? parent.left : (surfaceRoot.myPosition === "right" ? parent.left : undefined)
                                    anchors.right: surfaceRoot.isHorizontal ? parent.right : (surfaceRoot.myPosition === "left" ? parent.right : undefined)

                                    anchors.leftMargin: surfaceRoot.isHorizontal ? (card.radius > 0 ? Math.max(12, card.radius) : 0) : 0
                                    anchors.rightMargin: surfaceRoot.isHorizontal ? (card.radius > 0 ? Math.max(12, card.radius) : 0) : 0
                                    anchors.topMargin: !surfaceRoot.isHorizontal ? (card.radius > 0 ? Math.max(12, card.radius) : 0) : 0
                                    anchors.bottomMargin: !surfaceRoot.isHorizontal ? (card.radius > 0 ? Math.max(12, card.radius) : 0) : 0

                                    height: surfaceRoot.isHorizontal ? 1 : undefined
                                    width: !surfaceRoot.isHorizontal ? 1 : undefined

                                    readonly property color _highlightColor: Qt.rgba(1.0, 1.0, 1.0, (Theme.isDark ? 0.32 : 0.50) + 0.35 * screenScope._windowProximity)

                                    gradient: Gradient {
                                        orientation: surfaceRoot.isHorizontal ? Gradient.Horizontal : Gradient.Vertical
                                        GradientStop { position: 0.0; color: "transparent" }
                                        GradientStop {
                                            position: 0.12
                                            color: specularHighlightLine._highlightColor
                                        }
                                        GradientStop {
                                            position: 0.88
                                            color: specularHighlightLine._highlightColor
                                        }
                                        GradientStop { position: 1.0; color: "transparent" }
                                    }
                                }
                            }

                            // Layout dinámico para los slots de los iconos
                            Item {
                                id: itemsArea
                                width:  card.width
                                height: card.height
                                clip: screenScope._isOverflowingFloor
                                anchors.horizontalCenter: surfaceRoot.isHorizontal ? parent.horizontalCenter : undefined
                                anchors.verticalCenter:   !surfaceRoot.isHorizontal ? parent.verticalCenter : undefined
                                anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : undefined
                                anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : undefined
                                anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : undefined
                                anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : undefined

                                GridLayout {
                                    id: itemsLayout
                                    anchors.horizontalCenter: surfaceRoot.isHorizontal ? parent.horizontalCenter : undefined
                                    anchors.horizontalCenterOffset: (surfaceRoot.isHorizontal && screenScope._isOverflowingFloor)
                                        ? Math.round((screenScope._pad - screenScope._animatedScrollOffset) - (itemsArea.width - width) / 2)
                                        : 0
                                    anchors.verticalCenter:   !surfaceRoot.isHorizontal ? parent.verticalCenter : undefined
                                    anchors.verticalCenterOffset: (!surfaceRoot.isHorizontal && screenScope._isOverflowingFloor)
                                        ? Math.round((screenScope._pad - screenScope._animatedScrollOffset) - (itemsArea.height - height) / 2)
                                        : 0
                                    anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : undefined
                                    anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : undefined
                                    anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : undefined
                                    anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : undefined

                                    anchors.bottomMargin: surfaceRoot.myPosition === "bottom" ? Math.round((screenScope._baseThick - screenScope._itemH) / 2) : 0
                                    anchors.topMargin:    surfaceRoot.myPosition === "top"    ? Math.round((screenScope._baseThick - screenScope._itemH) / 2) : 0
                                    anchors.leftMargin:   surfaceRoot.myPosition === "left"   ? Math.round((screenScope._baseThick - screenScope._itemH) / 2) : 0
                                    anchors.rightMargin:  surfaceRoot.myPosition === "right"  ? Math.round((screenScope._baseThick - screenScope._itemH) / 2) : 0

                                    rows:    surfaceRoot.isHorizontal ? 1 : Math.max(1, screenScope.visibleItems.length)
                                    columns: surfaceRoot.isHorizontal ? Math.max(1, screenScope.visibleItems.length) : 1
                                    rowSpacing:    surfaceRoot.isHorizontal ? 0 : screenScope._effectiveIconSpacing
                                    columnSpacing: surfaceRoot.isHorizontal ? screenScope._effectiveIconSpacing : 0

                                    Repeater {
                                        model: screenScope.visibleItems

                                        delegate: DockSlotItem {
                                            dockScreenScope: screenScope
                                            dockSurfaceRoot: surfaceRoot
                                            dockPreviewMenu: previewMenu
                                            dockStackPopup: stackPopup
                                            dockTooltip: tooltipPopup
                                            dockHitAreaObj: dockHitArea
                                            dockItemsAreaObj: itemsArea
                                            dockCursorPosProc: cursorPosProc
                                            dockDropCommitTimer: dropCommitTimer
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Capa Wayland de Render Independiente (qs-dock-icons)
                    LazyLoader {
                        id: dockIconsLoader
                        active: DockConfig.macosAnimation && root._isReady && DockConfig.enabled && screenScope._screenEnabled
                                && screenScope.visibleItems.length > 0 && dockWin.visible && !surfaceRoot._exiting

                        PanelWindow {
                            id: dockIconsWin
                            screen: screenScope.modelData
                            visible: true
                            color: "transparent"
                            WlrLayershell.namespace: "qs-dock-icons"
                            WlrLayershell.layer: WlrLayer.Top
                            exclusionMode: ExclusionMode.Ignore
                            WlrLayershell.exclusiveZone: -1
                            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                            mask: Region {}

                            anchors.top:    surfaceRoot.myPosition === "top"    || !surfaceRoot.isHorizontal
                            anchors.bottom: surfaceRoot.myPosition === "bottom" || !surfaceRoot.isHorizontal
                            anchors.left:   surfaceRoot.myPosition === "left"   || surfaceRoot.isHorizontal
                            anchors.right:  surfaceRoot.myPosition === "right"  || surfaceRoot.isHorizontal

                            implicitWidth:  surfaceRoot.isHorizontal ? (screenScope.modelData ? screenScope.modelData.width : 1920) : screenScope._thick
                            implicitHeight: surfaceRoot.isHorizontal ? screenScope._thick : (screenScope.modelData ? screenScope.modelData.height : 1080)

                            WlrLayershell.margins.bottom: surfaceRoot.myPosition === "bottom" ? Math.round(screenScope._effEdgeGap + surfaceRoot._effectiveSlide) : 0
                            WlrLayershell.margins.top:    surfaceRoot.myPosition === "top"    ? Math.round(screenScope._effEdgeGap + surfaceRoot._effectiveSlide) : 0
                            WlrLayershell.margins.left:   surfaceRoot.myPosition === "left"   ? Math.round(screenScope._effEdgeGap + surfaceRoot._effectiveSlide) : 0
                            WlrLayershell.margins.right:  surfaceRoot.myPosition === "right"  ? Math.round(screenScope._effEdgeGap + surfaceRoot._effectiveSlide) : 0

                            Item {
                                id: overlayCard
                                anchors.horizontalCenter: (surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? parent.horizontalCenter : undefined
                                anchors.verticalCenter:   (!surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? parent.verticalCenter : undefined
                                anchors.verticalCenterOffset: (!surfaceRoot.isHorizontal && screenScope._effAlignment === "center") ? screenScope._verticalCenterOffset : 0
                                anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : ((!surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? parent.bottom : undefined)
                                anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : ((!surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? parent.top : undefined)
                                anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : ((surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? parent.left : undefined)
                                anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : ((surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? parent.right : undefined)
                                anchors.leftMargin:   (surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? screenScope._effEdgeGap : 0
                                anchors.rightMargin:  (surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? screenScope._effEdgeGap : 0
                                anchors.topMargin:    (!surfaceRoot.isHorizontal && screenScope._effAlignment === "start") ? (screenScope._topBarClearance + screenScope._effEdgeGap) : 0
                                anchors.bottomMargin: (!surfaceRoot.isHorizontal && screenScope._effAlignment === "end") ? (screenScope._bottomBarClearance + screenScope._effEdgeGap) : 0

                                width:  surfaceRoot.isHorizontal ? card.width : screenScope._thick
                                height: surfaceRoot.isHorizontal ? screenScope._thick : card.height

                                Item {
                                    id: overlayItemsArea
                                    anchors.fill: parent
                                    clip: screenScope._isOverflowingFloor

                                    Repeater {
                                        model: DockConfig.macosAnimation ? screenScope.visibleItems : []

                                        delegate: DockSlotItem {
                                            overlayMode: true
                                            dockScreenScope: screenScope
                                            dockSurfaceRoot: surfaceRoot
                                            dockPreviewMenu: previewMenu
                                            dockOverlayItemsAreaObj: overlayItemsArea
                                            cardItem: card
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Loader { id: dockLoaderA; active: screenScope._aActive; sourceComponent: dockSurfaceComponent }
            Loader { id: dockLoaderB; active: screenScope._bActive; sourceComponent: dockSurfaceComponent }

            Component.onDestruction: {
                if (cursorPosProc.running) cursorPosProc.running = false
            }
        }
    }

    Component.onDestruction: {
        if (_clientsProc.running)     _clientsProc.running     = false
        if (_pinnedReadProc.running)  _pinnedReadProc.running  = false
        if (_pinnedWriteProc.running) _pinnedWriteProc.running = false
    }
}