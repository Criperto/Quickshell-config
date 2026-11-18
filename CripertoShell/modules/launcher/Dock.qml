// ─────────────────────────────────────────────────────────────────────────────
// Dock.qml  ─── Dock estilo macOS embebido en el shell
//
// Patrón: Variants por pantalla. Cada Scope mantiene su estado de hover/items
// y abre un PanelWindow anclado al borde activo (effectivePosition).
//
// Modelo unificado dockItems:
//   • pinnedItems: DockConfig.pinnedApps → AppService.appById(id)
//   • runningItems: toplevels del workspace activo del monitor, agrupados por
//     class → app vía AppService.appByWindowClass()
//   • merge dedupe por appId
//
// Auto-hide inteligente: visible si workspace vacío o todas las ventanas
// flotantes no overlapan el rect del dock. Sino, solo al hover del borde.
//
// ARREGLOS 2026:
//   • Escritura segura de JSON sin inyección shell (temp file + atomic move)
//   • Parsing robusto de hyprctl cursorpos (locale-aware)
//   • Settling timer dinámico (espera _clientsMapLoaded)
// ─────────────────────────────────────────────────────────────────────────────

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

Scope {
    id: root

    // ── Mapa address→client desde hyprctl clients -j ──────────────────────
    // lastIpcObject?.class no es confiable en Quickshell 0.3.0: puede estar
    // vacío si refreshToplevels() no fue llamado. Mantenemos nuestro propio
    // mapa y lo actualizamos cada vez que cambia el conteo de toplevels.
    property var _clientsMap: ({})
    property var _dockClientsMap: ({})
    property bool _clientsMapLoaded: false

    // valuesChanged dispara en cada openwindow/closewindow (count no notifica).
    // Debounce 40ms: openwindow + workspace move fire en ráfaga; un solo hyprctl
    // basta para capturar estado final.
    Connections {
        target: Hyprland.toplevels
        function onValuesChanged() {
            _refreshDebounce.restart()
        }
    }
    Connections {
        target: HyprlandEvents
        function onWindowChanged() {
            _refreshDebounce.restart()
        }
    }
    Timer {
        id: _refreshDebounce
        interval: 40
        repeat: false
        onTriggered: {
            _clientsProc.running = false
            _clientsProc.running = true
        }
    }
    Component.onCompleted: {
        if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
        _clientsProc.running = true
        _pinnedReadProc.running = true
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
                                var oldVirtual = (sc.title === "qs-config" || sc.title === "qs-wallpaper-searcher" || sc.title === "qs-shortcuts-viewer") ? sc.title : ""
                                var newVirtual = (nc.title === "qs-config" || nc.title === "qs-wallpaper-searcher" || nc.title === "qs-shortcuts-viewer") ? nc.title : ""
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
                } catch(e) {
                    console.warn("[Dock] Failed to parse hyprctl clients JSON:", e.message)
                }
            }
        }
    }

    // ── Persistencia de pinnedApps entre reloads ──────────────────────────
    // DockConfig.pinnedApps se respalda en ~/.local/share/quickshell/dock_pinned.json
    // (además de los defaults/config en dock.conf).
    // _pinnedLoaded evita que la escritura corra antes de que la lectura
    // inicial termine (si dock_pinned.json no existe, preservamos DockConfig.pinnedApps).
    property bool _pinnedLoaded: false

    Process {
        id: _pinnedReadProc
        command: ["sh", "-c",
            "if [ -f \"$HOME/.local/share/quickshell/dock_pinned.json\" ]; then cat \"$HOME/.local/share/quickshell/dock_pinned.json\"; else echo '__MISSING__'; fi"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = (text || "").trim()
                if (raw !== "__MISSING__") {
                    try {
                        var arr = JSON.parse(raw)
                        if (Array.isArray(arr) && JSON.stringify(DockConfig.pinnedApps) !== JSON.stringify(arr))
                            DockConfig.pinnedApps = arr
                    } catch(e) {
                        console.warn("[Dock] Failed to load pinned apps:", e.message)
                    }
                }
                root._pinnedLoaded = true
            }
        }
    }

    // ── Readiness global para inicialización limpia ───────────────────────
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
                "sh", "-c",
                "mkdir -p \"$HOME/.local/share/quickshell\" && printf '%s' \"$1\" > \"$HOME/.local/share/quickshell/dock_pinned.json.tmp\" && mv \"$HOME/.local/share/quickshell/dock_pinned.json.tmp\" \"$HOME/.local/share/quickshell/dock_pinned.json\"",
                "_",
                json
            ]
            _pinnedWriteProc.running = false
            _pinnedWriteProc.running = true
        }
    }

    // Poll periódico mientras autoHide=true para detectar arrastres de
    // ventanas flotantes (no disparan valuesChanged → necesario refresh
    // continuo de at/size en _clientsMap).
    // Optimización: Solo corre si realmente hay ventanas flotantes activas.
    readonly property bool _hasFloatingWindows: {
        var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        for (var i = 0; i < tls.length; i++) {
            var addr = tls[i].address || ""
            if (addr && !addr.startsWith("0x")) addr = "0x" + addr
            var c = root._clientsMap[addr] || tls[i].lastIpcObject
            if (c && c.floating) return true
        }
        return false
    }

    Timer {
        id: _autohidePoll
        interval: 2000
        repeat: true
        running: DockConfig.autoHide && DockConfig.enabled && root._hasFloatingWindows
        onTriggered: {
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

            // Popup unificado de vistas previas y menú contextual. Uno por monitor.
            DockItemPreview {
                id: previewMenu
                clientsMap: root._clientsMap
                isHoveringIcons: screenScope._isHoveringDock
                baseOffset: screenScope._previewBaseOffset
                hoverOffset: screenScope._previewHoverOffset
            }

            // ── Workspace activo de este monitor ──────────────────────────
            readonly property var _monitor: HyprlandEvents.getMonitor(modelData)
            readonly property int _activeWsId: HyprlandEvents.getActiveWorkspaceId(modelData, -1)

            // ── Toplevels filtrados según DockConfig.scope ────────────────
            //  current_workspace: solo del workspace activo del monitor.
            //  all_workspaces:    de todos los workspaces del monitor (usa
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

            // ── Position efectiva (bar prioridad ya resuelta en DockConfig) ─
            readonly property string effectivePosition: DockConfig.position
            readonly property bool isHorizontal: effectivePosition === "bottom" || effectivePosition === "top"

            // ── Duraciones de animación (desde config) ─
            readonly property int _animSpawnCloseDuration: DockConfig.animSpawnCloseDuration
            readonly property int _animSlideResizeDuration: DockConfig.animSlideResizeDuration
            readonly property int _animDragHoverDuration: DockConfig.animDragHoverDuration

            // ── Parámetros de física derivados analíticamente de la configuración ─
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
                        if (!pit.isSeparator && !pit.pinned) lastRunId = pit.appId
                    }

                    var newClosing = _closingItems.slice()
                    for (var prevId in _prevItemsByAppId) {
                        if (!present[prevId]) {
                            var prev = _prevItemsByAppId[prevId]
                            if (prev && !prev.pinned) {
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

            // ── Drag-reorder de pinned ────────────────────────────────────
            // Click y arrastre o press-and-hold sobre un icono pinned activa modo reorden.
            // Source/target son índices dentro de dockItems (= visibleItems
            // mientras no haya cambios). El target se clampea a [_pinnedIndexStart, _pinnedIndexEnd].
            property int dragSourceIdx: -1
            property int dragTargetIdx: -1
            readonly property bool dragActive: dragSourceIdx >= 0
            property bool _dragMode: false
            property real dragAxisOffset: 0
            property real dragPerpOffset: 0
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
                _dragMode = false
            }

            function _snapDragTo(snapDelta) {
                dragSnapping = true
                dragSnapTarget = snapDelta
                dragAxisOffset = snapDelta
                dragPerpOffset = 0
            }

            Behavior on dragAxisOffset {
                enabled: Theme.animationsEnabled && screenScope.dragSnapping
                NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
            }
            Behavior on dragPerpOffset {
                enabled: Theme.animationsEnabled && screenScope.dragSnapping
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
                        // - Números negativos o positivos
                        // - Float o integer
                        // - Formato con . o sin decimales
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
                    screenScope._dragMode = false
                    screenScope._commitReorder(s, t)
                }
            }

            // ── Modelo de items (pinned + separator + running) ─────────────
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
                    var app = AppService.appById(id)
                    if (!app) {
                        if (id in localClassCache) app = localClassCache[id]
                        else { app = AppService.appByWindowClass(id); localClassCache[id] = app }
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
                var pinnedCount = pinnedItems.length

                // 2. Running no fijadas
                var running = []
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

                // Separador: siempre presente cuando hay pinned items.
                var sepItem = (pinnedCount > 0) ? { appId: "__sep__", isSeparator: true, pinned: false } : null

                if (DockConfig.invertOrder) {
                    for (var k = 0; k < running.length; k++) items.push(running[k])
                    if (sepItem) items.push(sepItem)
                    for (var i = 0; i < pinnedItems.length; i++) items.push(pinnedItems[i])
                } else {
                    for (var i = 0; i < pinnedItems.length; i++) items.push(pinnedItems[i])
                    if (sepItem) items.push(sepItem)
                    for (var k = 0; k < running.length; k++) items.push(running[k])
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
                    if (dockItems[i].pinned && !dockItems[i].isSeparator) n++
                }
                return n
            }

            readonly property int _pinnedIndexStart: {
                if (!DockConfig.invertOrder) return 0
                return dockItems.length - _pinnedCount
            }

            readonly property int _pinnedIndexEnd: {
                if (!DockConfig.invertOrder) return _pinnedCount - 1
                return dockItems.length - 1
            }

            readonly property var _virtualWindowIds: ["qs-config", "qs-wallpaper-searcher", "qs-shortcuts-viewer"]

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



            // ── Presupuesto de pantalla y auto-escalado proporcional (macOS floor 20px) ─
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

            readonly property int _barVisualHeight: BarStyleConfig.barStyle === "floating"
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

            readonly property int _maxAvailLen: DockConfig.widthMode === "fixed"
                ? (isHorizontal
                    ? DockConfig.resolveLengthSpec(DockConfig.fixedSize, _maxHorizontalLen, _horizGapTotal, _horizGapTotal)
                    : DockConfig.resolveLengthSpec(DockConfig.fixedSize, _maxVerticalLen, _vertMaxGapTotal, _horizGapTotal))
                : (isHorizontal
                    ? Math.max(200, _maxHorizontalLen - _horizGapTotal)
                    : Math.max(200, _maxVerticalLen - _vertMaxGapTotal))

            function _calcContentLen(nItems, showSep, iconSz, sp) {
                var n = Math.max(1, nItems)
                var pad = Math.max(4, Math.round(sp * 0.5))
                var sep = Math.max(2, Math.round(sp * 0.5))
                var base = n * (iconSz + 8) + Math.max(0, n - 1) * sp + pad * 2
                if (showSep) base += sep + sp
                return base
            }

            function _computeFitMetrics(nItems, showSep, availLen, prefIcon, prefSp, minIcon) {
                var n = Math.max(1, nItems)
                var effMinIcon = Math.min(prefIcon, minIcon)
                var minSp = Math.min(prefSp, 2)
                if (_calcContentLen(n, showSep, prefIcon, prefSp) <= availLen) {
                    return { iconSize: prefIcon, iconSpacing: prefSp, overflows: false }
                }
                var lenAtMin = _calcContentLen(n, showSep, effMinIcon, minSp)
                if (lenAtMin >= availLen) {
                    return { iconSize: effMinIcon, iconSpacing: minSp, overflows: lenAtMin > availLen }
                }
                var iconSpan = Math.max(0, prefIcon - effMinIcon)
                var spSpan = Math.max(0, prefSp - minSp)
                var steps = Math.max(1, iconSpan + spSpan)
                var lo = 0
                var hi = steps
                var bestIc = effMinIcon
                var bestSp = minSp
                while (lo <= hi) {
                    var mid = (lo + hi) >> 1
                    var ratio = mid / steps
                    var ic = effMinIcon + Math.floor(ratio * iconSpan)
                    var sp = minSp + Math.floor(ratio * spSpan)
                    if (_calcContentLen(n, showSep, ic, sp) <= availLen) {
                        bestIc = ic
                        bestSp = sp
                        lo = mid + 1
                    } else {
                        hi = mid - 1
                    }
                }
                return { iconSize: bestIc, iconSpacing: bestSp, overflows: false }
            }

            readonly property var _fitMetrics: _computeFitMetrics(
                _runningCount,
                _showSep,
                _maxAvailLen,
                DockConfig.iconSize,
                DockConfig.iconSpacing,
                DockConfig.minIconSizeFloor
            )
            readonly property int _effectiveIconSize: _fitMetrics.iconSize
            readonly property int _effectiveIconSpacing: _fitMetrics.iconSpacing
            readonly property bool _isOverflowingFloor: _fitMetrics.overflows

            // ── Dimensiones efectivas del dock (overlap check + render) ───
            readonly property int _pad: Math.max(4, Math.round(_effectiveIconSpacing * 0.5))
            readonly property int _itemH: _effectiveIconSize + 8
            readonly property int _sepSize: Math.max(2, Math.round(_effectiveIconSpacing * 0.5))
            readonly property int _contentLen: _calcContentLen(_runningCount, _showSep, _effectiveIconSize, _effectiveIconSpacing)

            readonly property int _dynLen: DockConfig.widthMode === "fixed"
                ? _maxAvailLen
                : Math.min(_contentLen, _maxAvailLen)

            // ── Scroll fallback cuando aún al piso de 20px hay overflow ─────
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

            // ── Magnificación macOS (efecto onda parabólica) ──────────────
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

            readonly property int _previewBaseOffset: DockConfig.effectiveEdgeGap + screenScope._baseThick + 6
            readonly property int _previewHoverOffset: Math.max(
                _previewBaseOffset,
                DockConfig.effectiveEdgeGap + _baselineMargin + Math.round((_effectiveIconSize + 8) * _iconTargetScale) + 6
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

            readonly property var _magData: {
                var items = screenScope.visibleItems || []
                var n = items.length
                if (n === 0) return { scales: [], centers: [], totalExpansion: 0, w0: [] }

                var isHoriz = screenScope.isHorizontal
                var baseSz = screenScope._effectiveIconSize + 8
                var sp = screenScope._effectiveIconSpacing
                var spread = Math.max(1.0, DockConfig.macosSpread)
                var maxScale = Math.max(1.1, DockConfig.macosScale)
                var prog = screenScope._magHoverProgress

                var w0 = new Array(n)
                var restCenters = new Array(n)
                var curRest = 0
                for (var i = 0; i < n; i++) {
                    var it = items[i]
                    var sz = it.isSeparator
                        ? (screenScope._showSep ? screenScope._sepSize : 0)
                        : baseSz
                    w0[i] = sz
                    restCenters[i] = curRest + sz / 2
                    curRest += sz + sp
                }
                var totalRestLen = curRest > 0 ? (curRest - sp) : 0

                if (prog <= 0.001 || !DockConfig.macosAnimation) {
                    var flatScales = new Array(n)
                    var flatCenters = new Array(n)
                    for (var f = 0; f < n; f++) {
                        flatScales[f] = 1.0
                        flatCenters[f] = restCenters[f]
                    }
                    return { scales: flatScales, centers: flatCenters, totalExpansion: 0, w0: w0 }
                }

                var maxAxisCardLen = isHoriz ? screenScope._maxHorizontalLen : screenScope._maxVerticalLen
                var cardBaseLen = Math.min(maxAxisCardLen, Math.max(screenScope._baseThick, screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen))
                var startInCard = screenScope._isOverflowingFloor
                    ? (screenScope._pad - screenScope._animatedScrollOffset)
                    : Math.max(screenScope._pad, (cardBaseLen - totalRestLen) / 2)

                var pitch = baseSz + sp
                var radius = spread * pitch
                var deltaMax = (maxScale - 1.0) * prog

                var u = (screenScope._mouseCoordFromCenter + cardBaseLen / 2) - startInCard

                var scales = new Array(n)
                var deltaW = new Array(n)
                var totalExp = 0

                for (var j = 0; j < n; j++) {
                    if (items[j].isSeparator) {
                        scales[j] = 1.0
                        deltaW[j] = 0
                        continue
                    }
                    var dist = Math.abs(u - restCenters[j])
                    if (dist >= radius) {
                        scales[j] = 1.0
                        deltaW[j] = 0
                    } else {
                        var cosFactor = (1.0 + Math.cos((dist / radius) * Math.PI)) * 0.5
                        var s = 1.0 + deltaMax * cosFactor
                        scales[j] = s
                        var dw = (s - 1.0) * w0[j]
                        deltaW[j] = dw
                        totalExp += dw
                    }
                }

                var maxCardExpand = Math.max(0, maxAxisCardLen - cardBaseLen)
                var appliedTotalExp = Math.min(totalExp, maxCardExpand)
                var expScale = (totalExp > 0.001) ? (appliedTotalExp / totalExp) : 1.0

                var centers = new Array(n)
                var cumE = 0
                var halfTotalExp = appliedTotalExp / 2
                for (var k = 0; k < n; k++) {
                    var effDw = deltaW[k] * expScale
                    centers[k] = restCenters[k] + cumE + effDw / 2 - halfTotalExp
                    cumE += effDw
                }

                return { scales: scales, centers: centers, totalExpansion: appliedTotalExp, w0: w0 }
            }

            // ── Longitud animada con timing diferenciado por dirección ──────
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
                enabled: Theme.animationsEnabled && screenScope._settled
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
                var gap = DockConfig.effectiveEdgeGap
                var vertY = monY + (sh - len)/2 + _verticalCenterOffset
                switch (effectivePosition) {
                    case "top":    return Qt.rect(monX + (sw - len)/2, monY + gap,                len,   thick)
                    case "bottom": return Qt.rect(monX + (sw - len)/2, monY + sh - thick - gap,  len,   thick)
                    case "left":   return Qt.rect(monX + gap,           vertY,                    thick, len)
                    case "right":  return Qt.rect(monX + sw - thick - gap, vertY,                 thick, len)
                }
                return Qt.rect(0,0,0,0)
            }

            // ── Proximidad de ventanas flotantes y rebote de luz ambiental (macOS) ──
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

            readonly property color _dockBorderColor: {
                if (!DockConfig.borderEnabled) return "transparent"
                var mode = DockConfig.borderColorMode || "ambient"
                var prox = screenScope._windowProximity

                if (mode === "custom") {
                    return DockConfig.customBorderColor
                }

                if (mode === "accent") {
                    var accKey = DockConfig.borderAccentColor1 || "color1"
                    var acc = Theme[accKey] || Theme.accent
                    var a = Math.min(1.0, (Theme.isDark ? 0.35 : 0.45) + 0.30 * prox)
                    return Qt.rgba(acc.r, acc.g, acc.b, a)
                }

                // Modo "ambient" (macOS Sonoma / Sequoia light bounce)
                var baseH = Math.max(0, Theme.accent.hsvHue)
                var baseS = Math.max(0.08, Math.min(0.35, Theme.accent.hsvSaturation))
                var baseV = Math.min(1.0, (Theme.isDark ? 0.85 : 0.92) + 0.15 * prox)
                var baseA = Math.min(1.0, (Theme.isDark ? 0.22 : 0.35) + 0.28 * prox)
                return Qt.hsva(baseH, baseS, baseV, baseA)
            }

            readonly property color _dockBorderColor1: {
                if (!DockConfig.borderEnabled) return "transparent"
                var mode = DockConfig.borderColorMode || "ambient"
                if (mode === "custom") {
                    return DockConfig.customBorderColor
                }
                if (mode === "accent") {
                    var c1Key = DockConfig.borderAccentColor1 || "color1"
                    var c1 = Theme[c1Key] || Theme.accent
                    var a1 = Math.min(1.0, (Theme.isDark ? 0.35 : 0.45) + 0.30 * screenScope._windowProximity)
                    return Qt.rgba(c1.r, c1.g, c1.b, a1)
                }
                return screenScope._dockBorderColor
            }

            readonly property color _dockBorderColor2: {
                if (!DockConfig.borderEnabled) return "transparent"
                var mode = DockConfig.borderColorMode || "ambient"
                if (mode === "custom") {
                    return DockConfig.customBorderColor2
                }
                if (mode === "accent") {
                    var c2Key = DockConfig.borderAccentColor2 || "color2"
                    var c2 = Theme[c2Key] || Theme.color2
                    var a2 = Math.min(1.0, (Theme.isDark ? 0.35 : 0.45) + 0.30 * screenScope._windowProximity)
                    return Qt.rgba(c2.r, c2.g, c2.b, a2)
                }
                return screenScope._dockBorderColor
            }

            // ── Auto-hide inteligente ────────────────────────────────────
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

            // ── Slide & Visibility ───────────────────────────────────────────
            readonly property bool _shouldShow: root._isReady && !WallpaperConfig.selectorActive && !WallpaperConfig.selectorExiting && (!DockConfig.autoHide || _hovered || !_stableOverlap || previewMenu.active)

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
            readonly property real _hideTarget: -(screenScope._baseThick + DockConfig.effectiveEdgeGap + 8)
            property real _slide: screenScope._shouldShow ? 0 : _hideTarget
            Behavior on _slide {
                enabled: Theme.animationsEnabled
                NumberAnimation {
                    duration: screenScope._animSlideResizeDuration
                    easing.type: Easing.OutCubic
                }
            }

            property bool isDockHovered: false
            property bool isEdgeSensorHovered: false

            // Retardo de dwell/debounce para multimonitor (evita aperturas accidentales al cruzar entre pantallas)
            readonly property int _effectiveDwellInterval: {
                if (Quickshell.screens.length > 1 && DockConfig.autoHide) {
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

            // ── Dual Loaders para Transición Limpia de Posición ─────────────
            property bool _hadPositionChange: false
            property bool _aActive: true
            property bool _bActive: false

            Connections {
                target: DockConfig
                function onPositionChanged() {
                    screenScope._hadPositionChange = true
                    if (screenScope._aActive && !screenScope._bActive) {
                        screenScope._bActive = true
                    } else if (!screenScope._aActive && screenScope._bActive) {
                        screenScope._aActive = true
                    } else if (screenScope._aActive && screenScope._bActive) {
                        if (dockLoaderA.item && dockLoaderA.item._exiting) {
                            screenScope._aActive = false
                            screenScope._aActive = true
                        } else if (dockLoaderB.item && dockLoaderB.item._exiting) {
                            screenScope._bActive = false
                            screenScope._bActive = true
                        }
                    }

                    Qt.callLater(() => {
                        if (dockLoaderA.item && dockLoaderA.item.myPosition !== DockConfig.position)
                            dockLoaderA.item.startExitAnimation()
                        if (dockLoaderB.item && dockLoaderB.item.myPosition !== DockConfig.position)
                            dockLoaderB.item.startExitAnimation()
                    })
                }
            }

            // ── Componente Reutilizable de Superficie de Dock ─────────────
            Component {
                id: dockSurfaceComponent

                Item {
                    id: surfaceRoot

                    property string myPosition: DockConfig.position
                    readonly property bool isHorizontal: myPosition === "bottom" || myPosition === "top"
                    property bool _exiting: false
                    readonly property real _offscreenTarget: -(screenScope._baseThick + DockConfig.effectiveEdgeGap + 30)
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
                        myPosition = DockConfig.position // Snapshot inmutable al instanciar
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

                    // ── Edge sensor invisible ──────────────────────────────────────
                    PanelWindow {
                        id: edgeSensor
                        screen: screenScope.modelData
                        visible: root._isReady && !WallpaperConfig.selectorActive && DockConfig.autoHide && DockConfig.enabled && screenScope.visibleItems.length > 0 && !surfaceRoot._exiting
                        color: "transparent"
                        WlrLayershell.namespace: "qs-dock-edge"
                        WlrLayershell.exclusiveZone: 0
                        exclusionMode: ExclusionMode.Ignore

                        anchors.top:    surfaceRoot.myPosition === "top"    || !surfaceRoot.isHorizontal
                        anchors.bottom: surfaceRoot.myPosition === "bottom" || !surfaceRoot.isHorizontal
                        anchors.left:   surfaceRoot.myPosition === "left"   || surfaceRoot.isHorizontal
                        anchors.right:  surfaceRoot.myPosition === "right"  || surfaceRoot.isHorizontal

                        implicitWidth:  surfaceRoot.isHorizontal ? 0 : Math.max(4, DockConfig.effectiveEdgeGap + 4)
                        implicitHeight: surfaceRoot.isHorizontal ? Math.max(4, DockConfig.effectiveEdgeGap + 4) : 0

                        onVisibleChanged: {
                            if (!visible) {
                                screenScope.isEdgeSensorHovered = false
                                edgeDwellTimer.stop()
                            }
                        }

                        Item {
                            id: edgeHoverItem
                            width:  surfaceRoot.isHorizontal ? Math.max(screenScope._thick, (screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen) + 24) : parent.width
                            height: surfaceRoot.isHorizontal ? parent.height : Math.max(screenScope._thick, (screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen) + 24)
                            anchors.horizontalCenter: surfaceRoot.isHorizontal ? parent.horizontalCenter : undefined
                            anchors.verticalCenter:   !surfaceRoot.isHorizontal ? parent.verticalCenter : undefined
                            anchors.verticalCenterOffset: !surfaceRoot.isHorizontal ? screenScope._verticalCenterOffset : 0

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

                    // ── Dock principal ────────────────────────────────────────────
                    PanelWindow {
                        id: dockWin
                        screen: screenScope.modelData
                        visible: root._isReady && screenScope.visibleItems.length > 0
                        color: "transparent"
                        WlrLayershell.namespace: "qs-dock"
                        WlrLayershell.layer: WlrLayer.Top
                        exclusionMode: DockConfig.autoHide ? ExclusionMode.Ignore : ExclusionMode.Normal
                        WlrLayershell.exclusiveZone: {
                            if (surfaceRoot._exiting) return 0
                            if (DockConfig.autoHide) return 0
                            if (WallpaperConfig.selectorActive || WallpaperConfig.selectorExiting) return 0
                            return screenScope._baseThick + DockConfig.effectiveEdgeGap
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

                        WlrLayershell.margins.bottom: surfaceRoot.myPosition === "bottom" ? Math.round(DockConfig.effectiveEdgeGap + surfaceRoot._effectiveSlide) : 0
                        WlrLayershell.margins.top:    surfaceRoot.myPosition === "top"    ? Math.round(DockConfig.effectiveEdgeGap + surfaceRoot._effectiveSlide) : 0
                        WlrLayershell.margins.left:   surfaceRoot.myPosition === "left"   ? Math.round(DockConfig.effectiveEdgeGap + surfaceRoot._effectiveSlide) : 0
                        WlrLayershell.margins.right:  surfaceRoot.myPosition === "right"  ? Math.round(DockConfig.effectiveEdgeGap + surfaceRoot._effectiveSlide) : 0

                        onVisibleChanged: {
                            if (!visible) screenScope.isDockHovered = false
                        }
                        Component.onDestruction: {
                            screenScope.isDockHovered = false
                        }

                        // ── Contenedor interactivo unificado ──
                        Item {
                            id: dockHitArea
                            anchors.horizontalCenter: surfaceRoot.isHorizontal ? parent.horizontalCenter : undefined
                            anchors.verticalCenter:   !surfaceRoot.isHorizontal ? parent.verticalCenter : undefined
                            anchors.verticalCenterOffset: !surfaceRoot.isHorizontal ? screenScope._verticalCenterOffset : 0
                            anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : undefined
                            anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : undefined
                            anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : undefined
                            anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : undefined

                            readonly property real _extraHitHeadroom: (DockConfig.macosAnimation && (screenScope._magHoverProgress > 0.01 || screenScope.dragActive))
                                ? Math.round((screenScope._maxHitHeadroom + (screenScope.dragActive ? 18 : 0)) * Math.max(screenScope._magHoverProgress, screenScope.dragActive ? 1.0 : 0.0))
                                : 0

                            width:  surfaceRoot.isHorizontal ? card.width : (card.width + _extraHitHeadroom)
                            height: surfaceRoot.isHorizontal ? (card.height + _extraHitHeadroom) : card.height

                            HoverHandler {
                                id: dockHoverHandler
                                onPointChanged: {
                                    var perp = surfaceRoot.isHorizontal
                                        ? (surfaceRoot.myPosition === "bottom" ? (dockHitArea.height - point.position.y) : point.position.y)
                                        : (surfaceRoot.myPosition === "right"  ? (dockHitArea.width - point.position.x)  : point.position.x)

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

                                    screenScope._mouseCoordFromCenter = surfaceRoot.isHorizontal
                                        ? (point.position.x - dockHitArea.width / 2)
                                        : (point.position.y - dockHitArea.height / 2)
                                }
                                onHoveredChanged: {
                                    if (hovered) {
                                        var perp = surfaceRoot.isHorizontal
                                            ? (surfaceRoot.myPosition === "bottom" ? (dockHitArea.height - point.position.y) : point.position.y)
                                            : (surfaceRoot.myPosition === "right"  ? (dockHitArea.width - point.position.x)  : point.position.x)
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
                                        screenScope._mouseCoordFromCenter = surfaceRoot.isHorizontal
                                            ? (point.position.x - dockHitArea.width / 2)
                                            : (point.position.y - dockHitArea.height / 2)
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

                            // ─ Fondo visual de la barra (tarjeta translúcida con blur) ───
                            Rectangle {
                                id: card
                                radius: DockConfig.radius
                                clip: !DockConfig.macosAnimation
                                color: Qt.hsva(Theme.surface.hsvHue,
                                               Math.min(1, Theme.surface.hsvSaturation * 1.05),
                                               Math.min(1, Theme.surface.hsvValue + 0.1),
                                               DockConfig.effectiveBgOpacity)
                                border.width: (DockConfig.borderEnabled && !screenScope._dockBorderIsGradient) ? DockConfig.borderWidth : 0
                                border.color: screenScope._dockBorderColor
                                Behavior on color {
                                    enabled: Theme.animationsEnabled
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

                                anchors.horizontalCenter: surfaceRoot.isHorizontal ? parent.horizontalCenter : undefined
                                anchors.verticalCenter:   !surfaceRoot.isHorizontal ? parent.verticalCenter : undefined
                                anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : undefined
                                anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : undefined
                                anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : undefined
                                anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : undefined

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

                                // ── Bisel interno de refracción óptica (Liquid Glass) ────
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

                                // ── Destello especular cenital (macOS Specular Rim) ──────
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

                            // ── Layout dinámico para los slots de los iconos ───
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

                                        delegate: Item {
                                            id: dockItem
                                            required property var modelData
                                            required property int index

                                            readonly property var item: modelData
                                            readonly property bool isSeparator: !!modelData.isSeparator
                                            readonly property bool hasInstance: !isSeparator && item.toplevels && item.toplevels.length > 0
                                            readonly property string fallbackIcon: (!isSeparator && item.windowClass) || ""
                                            property real _closeScale: (modelData.closing || modelData.pinned || isSeparator || !screenScope._settled || screenScope._animatedIds[modelData.appId]) ? 1.0 : 0.0
                                            property real _closeOpacity: (modelData.closing || modelData.pinned || isSeparator || !screenScope._settled || screenScope._animatedIds[modelData.appId]) ? 1.0 : 0.0

                                            // ── Separator size animado ──────────────
                                            readonly property int _sepFullW: surfaceRoot.isHorizontal ? screenScope._sepSize : (screenScope._effectiveIconSize + 8)
                                            readonly property int _sepFullH: surfaceRoot.isHorizontal ? (screenScope._effectiveIconSize + 8) : screenScope._sepSize
                                            property real _sepAnimW: isSeparator ? (screenScope._showSep ? _sepFullW : 0) : (screenScope._effectiveIconSize + 8)
                                            property real _sepAnimH: isSeparator ? (screenScope._showSep ? _sepFullH : 0) : (screenScope._effectiveIconSize + 8)
                                            Behavior on _sepAnimW { enabled: Theme.animationsEnabled && isSeparator; NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }
                                            Behavior on _sepAnimH { enabled: Theme.animationsEnabled && isSeparator; NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }

                                            readonly property real _scaleVal: (DockConfig.macosAnimation && screenScope._magData.scales && screenScope._magData.scales.length > index)
                                                ? screenScope._magData.scales[index]
                                                : 1.0

                                            Layout.preferredWidth:  (DockConfig.macosAnimation && !isSeparator) ? Math.round((screenScope._effectiveIconSize + 8) * _scaleVal) : _sepAnimW
                                            Layout.preferredHeight: (DockConfig.macosAnimation && !isSeparator) ? Math.round((screenScope._effectiveIconSize + 8) * _scaleVal) : _sepAnimH
                                            Layout.alignment: {
                                                switch (surfaceRoot.myPosition) {
                                                    case "bottom": return Qt.AlignBottom
                                                    case "top":    return Qt.AlignTop
                                                    case "left":   return Qt.AlignLeft
                                                    case "right":  return Qt.AlignRight
                                                    default:       return Qt.AlignBottom
                                                }
                                            }

                                            visible: !isSeparator || screenScope._showSep || _sepAnimW > 0.5

                                            readonly property bool _isDragged: screenScope.dragSourceIdx === index
                                            readonly property bool _canDrag: !isSeparator && modelData.pinned && !DockConfig.lockPinned

                                            readonly property int _visualIdx: {
                                                if (!screenScope.dragActive) return index
                                                if (isSeparator || !modelData.pinned) return index
                                                if (index === screenScope.dragSourceIdx) return index
                                                var src = screenScope.dragSourceIdx
                                                var tgt = screenScope.dragTargetIdx
                                                if (src < tgt) {
                                                    if (index > src && index <= tgt) return index - 1
                                                } else if (src > tgt) {
                                                    if (index >= tgt && index < src) return index + 1
                                                }
                                                return index
                                            }
                                            readonly property real _reflowDelta: screenScope.dragActive ? (_visualIdx - index) * screenScope._cellPitch : 0
                                            property real _reflowOff: 0
                                            on_ReflowDeltaChanged: {
                                                if (_isDragged || !screenScope.dragActive) {
                                                    _reflowOff = 0
                                                    return
                                                }
                                                _reflowOff = _reflowDelta
                                            }
                                            Behavior on _reflowOff {
                                                enabled: Theme.animationsEnabled && !_isDragged && screenScope.dragActive
                                                NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
                                            }

                                            z: _isDragged ? 100 : Math.round(_scaleVal * 10)
                                            scale: _isDragged ? 1.08 : 1.0
                                            Behavior on scale {
                                                enabled: Theme.animationsEnabled
                                                NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
                                            }

                                            transform: Translate {
                                                x: surfaceRoot.isHorizontal
                                                    ? (_isDragged ? screenScope.dragAxisOffset : dockItem._reflowOff)
                                                    : (_isDragged ? screenScope.dragPerpOffset : 0)
                                                y: surfaceRoot.isHorizontal
                                                    ? (_isDragged ? screenScope.dragPerpOffset : 0)
                                                    : (_isDragged ? screenScope.dragAxisOffset : dockItem._reflowOff)
                                            }

                                            NumberAnimation {
                                                id: _spawnScaleAnim
                                                target: dockItem
                                                property: "_closeScale"
                                                to: 1.0
                                                duration: Math.max(60, Math.round(screenScope._animSpawnCloseDuration * 0.60))
                                                easing.type: Easing.OutBack
                                            }
                                            NumberAnimation {
                                                id: _spawnFadeAnim
                                                target: dockItem
                                                property: "_closeOpacity"
                                                to: 1.0
                                                duration: Math.max(40, Math.round(screenScope._animSpawnCloseDuration * 0.45))
                                                easing.type: Easing.OutCubic
                                            }

                                            Timer {
                                                id: _spawnDelayTimer
                                                interval: 50
                                                repeat: false
                                                onTriggered: {
                                                    _spawnScaleAnim.restart()
                                                    _spawnFadeAnim.restart()
                                                }
                                            }

                                            NumberAnimation {
                                                id: _closeScaleAnim
                                                target: dockItem
                                                property: "_closeScale"
                                                from: 1.0
                                                to: 0
                                                duration: screenScope._animSpawnCloseDuration
                                                easing.type: Easing.InBack
                                                onFinished: _purgeDelayTimer.restart()
                                            }
                                            NumberAnimation {
                                                id: _closeFadeAnim
                                                target: dockItem
                                                property: "_closeOpacity"
                                                to: 0
                                                duration: Math.round(screenScope._animSpawnCloseDuration * 0.75)
                                                easing.type: Easing.InCubic
                                            }

                                            Timer {
                                                id: _purgeDelayTimer
                                                interval: 50
                                                repeat: false
                                                onTriggered: {
                                                    var aid = modelData.appId
                                                    if (!screenScope._purgeGuard[aid]) {
                                                        screenScope._purgeGuard[aid] = true
                                                        screenScope._purgeClosing(aid)
                                                    }
                                                }
                                            }
                                            Component.onCompleted: {
                                                if (modelData.pinned || isSeparator) return
                                                if (modelData.closing) {
                                                    _closeScaleAnim.start()
                                                    _closeFadeAnim.start()
                                                    return
                                                }
                                                if (screenScope._animatedIds[modelData.appId]) return
                                                screenScope._animatedIds[modelData.appId] = true
                                                if (!screenScope._settled) return

                                                dockItem._closeScale = 0.0
                                                dockItem._closeOpacity = 0.0
                                                _spawnDelayTimer.restart()
                                            }

                                            Component.onDestruction: {
                                                if (screenScope.pressedIndex === dockItem.index) {
                                                    screenScope.pressedIndex = -1
                                                }
                                                if (screenScope.dragSourceIdx === dockItem.index && !dropCommitTimer.running) {
                                                    screenScope._resetDragState()
                                                }
                                            }

                                            Rectangle {
                                                visible: dockItem.isSeparator && !DockConfig.macosAnimation
                                                anchors.centerIn: parent
                                                width:  surfaceRoot.isHorizontal ? 1 : Math.round((screenScope._effectiveIconSize + 8) * 0.55)
                                                height: surfaceRoot.isHorizontal ? Math.round((screenScope._effectiveIconSize + 8) * 0.55) : 1
                                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                                                radius: 1
                                                opacity: screenScope._showSep ? 1.0 : 0.0
                                                Behavior on opacity {
                                                    enabled: Theme.animationsEnabled
                                                    NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
                                                }
                                            }

                                            MouseArea {
                                                id: itemMa
                                                anchors.fill: parent
                                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                                cursorShape: dockItem._isDragged
                                                    ? Qt.DragMoveCursor
                                                    : Qt.PointingHandCursor
                                                readonly property bool containsPress: pressed && containsMouse
                                                hoverEnabled: true

                                                property real _pressStartX: 0
                                                property real _pressStartY: 0
                                                property real _pressStartAxis: 0
                                                property real _pressStartPerp: 0

                                                function _beginDrag(startX, startY) {
                                                    if (!dockItem._canDrag || screenScope.dragActive) return
                                                    previewMenu.close()
                                                    screenScope._dragMode = true
                                                    screenScope.dragSnapping = false
                                                    screenScope.dragSourceIdx = dockItem.index
                                                    screenScope.dragTargetIdx = dockItem.index
                                                    screenScope.dragAxisOffset = 0
                                                    screenScope.dragPerpOffset = 0
                                                    var p = mapToItem(itemsArea, startX, startY)
                                                    _pressStartAxis = surfaceRoot.isHorizontal ? p.x : p.y
                                                    _pressStartPerp = surfaceRoot.isHorizontal ? p.y : p.x
                                                }

                                                onPressed: (mouse) => {
                                                    _pressStartX = mouse.x
                                                    _pressStartY = mouse.y
                                                    if (mouse.button === Qt.LeftButton) {
                                                        screenScope.pressedIndex = index
                                                    }
                                                }

                                                onPressedChanged: {
                                                    if (!pressed && screenScope.pressedIndex === index) {
                                                        screenScope.pressedIndex = -1
                                                    }
                                                }

                                                pressAndHoldInterval: 220
                                                onPressAndHold: (mouse) => {
                                                    if (mouse.button === Qt.LeftButton && dockItem._canDrag && !screenScope.dragActive) {
                                                        _beginDrag(_pressStartX, _pressStartY)
                                                    }
                                                }

                                                onPositionChanged: (mouse) => {
                                                    var pArea = mapToItem(itemsArea, mouse.x, mouse.y)
                                                    var curAxis = surfaceRoot.isHorizontal ? pArea.x : pArea.y
                                                    var curPerp = surfaceRoot.isHorizontal ? pArea.y : pArea.x
                                                    screenScope._mouseCoordFromCenter = surfaceRoot.isHorizontal
                                                        ? (pArea.x - dockHitArea.width / 2)
                                                        : (pArea.y - dockHitArea.height / 2)

                                                    if (pressed && (mouse.buttons & Qt.LeftButton) && !screenScope.dragActive && dockItem._canDrag) {
                                                        var diffAxis = surfaceRoot.isHorizontal ? (mouse.x - _pressStartX) : (mouse.y - _pressStartY)
                                                        if (Math.abs(diffAxis) > 6) {
                                                            _beginDrag(_pressStartX, _pressStartY)
                                                        }
                                                    }

                                                    if (screenScope.dragActive && screenScope.dragSourceIdx === dockItem.index && !screenScope.dragSnapping) {
                                                        var rawDeltaAxis = curAxis - _pressStartAxis
                                                        var deltaAxis = screenScope._clampDragAxisOffset(rawDeltaAxis, dockItem.index)
                                                        var deltaPerp = curPerp - _pressStartPerp
                                                        screenScope.dragAxisOffset = deltaAxis
                                                        screenScope.dragPerpOffset = Math.max(-18, Math.min(18, deltaPerp * 0.35))

                                                        var slotShift = Math.round(deltaAxis / screenScope._cellPitch)
                                                        var tgt = Math.max(screenScope._pinnedIndexStart, Math.min(screenScope._pinnedIndexEnd, screenScope.dragSourceIdx + slotShift))
                                                        screenScope.dragTargetIdx = tgt
                                                    }
                                                }

                                                onReleased: (mouse) => {
                                                    if (screenScope.pressedIndex === index) {
                                                        screenScope.pressedIndex = -1
                                                    }
                                                    if (screenScope.dragActive && screenScope.dragSourceIdx === dockItem.index) {
                                                        var src = screenScope.dragSourceIdx
                                                        var tgt = screenScope.dragTargetIdx
                                                        var srcId = (dockItems[src] && dockItems[src].appId) ? dockItems[src].appId : ""
                                                        var tgtId = (dockItems[tgt] && dockItems[tgt].appId) ? dockItems[tgt].appId : ""

                                                        var snapDelta = (tgt - src) * screenScope._cellPitch
                                                        screenScope._snapDragTo(snapDelta)

                                                        dropCommitTimer.srcAppId = srcId
                                                        dropCommitTimer.tgtAppId = tgtId
                                                        dropCommitTimer.restart()
                                                        return
                                                    }
                                                }

                                                onCanceled: {
                                                    if (screenScope.pressedIndex === index) {
                                                        screenScope.pressedIndex = -1
                                                    }
                                                    if (screenScope.dragActive && screenScope.dragSourceIdx === dockItem.index) {
                                                        screenScope._resetDragState()
                                                    }
                                                }

                                                onClicked: (mouse) => {
                                                    if (screenScope.dragActive) return
                                                    if (dockItem.isSeparator) return
                                                    if (mouse.button === Qt.LeftButton) {
                                                        if (previewMenu.isMenuMode) previewMenu.close()
                                                        if (dockItem.hasInstance) {
                                                            var addr = dockItem.item.toplevels[0].address || ""
                                                            if (addr) {
                                                                if (!addr.startsWith("0x")) addr = "0x" + addr
                                                                if (DockConfig.focusRestoreCursor) {
                                                                    cursorPosProc.pendingAddr = addr
                                                                    cursorPosProc.command = ["hyprctl", "cursorpos"]
                                                                    cursorPosProc.running = false
                                                                    cursorPosProc.running = true
                                                                } else {
                                                                    Hyprland.dispatch("hl.dsp.focus({window=\"address:" + addr + "\"})")
                                                                }
                                                            }
                                                        } else if (dockItem.item.app) {
                                                            AppService.launch(dockItem.item.app)
                                                        }
                                                    } else if (mouse.button === Qt.MiddleButton) {
                                                        if (dockItem.hasInstance) {
                                                            previewOpenTimer.stop()
                                                            var force = (mouse.modifiers & Qt.ShiftModifier) !== 0
                                                            var targetAddr = ""

                                                            if (previewMenu.active && previewMenu.currentItem === dockItem.item && previewMenu.windows.length > 0) {
                                                                targetAddr = previewMenu.windows[0].address
                                                                previewMenu.closeWindow(targetAddr, force)
                                                            } else {
                                                                if (previewMenu.active) previewMenu.closeImmediate()
                                                                var tls = dockItem.item.toplevels || []
                                                                var live = ({})
                                                                var activeTls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
                                                                for (var li = 0; li < activeTls.length; li++) {
                                                                    var la = activeTls[li].address || ""
                                                                    if (la && !la.startsWith("0x")) la = "0x" + la
                                                                    if (la) live[la] = true
                                                                }
                                                                for (var t = 0; t < tls.length; t++) {
                                                                    var addr = tls[t].address || ""
                                                                    if (addr && !addr.startsWith("0x")) addr = "0x" + addr
                                                                    if (addr && live[addr]) {
                                                                        targetAddr = addr
                                                                        break
                                                                    }
                                                                }
                                                                if (!targetAddr && tls.length > 0) {
                                                                    targetAddr = tls[0].address || ""
                                                                    if (targetAddr && !targetAddr.startsWith("0x")) targetAddr = "0x" + targetAddr
                                                                }
                                                                if (targetAddr) {
                                                                    if (force)
                                                                        Hyprland.dispatch("hl.dsp.window.kill({window=\"address:" + targetAddr + "\"})")
                                                                    else
                                                                        Hyprland.dispatch("hl.dsp.window.close({window=\"address:" + targetAddr + "\"})")
                                                                }
                                                            }
                                                        }
                                                    } else if (mouse.button === Qt.RightButton) {
                                                        var curId = previewMenu.currentItem ? (previewMenu.currentItem.appId || previewMenu.currentItem.windowClass) : null
                                                        var thisId = dockItem.item ? (dockItem.item.appId || dockItem.item.windowClass) : null
                                                        if (previewMenu.isMenuMode && curId && thisId && curId === thisId) {
                                                            previewMenu.close()
                                                            return
                                                        }
                                                        var pos = dockItem.mapToItem(null, dockItem.width/2, dockItem.height/2)
                                                        var off = screenScope._previewOffset
                                                        previewMenu.openMenuFor(dockItem.item, screenScope.modelData,
                                                                                pos.x, pos.y, surfaceRoot.myPosition,
                                                                                off)
                                                    }
                                                }
                                            }

                                            Timer {
                                                id: previewOpenTimer
                                                interval: 50
                                                repeat: false
                                                onTriggered: {
                                                    if (!DockConfig.showWindowPreviews) return
                                                    if (!dockItem.hasInstance) return
                                                    if (modelData.closing) return
                                                    if (previewMenu.isMenuMode) return
                                                    var pos = dockItem.mapToItem(null, dockItem.width/2, dockItem.height/2)
                                                    var off = screenScope._previewOffset
                                                    previewMenu.openFor(dockItem.item, screenScope.modelData,
                                                                        pos.x, pos.y, surfaceRoot.myPosition,
                                                                        off)
                                                }
                                            }

                                            HoverHandler {
                                                id: itemHov
                                                onHoveredChanged: {
                                                    if (screenScope._dragMode) return
                                                    if (previewMenu.isMenuMode) return

                                                    if (hovered) {
                                                        if (DockConfig.showWindowPreviews && dockItem.hasInstance && !modelData.closing) {
                                                            previewMenu.cancelClose()
                                                            previewOpenTimer.stop()
                                                            var pos = dockItem.mapToItem(null, dockItem.width/2, dockItem.height/2)
                                                            var off = screenScope._previewOffset
                                                            previewMenu.openFor(dockItem.item, screenScope.modelData,
                                                                                pos.x, pos.y, surfaceRoot.myPosition,
                                                                                off)
                                                        } else if (previewMenu.active) {
                                                            previewMenu.cancelClose()
                                                            previewOpenTimer.stop()
                                                            previewMenu.scheduleClose()
                                                        }
                                                    } else {
                                                        previewOpenTimer.stop()
                                                    }
                                                }
                                            }

                                            onHasInstanceChanged: {
                                                if (hasInstance && item && item.appId) {
                                                    AppService.markFinished(item.appId)
                                                }
                                            }

                                            Loader {
                                                anchors.centerIn: parent
                                                active: !dockItem.isSeparator && !DockConfig.macosAnimation
                                                sourceComponent: DockIconVisual {
                                                    item: dockItem.item
                                                    effectiveIconSize: screenScope._effectiveIconSize
                                                    isLaunching: AppService.isAppLaunching(dockItem.item.appId, dockItem.fallbackIcon)
                                                    isPressed: itemMa.containsPress
                                                    closeScale: dockItem._closeScale
                                                    closeOpacity: dockItem._closeOpacity
                                                    fallbackIcon: dockItem.fallbackIcon
                                                    hovered: itemHov.hovered
                                                    showIndicators: true
                                                    effectivePosition: surfaceRoot.myPosition
                                                    isHorizontal: surfaceRoot.isHorizontal
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── Capa Wayland de Render Independiente (qs-dock-icons) ───────────
                    PanelWindow {
                        id: dockIconsWin
                        screen: screenScope.modelData
                        visible: root._isReady && DockConfig.enabled && DockConfig.macosAnimation
                                 && screenScope.visibleItems.length > 0 && dockWin.visible && !surfaceRoot._exiting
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

                        WlrLayershell.margins.bottom: surfaceRoot.myPosition === "bottom" ? Math.round(DockConfig.effectiveEdgeGap + surfaceRoot._effectiveSlide) : 0
                        WlrLayershell.margins.top:    surfaceRoot.myPosition === "top"    ? Math.round(DockConfig.effectiveEdgeGap + surfaceRoot._effectiveSlide) : 0
                        WlrLayershell.margins.left:   surfaceRoot.myPosition === "left"   ? Math.round(DockConfig.effectiveEdgeGap + surfaceRoot._effectiveSlide) : 0
                        WlrLayershell.margins.right:  surfaceRoot.myPosition === "right"  ? Math.round(DockConfig.effectiveEdgeGap + surfaceRoot._effectiveSlide) : 0

                        Item {
                            id: overlayCard
                            anchors.horizontalCenter: surfaceRoot.isHorizontal ? parent.horizontalCenter : undefined
                            anchors.verticalCenter:   !surfaceRoot.isHorizontal ? parent.verticalCenter : undefined
                            anchors.verticalCenterOffset: !surfaceRoot.isHorizontal ? screenScope._verticalCenterOffset : 0
                            anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : undefined
                            anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : undefined
                            anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : undefined
                            anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : undefined

                            width:  surfaceRoot.isHorizontal ? card.width : screenScope._thick
                            height: surfaceRoot.isHorizontal ? screenScope._thick : card.height

                            Item {
                                id: overlayItemsArea
                                anchors.fill: parent
                                clip: screenScope._isOverflowingFloor

                                Repeater {
                                    model: DockConfig.macosAnimation ? screenScope.visibleItems : []

                                    delegate: Item {
                                        id: overlayItem
                                        required property var modelData
                                        required property int index

                                        readonly property var item: modelData
                                        readonly property bool isSeparator: !!modelData.isSeparator
                                        readonly property bool hasInstance: !isSeparator && item.toplevels && item.toplevels.length > 0
                                        readonly property string fallbackIcon: (!isSeparator && item.windowClass) ? item.windowClass : ""

                                        readonly property bool _isDragged: screenScope.dragSourceIdx === index
                                        readonly property int _visualIdx: {
                                            if (!screenScope.dragActive) return index
                                            if (isSeparator || !modelData.pinned) return index
                                            if (index === screenScope.dragSourceIdx) return index
                                            var src = screenScope.dragSourceIdx
                                            var tgt = screenScope.dragTargetIdx
                                            if (src < tgt) {
                                                if (index > src && index <= tgt) return index - 1
                                            } else if (src > tgt) {
                                                if (index >= tgt && index < src) return index + 1
                                            }
                                            return index
                                        }
                                        readonly property real _reflowDelta: screenScope.dragActive ? (_visualIdx - index) * screenScope._cellPitch : 0
                                        property real _reflowOff: 0
                                        on_ReflowDeltaChanged: {
                                            if (_isDragged || !screenScope.dragActive) {
                                                _reflowOff = 0
                                                return
                                            }
                                            _reflowOff = _reflowDelta
                                        }
                                        Behavior on _reflowOff {
                                            enabled: Theme.animationsEnabled && !_isDragged && screenScope.dragActive
                                            NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
                                        }

                                        readonly property real currentScale: (screenScope._magData.scales && screenScope._magData.scales.length > index)
                                            ? screenScope._magData.scales[index]
                                            : 1.0
                                        readonly property real currentCenter: (screenScope._magData.centers && screenScope._magData.centers.length > index)
                                            ? screenScope._magData.centers[index]
                                            : 0
                                        readonly property real _sepDim: screenScope._showSep ? screenScope._sepSize : 0
                                        readonly property real baseDim: isSeparator ? _sepDim : (screenScope._effectiveIconSize + 8)

                                        visible: !isSeparator || screenScope._showSep || currentScale > 0.5

                                        width:  surfaceRoot.isHorizontal ? baseDim : (screenScope._effectiveIconSize + 8)
                                        height: surfaceRoot.isHorizontal ? (screenScope._effectiveIconSize + 8) : baseDim

                                        readonly property real _startOff: {
                                            if (screenScope._isOverflowingFloor) {
                                                return screenScope._pad - screenScope._animatedScrollOffset
                                            }
                                            var cardLen = surfaceRoot.isHorizontal ? card.width : card.height
                                            var restLen = 0
                                            if (screenScope._magData.w0) {
                                                for (var w = 0; w < screenScope._magData.w0.length; w++) {
                                                    restLen += screenScope._magData.w0[w] + screenScope._effectiveIconSpacing
                                                }
                                                if (restLen > 0) restLen -= screenScope._effectiveIconSpacing
                                            }
                                            return Math.max(screenScope._pad, (cardLen - restLen) / 2)
                                        }

                                        x: surfaceRoot.isHorizontal
                                           ? Math.round(_startOff + currentCenter - width / 2)
                                           : (surfaceRoot.myPosition === "right"
                                              ? (parent.width - Math.round((screenScope._baseThick + width) / 2))
                                              : Math.round((screenScope._baseThick - width) / 2))
                                        y: surfaceRoot.isHorizontal
                                           ? (surfaceRoot.myPosition === "top"
                                              ? Math.round((screenScope._baseThick - height) / 2)
                                              : (parent.height - Math.round((screenScope._baseThick + height) / 2)))
                                           : Math.round(_startOff + currentCenter - height / 2)

                                        transformOrigin: {
                                            switch (surfaceRoot.myPosition) {
                                                case "bottom": return Item.Bottom
                                                case "top":    return Item.Top
                                                case "left":   return Item.Left
                                                case "right":  return Item.Right
                                                default:       return Item.Bottom
                                            }
                                        }

                                        z: _isDragged ? 100 : Math.round(currentScale * 10)
                                        scale: isSeparator ? 1.0 : (_isDragged ? currentScale * 1.08 : currentScale)
                                        Behavior on scale {
                                            enabled: Theme.animationsEnabled && _isDragged
                                            NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
                                        }

                                        transform: Translate {
                                            readonly property real _safeAxisDrag: _isDragged
                                                ? Math.max(-(overlayItem.x - screenScope._pad), Math.min((overlayItemsArea.width - overlayItem.width - screenScope._pad) - overlayItem.x, screenScope.dragAxisOffset))
                                                : 0
                                            readonly property real _safeVertDrag: _isDragged
                                                ? Math.max(-(overlayItem.y - screenScope._pad), Math.min((overlayItemsArea.height - overlayItem.height - screenScope._pad) - overlayItem.y, screenScope.dragAxisOffset))
                                                : 0
                                            x: surfaceRoot.isHorizontal
                                               ? (_isDragged ? _safeAxisDrag : overlayItem._reflowOff)
                                               : (_isDragged ? screenScope.dragPerpOffset : 0)
                                            y: surfaceRoot.isHorizontal
                                               ? (_isDragged ? screenScope.dragPerpOffset : 0)
                                               : (_isDragged ? _safeVertDrag : overlayItem._reflowOff)
                                        }

                                        property real _animScale: (modelData.pinned || isSeparator || modelData.closing || !screenScope._settled || screenScope._overlayAnimatedIds[modelData.appId]) ? 1.0 : 0.0
                                        property real _animOpacity: (modelData.pinned || isSeparator || modelData.closing || !screenScope._settled || screenScope._overlayAnimatedIds[modelData.appId]) ? 1.0 : 0.0

                                        NumberAnimation {
                                            id: _overlaySpawnScaleAnim
                                            target: overlayItem
                                            property: "_animScale"
                                            to: 1.0
                                            duration: Math.max(60, Math.round(screenScope._animSpawnCloseDuration * 0.60))
                                            easing.type: Easing.OutBack
                                        }
                                        NumberAnimation {
                                            id: _overlaySpawnOpacityAnim
                                            target: overlayItem
                                            property: "_animOpacity"
                                            to: 1.0
                                            duration: Math.max(40, Math.round(screenScope._animSpawnCloseDuration * 0.45))
                                            easing.type: Easing.OutCubic
                                        }
                                        Timer {
                                            id: _overlaySpawnDelayTimer
                                            interval: 50
                                            repeat: false
                                            onTriggered: {
                                                _overlaySpawnScaleAnim.restart()
                                                _overlaySpawnOpacityAnim.restart()
                                            }
                                        }

                                        NumberAnimation {
                                            id: _overlayCloseScaleAnim
                                            target: overlayItem
                                            property: "_animScale"
                                            from: 1.0
                                            to: 0
                                            duration: screenScope._animSpawnCloseDuration
                                            easing.type: Easing.InBack
                                        }
                                        NumberAnimation {
                                            id: _overlayCloseFadeAnim
                                            target: overlayItem
                                            property: "_animOpacity"
                                            to: 0
                                            duration: Math.round(screenScope._animSpawnCloseDuration * 0.75)
                                            easing.type: Easing.InCubic
                                        }

                                        onModelDataChanged: {
                                            if (modelData && modelData.closing) {
                                                _overlayCloseScaleAnim.restart()
                                                _overlayCloseFadeAnim.restart()
                                            }
                                        }

                                        Component.onCompleted: {
                                            if (modelData.pinned || isSeparator) return
                                            if (modelData.closing) {
                                                _overlayCloseScaleAnim.start()
                                                _overlayCloseFadeAnim.start()
                                                return
                                            }
                                            if (screenScope._overlayAnimatedIds[modelData.appId]) return
                                            screenScope._overlayAnimatedIds[modelData.appId] = true
                                            if (!screenScope._settled) return

                                            _animScale = 0.0
                                            _animOpacity = 0.0
                                            _overlaySpawnDelayTimer.restart()
                                        }

                                        Rectangle {
                                            visible: overlayItem.isSeparator
                                            anchors.centerIn: parent
                                            width:  surfaceRoot.isHorizontal ? 1 : Math.round((screenScope._effectiveIconSize + 8) * 0.55)
                                            height: surfaceRoot.isHorizontal ? Math.round((screenScope._effectiveIconSize + 8) * 0.55) : 1
                                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                                            radius: 1
                                            opacity: screenScope._showSep ? 1.0 : 0.0
                                            Behavior on opacity {
                                                enabled: Theme.animationsEnabled
                                                NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
                                            }
                                        }

                                        DockIconVisual {
                                            visible: !overlayItem.isSeparator
                                            anchors.centerIn: parent
                                            item: overlayItem.item
                                            effectiveIconSize: screenScope._effectiveIconSize
                                            isLaunching: AppService.isAppLaunching(overlayItem.item.appId, overlayItem.fallbackIcon)
                                            renderScale: Math.max(2.0, DockConfig.macosScale)
                                            isPressed: (screenScope.pressedIndex === index && !DockConfig.macosAnimation)
                                            closeScale: overlayItem._animScale
                                            closeOpacity: overlayItem._animOpacity
                                            fallbackIcon: overlayItem.fallbackIcon
                                            hovered: false
                                            showIndicators: true
                                            effectivePosition: surfaceRoot.myPosition
                                            isHorizontal: surfaceRoot.isHorizontal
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
        }
    }

    Component.onDestruction: {
        if (_clientsProc.running)     _clientsProc.running     = false
        if (_pinnedReadProc.running)  _pinnedReadProc.running  = false
        if (_pinnedWriteProc.running) _pinnedWriteProc.running = false
    }
}