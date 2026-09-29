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

import quickshell 1.0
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
                    root._clientsMap = map
                    root._clientsMapLoaded = true
                } catch(e) {
                    console.warn("[Dock] Failed to parse hyprctl clients JSON:", e.message)
                }
            }
        }
    }

    // ── Persistencia de pinnedApps entre reloads ──────────────────────────
    // DockConfig.pinnedApps no tiene backing en disco por sí mismo; lo
    // guardamos en ~/.local/share/quickshell/dock_pinned.json.
    // _pinnedLoaded evita que la escritura corra antes de que la lectura
    // inicial termine (race condition: default [] sobrescribiría el archivo).
    property bool _pinnedLoaded: false

    Process {
        id: _pinnedReadProc
        command: ["sh", "-c",
            "cat \"$HOME/.local/share/quickshell/dock_pinned.json\" 2>/dev/null || echo '[]'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var arr = JSON.parse(text.trim())
                    if (Array.isArray(arr) && arr.length > 0)
                        DockConfig.pinnedApps = arr
                } catch(e) {
                    console.warn("[Dock] Failed to load pinned apps:", e.message)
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
    Timer {
        id: _autohidePoll
        interval: 1000
        repeat: true
        running: DockConfig.autoHide && DockConfig.enabled
        onTriggered: {
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
            _clientsProc.running = false
            _clientsProc.running = true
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
                var _trigger = Hyprland.toplevels?.count ?? 0
                var out = []
                var tls = Hyprland.toplevels?.values ?? []
                var allWs = DockConfig.scope === "all_workspaces"
                var monName = modelData?.name ?? ""
                for (var i = 0; i < tls.length; i++) {
                    var ws = tls[i].workspace
                    if (allWs) {
                        var mon = ws?.monitor?.name
                        if (!mon || mon === monName) out.push(tls[i])
                    } else {
                        var wsId = ws?.id ?? -2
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
                var tls = Hyprland.toplevels?.values ?? []
                for (var i = 0; i < tls.length; i++) {
                    var wsId = tls[i].workspace?.id ?? -2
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

                // Purga _animatedIds de appIds ya no presentes.
                var kept = ({})
                for (var k in _animatedIds)
                    if (present[k]) kept[k] = true
                _animatedIds = kept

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
            // Press-and-hold sobre un icono pinned activa modo reorden.
            // Source/target son índices dentro de dockItems (= visibleItems
            // mientras no haya cambios). El target se clampea a [0, pinnedCount-1].
            property int dragSourceIdx: -1
            property int dragTargetIdx: -1
            readonly property bool dragActive: dragSourceIdx >= 0
            // FIX: Trackear si estamos en modo drag para evitar conflictos con hover
            property bool _dragMode: false

            // Unused process placeholder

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

            // Pitch entre slots: tamaño de un slot + spacing.
            readonly property int _cellPitch: (DockConfig.iconSize + 8) + DockConfig.iconSpacing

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
                interval: Math.max(60, Math.round(screenScope._animDragHoverDuration * 0.95))
                repeat: false
                property string srcAppId: ""
                property string tgtAppId: ""
                onTriggered: {
                    var s = srcAppId
                    var t = tgtAppId
                    srcAppId = ""
                    tgtAppId = ""
                    // Limpiar drag state ANTES del commit para que la
                    // re-evaluación de dockItems no encuentre dragSourceIdx
                    // apuntando a un índice cuyo delegate va a reciclarse.
                    screenScope.dragSourceIdx = -1
                    screenScope.dragTargetIdx = -1
                    screenScope._commitReorder(s, t)
                }
            }

            // ── Modelo de items (pinned + separator + running) ─────────────
            readonly property var dockItems: {
                if (!root._isReady) return []

                // Leer _clientsMap aquí garantiza que este binding se re-evalúa
                // cuando el mapa se actualiza tras hyprctl clients -j.
                var _map = root._clientsMap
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
                    var key = matched?.id ?? ("__cls:" + ident.cls.toLowerCase())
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
                    if (title === "qs-config" || cls === "qs-config" || initCls === "qs-config") {
                        return { cls: "qs-config", title: "qs-config" }
                    }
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
                if (iTitle === "qs-config" || iCls === "qs-config" || iInitCls === "qs-config") {
                    return { cls: "qs-config", title: "qs-config" }
                }
                return { cls: iCls || iInitCls || iTitle, title: iTitle }
            }

            // Compat wrapper: retorna solo la class/ident string.
            function _clsFromMap(tl, map) {
                return _identFromMap(tl, map).cls
            }



            // ── Dimensiones del dock (estimadas para overlap check + render) ─
            readonly property int _pad: Math.max(4, Math.round(DockConfig.iconSpacing * 0.5))
            readonly property int _itemH: DockConfig.iconSize + 8
            readonly property int _sepSize: Math.max(2, DockConfig.iconSpacing / 2)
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
            readonly property int _contentLen: {
                var n = _runningCount
                var sz = DockConfig.iconSize + 8
                var base = Math.max(1, n) * sz + Math.max(0, n - 1) * DockConfig.iconSpacing + _pad * 2
                if (_showSep) {
                    // El separador es un ítem EXTRA en el GridLayout: suma su ancho
                    // propio (_sepSize) más un columnSpacing adicional entre él y sus
                    // vecinos. Ejemplo: [pinned | sep | running] → sz + sp + sepSz + sp + sz.
                    base += _sepSize + DockConfig.iconSpacing
                }
                return base
            }

            readonly property int _topBarClearance: (BarStyleConfig.barPosition === "top" ? (BarStyleConfig.barHeight + 24) : 16)
            readonly property int _bottomBarClearance: (BarStyleConfig.barPosition === "bottom" ? (BarStyleConfig.barHeight + 24) : 16)
            readonly property int _maxVerticalLen: Math.max(100, (modelData?.height ?? 1080) - _topBarClearance - _bottomBarClearance)
            readonly property int _maxHorizontalLen: Math.max(100, (modelData?.width ?? 1920) - 40)
            readonly property int _verticalCenterOffset: Math.round((_topBarClearance - _bottomBarClearance) / 2)

            readonly property int _dynLen: DockConfig.widthMode === "fixed"
                ? Math.min(DockConfig.fixedSize, isHorizontal ? _maxHorizontalLen : _maxVerticalLen)
                : Math.min(_contentLen, isHorizontal ? _maxHorizontalLen : _maxVerticalLen)

            // ── Magnificación macOS (efecto onda parabólica) ──────────────
            property real _mouseCoordFromCenter: 0
            property bool _isHoveringDock: false
            property int pressedIndex: -1
            readonly property int _baseThick: screenScope._itemH + 6
            readonly property int _extraHeadroom: Math.round((DockConfig.iconSize + 8) * (DockConfig.macosScale - 1.0)) + 48
            readonly property int _thick: _baseThick + (DockConfig.macosAnimation ? screenScope._extraHeadroom : 0)
            readonly property int _previewOffset: _baseThick + DockConfig.effectiveEdgeGap + (DockConfig.macosAnimation ? (Math.round((DockConfig.iconSize + 8) * (DockConfig.macosScale - 1.0)) + 14) : 0)

            readonly property real _magHoverTarget: (DockConfig.macosAnimation && _isHoveringDock && !dragActive && !previewMenu.isMenuMode) ? 1.0 : 0.0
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
                var baseSz = DockConfig.iconSize + 8
                var sp = DockConfig.iconSpacing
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

                var pitch = baseSz + sp
                var radius = spread * pitch
                var deltaMax = (maxScale - 1.0) * prog

                var u = screenScope._mouseCoordFromCenter + totalRestLen / 2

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

                var centers = new Array(n)
                var cumE = 0
                var halfTotalExp = totalExp / 2
                for (var k = 0; k < n; k++) {
                    centers[k] = restCenters[k] + cumE + deltaW[k] / 2 - halfTotalExp
                    cumE += deltaW[k]
                }

                return { scales: scales, centers: centers, totalExpansion: totalExp, w0: w0 }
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
                var monX = _monitor?.x ?? 0
                var monY = _monitor?.y ?? 0
                var sw = modelData?.width ?? 1920
                var sh = modelData?.height ?? 1080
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

            // ── Proximidad de ventanas y rebote de luz ambiental (macOS) ──
            // Devuelve { proximity, toplevel, client } para muestreo de color.
            readonly property var _closestWindowInfo: {
                if (!DockConfig.borderEnabled || DockConfig.borderColorMode === "custom")
                    return { proximity: 0.0, toplevel: null, client: null }
                var tls = screenScope._currentWsToplevels
                if (!tls || tls.length === 0)
                    return { proximity: 0.0, toplevel: null, client: null }
                var _map = root._clientsMap
                var dr = screenScope._dockRect
                var maxSenseDist = 180.0
                var minDistance = maxSenseDist
                var closestTl = null
                var closestClient = null

                for (var i = 0; i < tls.length; i++) {
                    var t = tls[i]
                    var addr = t.address || ""
                    if (addr && !addr.startsWith("0x")) addr = "0x" + addr
                    var c = _map[addr] || t.lastIpcObject
                    if (!c || !c.at || !c.size || c.at.length < 2 || c.size.length < 2) continue
                    if (c.fullscreen) continue
                    if (!c.floating) continue // Solo flotantes para ambient

                    var wx = c.at[0]
                    var wy = c.at[1]
                    var ww = c.size[0]
                    var wh = c.size[1]
                    if (ww <= 0 || wh <= 0) continue

                    var dx = 0
                    if (dr.x > wx + ww) dx = dr.x - (wx + ww)
                    else if (wx > dr.x + dr.width) dx = wx - (dr.x + dr.width)

                    var dy = 0
                    if (dr.y > wy + wh) dy = dr.y - (wy + wh)
                    else if (wy > dr.y + dr.height) dy = wy - (dr.y + dr.height)

                    var dist = Math.sqrt(dx * dx + dy * dy)
                    if (dist < minDistance) {
                        minDistance = dist
                        closestTl = t
                        closestClient = c
                        if (minDistance <= 0) break
                    }
                }

                if (minDistance >= maxSenseDist || !closestTl)
                    return { proximity: 0.0, toplevel: null, client: null }
                var prox = Math.max(0.0, Math.min(1.0, 1.0 - (minDistance / maxSenseDist)))
                return { proximity: prox, toplevel: closestTl, client: closestClient }
            }
            readonly property real _windowProximityRaw: _closestWindowInfo.proximity

            property real _windowProximity: _windowProximityRaw
            Behavior on _windowProximity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
            }

            readonly property bool _dockBorderIsGradient: DockConfig.borderEnabled
                && DockConfig.borderGradientEnabled
                && DockConfig.borderColorMode !== "ambient"

            // Color muestreado de la ventana más cercana (via ScreencopyView)
            property color _ambientSampledColor: Qt.rgba(0.5, 0.5, 0.5, 1.0)
            Behavior on _ambientSampledColor {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 600; easing.type: Easing.OutCubic }
            }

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

                // Modo "ambient" — mezcla color real muestreado con accent del tema
                var sampled = screenScope._ambientSampledColor
                var accent = Theme.accent
                // Cuando prox alto, más peso del color muestreado (máx 70%)
                var blendFactor = prox * 0.7
                var r = accent.r * (1 - blendFactor) + sampled.r * blendFactor
                var g = accent.g * (1 - blendFactor) + sampled.g * blendFactor
                var b = accent.b * (1 - blendFactor) + sampled.b * blendFactor
                var baseA = Math.min(1.0, (Theme.isDark ? 0.22 : 0.35) + 0.35 * prox)
                return Qt.rgba(
                    Math.min(1.0, r * 1.1),
                    Math.min(1.0, g * 1.1),
                    Math.min(1.0, b * 1.1),
                    baseA
                )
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
            readonly property bool _shouldShow: root._isReady && (!DockConfig.autoHide || _hovered || !_stableOverlap || previewMenu.active)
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
                    var fMon = Hyprland.focusedMonitor?.name ?? ""
                    var isThisMon = !fMon || fMon === (screenScope.modelData?.name ?? "")
                    if (screenScope.isEdgeSensorHovered && isThisMon) {
                        screenScope._activateHover()
                    }
                }
            }

            Timer {
                id: hideDebounce
                interval: 400
                repeat: false
                onTriggered: screenScope._hovered = false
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
                    var currentMon = Hyprland.focusedMonitor?.name ?? ""
                    if (currentMon && currentMon !== (screenScope.modelData?.name ?? "")) {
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
                    property real _posOffset: screenScope._hadPositionChange ? _offscreenTarget : 0
                    readonly property real _effectiveSlide: screenScope._slide + _posOffset

                    NumberAnimation {
                        id: entryPosAnim
                        target: surfaceRoot
                        property: "_posOffset"
                        to: 0
                        duration: Theme.animationsEnabled ? 280 : 0
                        easing.type: Easing.OutCubic
                    }

                    NumberAnimation {
                        id: exitPosAnim
                        target: surfaceRoot
                        property: "_posOffset"
                        to: surfaceRoot._offscreenTarget
                        duration: Theme.animationsEnabled ? 240 : 0
                        easing.type: Easing.InCubic
                        onFinished: {
                            if (dockLoaderA.item === surfaceRoot) screenScope._aActive = false
                            else if (dockLoaderB.item === surfaceRoot) screenScope._bActive = false
                        }
                    }

                    function startExitAnimation() {
                        if (_exiting) return
                        _exiting = true
                        exitPosAnim.restart()
                    }

                    Component.onCompleted: {
                        myPosition = DockConfig.position // Snapshot inmutable al instanciar
                        if (screenScope._hadPositionChange) {
                            entryPosAnim.restart()
                        }
                    }

                    // ── Edge sensor invisible ──────────────────────────────────────
                    PanelWindow {
                        id: edgeSensor
                        screen: screenScope.modelData
                        visible: root._isReady && DockConfig.autoHide && DockConfig.enabled && screenScope.visibleItems.length > 0 && !surfaceRoot._exiting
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

                            width:  card.width
                            height: card.height

                            HoverHandler {
                                id: dockHoverHandler
                                onPointChanged: {
                                    screenScope._mouseCoordFromCenter = surfaceRoot.isHorizontal
                                        ? (point.position.x - dockHitArea.width / 2)
                                        : (point.position.y - dockHitArea.height / 2)
                                }
                                onHoveredChanged: {
                                    screenScope.isDockHovered = hovered
                                    if (hovered) {
                                        edgeDwellTimer.stop()
                                        hideDebounce.stop()
                                        revealGuard.stop()
                                        screenScope._hovered = true
                                        screenScope._isHoveringDock = true
                                        screenScope._mouseCoordFromCenter = surfaceRoot.isHorizontal
                                            ? (point.position.x - dockHitArea.width / 2)
                                            : (point.position.y - dockHitArea.height / 2)
                                    } else {
                                        screenScope._isHoveringDock = false
                                        if (!screenScope.isEdgeSensorHovered && !revealGuard.running && !previewMenu.active)
                                            hideDebounce.restart()

                                        if (previewMenu.active)
                                            previewMenu.scheduleClose()
                                    }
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
                                width:  surfaceRoot.isHorizontal ? Math.max(screenScope._baseThick, (screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen) + _extraCardLen) : screenScope._baseThick
                                height: surfaceRoot.isHorizontal ? screenScope._baseThick : Math.max(screenScope._baseThick, (screenScope._animLen > 0 ? screenScope._animLen : screenScope._dynLen) + _extraCardLen)

                                anchors.horizontalCenter: surfaceRoot.isHorizontal ? parent.horizontalCenter : undefined
                                anchors.verticalCenter:   !surfaceRoot.isHorizontal ? parent.verticalCenter : undefined
                                anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : undefined
                                anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : undefined
                                anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : undefined
                                anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : undefined

                                readonly property var _gradientGeom: {
                                    var w = width
                                    var h = height
                                    var ang = (DockConfig.borderGradientAngle !== undefined ? DockConfig.borderGradientAngle : 90) % 360
                                    var rad = ang * Math.PI / 180.0
                                    var ux = Math.cos(rad)
                                    var uy = Math.sin(rad)
                                    var cx = w / 2.0
                                    var cy = h / 2.0
                                    return {
                                        x1: cx - ux * (w / 2.0),
                                        y1: cy - uy * (h / 2.0),
                                        x2: cx + ux * (w / 2.0),
                                        y2: cy + uy * (h / 2.0)
                                    }
                                }

                                Shape {
                                    id: cardBorderGradient
                                    anchors.fill: parent
                                    visible: DockConfig.borderEnabled && screenScope._dockBorderIsGradient
                                    layer.enabled: true
                                    layer.samples: 4

                                    ShapePath {
                                        strokeWidth: 0
                                        strokeColor: "transparent"
                                        fillRule: ShapePath.OddEvenFill
                                        fillGradient: LinearGradient {
                                            x1: card._gradientGeom.x1
                                            y1: card._gradientGeom.y1
                                            x2: card._gradientGeom.x2
                                            y2: card._gradientGeom.y2
                                            GradientStop {
                                                position: 0.0
                                                color: screenScope._dockBorderColor1
                                                Behavior on color {
                                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    ColorAnimation { duration: 220 }
                                                }
                                            }
                                            GradientStop {
                                                position: 1.0
                                                color: screenScope._dockBorderColor2
                                                Behavior on color {
                                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    ColorAnimation { duration: 220 }
                                                }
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
                                    anchors.margins: 1
                                    visible: DockConfig.borderEnabled && (DockConfig.borderColorMode === "ambient")
                                    layer.enabled: true
                                    layer.samples: 4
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
                                                color: {
                                                    var prox = screenScope._windowProximity
                                                    var s = screenScope._ambientSampledColor
                                                    var blend = prox * 0.4
                                                    var r = 1.0 * (1 - blend) + Math.min(1.0, s.r * 1.2) * blend
                                                    var g = 1.0 * (1 - blend) + Math.min(1.0, s.g * 1.2) * blend
                                                    var b = 1.0 * (1 - blend) + Math.min(1.0, s.b * 1.2) * blend
                                                    var a = (Theme.isDark ? 0.12 : 0.22) + 0.15 * prox
                                                    return Qt.rgba(r, g, b, a)
                                                }
                                                Behavior on color {
                                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    ColorAnimation { duration: 220 }
                                                }
                                            }
                                            GradientStop {
                                                position: 0.35
                                                color: "transparent"
                                            }
                                            GradientStop {
                                                position: 1.0
                                                color: Qt.rgba(0.0, 0.0, 0.0, Theme.isDark ? 0.10 : 0.05)
                                                Behavior on color {
                                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    ColorAnimation { duration: 220 }
                                                }
                                            }
                                        }
                                        PathRectangle {
                                            x: 0; y: 0
                                            width: innerGlassBevel.width; height: innerGlassBevel.height
                                            radius: Math.max(0, card.radius - 1)
                                        }
                                        PathRectangle {
                                            x: 2; y: 2
                                            width: Math.max(0, innerGlassBevel.width - 4)
                                            height: Math.max(0, innerGlassBevel.height - 4)
                                            radius: Math.max(0, card.radius - 3)
                                        }
                                    }
                                }

                                // ── Destello especular cenital (macOS Specular Rim) ──────
                                Rectangle {
                                    id: specularHighlightLine
                                    visible: DockConfig.borderEnabled && (DockConfig.borderColorMode === "ambient") && DockConfig.specularHighlight
                                    z: 2

                                    anchors.top: surfaceRoot.isHorizontal ? (surfaceRoot.myPosition === "bottom" ? parent.top : undefined) : parent.top
                                    anchors.bottom: surfaceRoot.isHorizontal ? (surfaceRoot.myPosition === "top" ? parent.bottom : undefined) : parent.bottom
                                    anchors.left: surfaceRoot.isHorizontal ? parent.left : (surfaceRoot.myPosition === "right" ? parent.left : undefined)
                                    anchors.right: surfaceRoot.isHorizontal ? parent.right : (surfaceRoot.myPosition === "left" ? parent.right : undefined)

                                    anchors.leftMargin: surfaceRoot.isHorizontal ? Math.max(14, card.radius) : 0
                                    anchors.rightMargin: surfaceRoot.isHorizontal ? Math.max(14, card.radius) : 0
                                    anchors.topMargin: !surfaceRoot.isHorizontal ? Math.max(14, card.radius) : 0
                                    anchors.bottomMargin: !surfaceRoot.isHorizontal ? Math.max(14, card.radius) : 0

                                    height: surfaceRoot.isHorizontal ? 1 : undefined
                                    width: !surfaceRoot.isHorizontal ? 1 : undefined

                                    readonly property color _highlightColor: {
                                        var prox = screenScope._windowProximity
                                        var s = screenScope._ambientSampledColor
                                        // Mezcla: blanco base + tinte del color muestreado según proximidad
                                        var blend = prox * 0.5  // Máx 50% tinte de color
                                        var r = 1.0 * (1 - blend) + Math.min(1.0, s.r * 1.3) * blend
                                        var g = 1.0 * (1 - blend) + Math.min(1.0, s.g * 1.3) * blend
                                        var b = 1.0 * (1 - blend) + Math.min(1.0, s.b * 1.3) * blend
                                        var a = (Theme.isDark ? 0.32 : 0.50) + 0.35 * prox
                                        return Qt.rgba(r, g, b, Math.min(1.0, a))
                                    }

                                    gradient: Gradient {
                                        orientation: surfaceRoot.isHorizontal ? Gradient.Horizontal : Gradient.Vertical
                                        GradientStop { position: 0.0; color: "transparent" }
                                        GradientStop {
                                            position: 0.12
                                            color: specularHighlightLine._highlightColor
                                            Behavior on color {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                ColorAnimation { duration: 220 }
                                            }
                                        }
                                        GradientStop {
                                            position: 0.88
                                            color: specularHighlightLine._highlightColor
                                            Behavior on color {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                ColorAnimation { duration: 220 }
                                            }
                                        }
                                        GradientStop { position: 1.0; color: "transparent" }
                                    }
                                }
                            }

                                // ── Muestreador de color ambiental (ScreencopyView oculto) ──
                                // Captura la textura de la ventana más cercana al dock y
                                // extrae el color promedio de la franja cercana al dock.
                                // Costo 0 si: border off, modo ≠ ambient, sin ventanas
                                // cerca, dock oculto, o fullscreen activo.
                                Item {
                                    id: ambientColorSampler
                                    // Dentro del card bounds para no ser culled del scene graph
                                    width: 1; height: 1
                                    visible: true
                                    opacity: 0
                                    clip: true  // Evita que los hijos se dibujen fuera

                                    readonly property bool _shouldCapture:
                                        DockConfig.borderEnabled
                                        && DockConfig.borderColorMode === "ambient"
                                        && screenScope._windowProximityRaw > 0.05
                                        && screenScope._shouldShow

                                    ScreencopyView {
                                        id: ambientCapture
                                        width: 60; height: 60
                                        visible: true
                                        opacity: 0
                                        captureSource: ambientColorSampler._shouldCapture
                                            ? (screenScope._closestWindowInfo.toplevel?.wayland ?? null)
                                            : null
                                        live: true  // Stream continuo para que hasContent se active
                                        paintCursor: false

                                        onHasContentChanged: {
                                            if (hasContent && ambientColorSampler._shouldCapture) {
                                                if (!_colorSampleTimer.running)
                                                    _colorSampleTimer.restart()
                                            }
                                        }

                                        onCaptureSourceChanged: {
                                            if (captureSource !== null && !_colorSampleTimer.running) {
                                                _colorSampleTimer.restart()
                                            }
                                        }
                                    }

                                    // Throttle: muestreo cada 3 segundos mientras hay ventana cerca
                                    Timer {
                                        id: _colorSampleTimer
                                        interval: ambientCapture.hasContent ? 3000 : 500
                                        repeat: ambientColorSampler._shouldCapture && ambientCapture.hasContent
                                        running: false
                                        onTriggered: {
                                            if (!ambientColorSampler._shouldCapture || !ambientCapture.hasContent) return
                                            ambientCapture.grabToImage(function(result) {
                                                if (!result) return
                                                _colorCanvas._grabUrl = result.url
                                                _colorCanvas.requestPaint()
                                            }, Qt.size(20, 20))
                                        }
                                    }

                                    // Re-muestrear cuando _clientsMap cambia (ventana se movió/abrió/cerró)
                                    Connections {
                                        target: root
                                        function on_ClientsMapChanged() {
                                            if (!ambientColorSampler._shouldCapture) return
                                            _colorSampleTimer.restart()
                                        }
                                    }

                                    Canvas {
                                        id: _colorCanvas
                                        width: 20; height: 20
                                        visible: true
                                        opacity: 0
                                        renderTarget: Canvas.Image

                                        property string _grabUrl: ""

                                        onPaint: {
                                            if (!_grabUrl) return
                                            var ctx = getContext("2d")
                                            ctx.clearRect(0, 0, width, height)

                                            if (!isImageLoaded(_grabUrl)) {
                                                loadImage(_grabUrl)
                                                return
                                            }

                                            ctx.drawImage(_grabUrl, 0, 0, width, height)
                                            var pos = surfaceRoot.myPosition || "bottom"
                                            var sX = 0, sY = 0, sW = width, sH = height
                                            var stripFrac = 0.3  // 30% de la ventana más cercano al dock

                                            if (pos === "bottom") {
                                                sH = Math.max(2, Math.floor(height * stripFrac))
                                                sY = height - sH
                                            } else if (pos === "top") {
                                                sH = Math.max(2, Math.floor(height * stripFrac))
                                                sY = 0
                                            } else if (pos === "left") {
                                                sW = Math.max(2, Math.floor(width * stripFrac))
                                                sX = 0
                                            } else { // right
                                                sW = Math.max(2, Math.floor(width * stripFrac))
                                                sX = width - sW
                                            }

                                            var data = ctx.getImageData(sX, sY, sW, sH)
                                            if (!data || !data.data || data.data.length === 0) return

                                            var px = data.data
                                            var totalR = 0, totalG = 0, totalB = 0
                                            var count = px.length / 4

                                            for (var i = 0; i < px.length; i += 4) {
                                                totalR += px[i] / 255
                                                totalG += px[i + 1] / 255
                                                totalB += px[i + 2] / 255
                                            }

                                            screenScope._ambientSampledColor = Qt.rgba(
                                                totalR / count,
                                                totalG / count,
                                                totalB / count,
                                                1.0
                                            )
                                        }

                                        onImageLoaded: requestPaint()
                                    }
                                }

                            // ── Layout dinámico para los slots de los iconos ───
                            Item {
                                id: itemsArea
                                width:  card.width
                                height: card.height
                                anchors.horizontalCenter: surfaceRoot.isHorizontal ? parent.horizontalCenter : undefined
                                anchors.verticalCenter:   !surfaceRoot.isHorizontal ? parent.verticalCenter : undefined
                                anchors.bottom: surfaceRoot.myPosition === "bottom" ? parent.bottom : undefined
                                anchors.top:    surfaceRoot.myPosition === "top"    ? parent.top    : undefined
                                anchors.left:   surfaceRoot.myPosition === "left"   ? parent.left   : undefined
                                anchors.right:  surfaceRoot.myPosition === "right"  ? parent.right  : undefined

                                GridLayout {
                                    id: itemsLayout
                                    anchors.centerIn: parent

                                    rows:    surfaceRoot.isHorizontal ? 1 : Math.max(1, screenScope.visibleItems.length)
                                    columns: surfaceRoot.isHorizontal ? Math.max(1, screenScope.visibleItems.length) : 1
                                    rowSpacing:    surfaceRoot.isHorizontal ? 0 : DockConfig.iconSpacing
                                    columnSpacing: surfaceRoot.isHorizontal ? DockConfig.iconSpacing : 0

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
                                            property real _closeScale: (modelData.pinned || isSeparator || !screenScope._settled || screenScope._animatedIds[modelData.appId]) ? 1.0 : 0.0
                                            property real _closeOpacity: (modelData.pinned || isSeparator || !screenScope._settled || screenScope._animatedIds[modelData.appId]) ? 1.0 : 0.0

                                            onModelDataChanged: {
                                                _snapping = false
                                                _dragOffX = 0
                                                _dragOffY = 0
                                                _reflowOffX = 0
                                                _reflowOffY = 0
                                            }

                                            Connections {
                                                target: screenScope
                                                function onDragActiveChanged() {
                                                    if (!screenScope.dragActive) {
                                                        dockItem._snapping = false
                                                        dockItem._dragOffX = 0
                                                        dockItem._dragOffY = 0
                                                        dockItem._reflowOffX = 0
                                                        dockItem._reflowOffY = 0
                                                    }
                                                }
                                            }

                                            // ── Separator size animado ──────────────
                                            readonly property int _sepFullW: surfaceRoot.isHorizontal ? screenScope._sepSize : (DockConfig.iconSize + 8)
                                            readonly property int _sepFullH: surfaceRoot.isHorizontal ? (DockConfig.iconSize + 8) : screenScope._sepSize
                                            property real _sepAnimW: isSeparator ? (screenScope._showSep ? _sepFullW : 0) : (DockConfig.iconSize + 8)
                                            property real _sepAnimH: isSeparator ? (screenScope._showSep ? _sepFullH : 0) : (DockConfig.iconSize + 8)
                                            Behavior on _sepAnimW { enabled: Theme.animationsEnabled && isSeparator; NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }
                                            Behavior on _sepAnimH { enabled: Theme.animationsEnabled && isSeparator; NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }

                                            readonly property real _scaleVal: (DockConfig.macosAnimation && screenScope._magData.scales && screenScope._magData.scales.length > index)
                                                ? screenScope._magData.scales[index]
                                                : 1.0

                                            Layout.preferredWidth:  (DockConfig.macosAnimation && !isSeparator) ? Math.round((DockConfig.iconSize + 8) * _scaleVal) : _sepAnimW
                                            Layout.preferredHeight: (DockConfig.macosAnimation && !isSeparator) ? Math.round((DockConfig.iconSize + 8) * _scaleVal) : _sepAnimH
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
                                            property real _reflowOffX: 0
                                            property real _reflowOffY: 0
                                            on_ReflowDeltaChanged: {
                                                if (_isDragged || !screenScope.dragActive) {
                                                    _reflowOffX = 0
                                                    _reflowOffY = 0
                                                    return
                                                }
                                                if (surfaceRoot.isHorizontal) {
                                                    _reflowOffX = _reflowDelta
                                                    _reflowOffY = 0
                                                } else {
                                                    _reflowOffX = 0
                                                    _reflowOffY = _reflowDelta
                                                }
                                            }
                                            Behavior on _reflowOffX { enabled: Theme.animationsEnabled && !_isDragged && screenScope.dragActive; NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }
                                            Behavior on _reflowOffY { enabled: Theme.animationsEnabled && !_isDragged && screenScope.dragActive; NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }

                                            property real _dragOffX: 0
                                            property real _dragOffY: 0
                                            property bool _snapping: false
                                            Behavior on _dragOffX { enabled: Theme.animationsEnabled && _snapping && screenScope.dragActive; NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }
                                            Behavior on _dragOffY { enabled: Theme.animationsEnabled && _snapping && screenScope.dragActive; NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }

                                            z: _isDragged ? 100 : 0
                                            scale: _isDragged ? 1.10 : 1.0
                                            Behavior on scale {
                                                enabled: Theme.animationsEnabled
                                                NumberAnimation { duration: screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
                                            }

                                            transform: Translate {
                                                x: dockItem._reflowOffX + dockItem._dragOffX
                                                y: dockItem._reflowOffY + dockItem._dragOffY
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

                                            Rectangle {
                                                visible: dockItem.isSeparator && !DockConfig.macosAnimation
                                                anchors.centerIn: parent
                                                width:  surfaceRoot.isHorizontal ? 1 : Math.round((DockConfig.iconSize + 8) * 0.55)
                                                height: surfaceRoot.isHorizontal ? Math.round((DockConfig.iconSize + 8) * 0.55) : 1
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

                                                onPressedChanged: {
                                                    if (pressed) screenScope.pressedIndex = index
                                                    else if (screenScope.pressedIndex === index) screenScope.pressedIndex = -1
                                                }

                                                pressAndHoldInterval: 280
                                                property real _pressMouseAxis: 0
                                                property real _pressItemAxis: 0

                                                onPressAndHold: (mouse) => {
                                                    if (!dockItem._canDrag) return
                                                    screenScope._dragMode = true
                                                    var p = mapToItem(itemsLayout, mouse.x, mouse.y)
                                                    _pressMouseAxis = surfaceRoot.isHorizontal ? p.x : p.y
                                                    _pressItemAxis  = dockItem.index * screenScope._cellPitch
                                                    dockItem._snapping = false
                                                    dockItem._dragOffX = 0
                                                    dockItem._dragOffY = 0
                                                    screenScope.dragSourceIdx = dockItem.index
                                                    screenScope.dragTargetIdx = dockItem.index
                                                }

                                                onPositionChanged: (mouse) => {
                                                    if (!dockItem._isDragged) return
                                                    var p = mapToItem(itemsLayout, mouse.x, mouse.y)
                                                    var cur = surfaceRoot.isHorizontal ? p.x : p.y
                                                    var delta = cur - _pressMouseAxis
                                                    if (surfaceRoot.isHorizontal) {
                                                        dockItem._dragOffX = delta
                                                        dockItem._dragOffY = 0
                                                    } else {
                                                        dockItem._dragOffX = 0
                                                        dockItem._dragOffY = delta
                                                    }
                                                    var visualPos = _pressItemAxis + delta + screenScope._cellPitch / 2
                                                    var idx = Math.floor(visualPos / screenScope._cellPitch)
                                                    idx = Math.max(screenScope._pinnedIndexStart, Math.min(screenScope._pinnedIndexEnd, idx))
                                                    screenScope.dragTargetIdx = idx
                                                }

                                                onReleased: (mouse) => {
                                                    if (dockItem._isDragged) {
                                                        var srcId = dockItems[screenScope.dragSourceIdx]?.appId || ""
                                                        var tgtIdx = Math.max(screenScope._pinnedIndexStart, Math.min(screenScope._pinnedIndexEnd, screenScope.dragTargetIdx))
                                                        var tgtId = dockItems[tgtIdx]?.appId || ""
                                                        var src = screenScope.dragSourceIdx
                                                        var tgt = screenScope.dragTargetIdx
                                                        var snapDelta = (tgt - src) * screenScope._cellPitch
                                                        dockItem._snapping = true
                                                        if (surfaceRoot.isHorizontal) {
                                                            dockItem._dragOffX = snapDelta
                                                        } else {
                                                            dockItem._dragOffY = snapDelta
                                                        }
                                                        dropCommitTimer.srcAppId = srcId
                                                        dropCommitTimer.tgtAppId = tgtId
                                                        dropCommitTimer.restart()
                                                        dropCommitTimerDone.restart()
                                                        return
                                                    }
                                                }

                                                onCanceled: {
                                                    if (dockItem._isDragged) {
                                                        screenScope.dragSourceIdx = -1
                                                        screenScope.dragTargetIdx = -1
                                                        dockItem._snapping = false
                                                        dockItem._dragOffX = 0
                                                        dockItem._dragOffY = 0
                                                        dockItem._reflowOffX = 0
                                                        dockItem._reflowOffY = 0
                                                        screenScope._dragMode = false
                                                    }
                                                }

                                                Timer {
                                                    id: dropCommitTimerDone
                                                    interval: 200
                                                    repeat: false
                                                    onTriggered: screenScope._dragMode = false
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
                                                            var a = dockItem.item.toplevels[0].address || ""
                                                            if (a) {
                                                                if (!a.startsWith("0x")) a = "0x" + a
                                                                if (mouse.modifiers & Qt.ShiftModifier)
                                                                    Hyprland.dispatch("hl.dsp.window.kill({window=\"address:" + a + "\"})")
                                                                else
                                                                    Hyprland.dispatch("hl.dsp.window.close({window=\"address:" + a + "\"})")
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

                                            DockIconVisual {
                                                visible: !dockItem.isSeparator && !DockConfig.macosAnimation
                                                anchors.centerIn: parent
                                                item: dockItem.item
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

                                Repeater {
                                    model: screenScope.visibleItems

                                    delegate: Item {
                                        id: overlayItem
                                        required property var modelData
                                        required property int index

                                        readonly property var item: modelData
                                        readonly property bool isSeparator: !!modelData.isSeparator
                                        readonly property bool hasInstance: !isSeparator && item.toplevels && item.toplevels.length > 0
                                        readonly property string fallbackIcon: (!isSeparator && item.windowClass) ? item.windowClass : ""

                                        readonly property real currentScale: (screenScope._magData.scales && screenScope._magData.scales.length > index)
                                            ? screenScope._magData.scales[index]
                                            : 1.0
                                        readonly property real currentCenter: (screenScope._magData.centers && screenScope._magData.centers.length > index)
                                            ? screenScope._magData.centers[index]
                                            : 0
                                        readonly property real _sepDim: screenScope._showSep ? screenScope._sepSize : 0
                                        readonly property real baseDim: isSeparator ? _sepDim : (DockConfig.iconSize + 8)

                                        visible: !isSeparator || screenScope._showSep || currentScale > 0.5

                                        width:  surfaceRoot.isHorizontal ? baseDim : (DockConfig.iconSize + 8)
                                        height: surfaceRoot.isHorizontal ? (DockConfig.iconSize + 8) : baseDim

                                        readonly property real _startOff: {
                                            var cardLen = surfaceRoot.isHorizontal ? card.width : card.height
                                            var restLen = 0
                                            if (screenScope._magData.w0) {
                                                for (var w = 0; w < screenScope._magData.w0.length; w++) {
                                                    restLen += screenScope._magData.w0[w] + DockConfig.iconSpacing
                                                }
                                                if (restLen > 0) restLen -= DockConfig.iconSpacing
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

                                        scale: isSeparator ? 1.0 : currentScale

                                        property real _animScale: (modelData.pinned || isSeparator || !screenScope._settled || screenScope._animatedIds[modelData.appId]) ? 1.0 : 0.0
                                        property real _animOpacity: (modelData.pinned || isSeparator || !screenScope._settled || screenScope._animatedIds[modelData.appId]) ? 1.0 : 0.0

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
                                            if (screenScope._animatedIds[modelData.appId]) return
                                            screenScope._animatedIds[modelData.appId] = true
                                            if (!screenScope._settled) return

                                            _animScale = 0.0
                                            _animOpacity = 0.0
                                            _overlaySpawnDelayTimer.restart()
                                        }

                                        Rectangle {
                                            visible: overlayItem.isSeparator
                                            anchors.centerIn: parent
                                            width:  surfaceRoot.isHorizontal ? 1 : Math.round((DockConfig.iconSize + 8) * 0.55)
                                            height: surfaceRoot.isHorizontal ? Math.round((DockConfig.iconSize + 8) * 0.55) : 1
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
                                            isLaunching: AppService.isAppLaunching(overlayItem.item.appId, overlayItem.fallbackIcon)
                                            renderScale: Math.max(2.0, DockConfig.macosScale)
                                            isPressed: screenScope.pressedIndex === index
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