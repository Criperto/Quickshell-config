// DockItemPreview.qml — Popup unificado del Dock (Vistas previas y Menú contextual).
//
// Soporta 2 modos compartiendo exactamente el mismo PanelWindow y tarjeta de fondo:
//   1. mode == "preview": Vistas previas de ventanas en vivo (hover).
// 2. mode == "menu": Menú contextual de la app (clic derecho).
//
// Al pasar de vista previa a menú contextual sobre el mismo icono o entre iconos,
// el fondo de la tarjeta NO se cierra: se expande/contrae y deforma continuamente
// mediante SpringAnimation adaptativa, mientras el contenido realiza un cross-fade
// suave de opacidad.

import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io

Scope {
    id: root

    property bool active: false
    property bool _shown: false
    property bool _isEntering: false
    property bool _awaitingReveal: false
    property bool _minDelayElapsed: false
    property int _prewarmLimit: 0
    readonly property int _prewarmTargetMax: 5
    property string mode: "preview" // "preview" | "menu" | "tooltip"
    property var dockScreenScope: null
    property color dockBorderColor: "transparent"
    property string tooltipText: ""
    property string tooltipItemKey: ""
    property int tooltipItemIndex: -1
    property bool _tooltipSlideActive: false

    property var _pendingTooltip: null

    property var currentItem: null
    property ShellScreen currentScreen: null
    property real anchorX: 0
    property real anchorY: 0
    property string dockPos: "bottom"
    property int dockOffset: 0
    property int baseOffset: 0
    property int hoverOffset: 0
    property bool isHoveringIcons: false

    readonly property int _effectiveBaseOffset: baseOffset > 0 ? baseOffset : dockOffset
    readonly property int _effectiveHoverOffset: hoverOffset > 0 ? hoverOffset : (dockOffset > 0 ? dockOffset : _effectiveBaseOffset)
    property bool animateTransition: false

    readonly property bool isMenuMode: active && mode === "menu"
    readonly property bool isTooltipMode: active && mode === "tooltip"

    // Mapa address→client (hyprctl clients -j) pasado desde Dock.
    // Usado para leer size[] real de cada ventana y calcular aspect ratio.
    property var clientsMap: ({})

    // Duración fija de transición de contenido (fade-out + fade-in).
    readonly property int _transitionDuration: 25

    // Parámetros de física de SpringAnimation
    readonly property real _previewSpringK: {
        var d = Math.max(30, DockConfig.animSlideResizeDuration)
        return Math.max(3.5, Math.min(6.5, 4.5 * (180 / d)))
    }

    // Reactividad ante cambios de ventanas en Hyprland
    // Solo escuchamos eventos mientras el popup está activo para evitar
    // evaluaciones en segundo plano cuando el dock está en reposo.
    property var windows: []
    property var _tlByAddr: ({})
    property var closingAddresses: ({})
    property bool _lingerActive: false

    ListModel {
        id: windowsModel
    }

    Timer {
        id: _lingerUnloadTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (!root.active) {
                root._lingerActive = false
            }
        }
    }

    onActiveChanged: {
        if (active) {
            _lingerUnloadTimer.stop()
            _lingerActive = true
            _syncWindows()
        } else {
            _lingerUnloadTimer.restart()
        }
    }

    onCurrentItemChanged: {
        if (active) _syncWindows()
    }

    onClosingAddressesChanged: {
        if (active) _syncWindows()
    }

    Connections {
        target: Hyprland.toplevels
        enabled: root.active
        function onValuesChanged() { root._syncWindows() }
    }
    Connections {
        target: HyprlandEvents
        enabled: root.active
        function onWindowChanged() { root._syncWindows() }
    }

    function _syncWindows() {
        var newArr = []
        var newTlByAddr = ({})
        var newWanted = ({})

        if (currentItem && currentItem.toplevels) {
            var live = ({})
            var activeTls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
            for (var j = 0; j < activeTls.length; j++) {
                var a = activeTls[j].address || ""
                if (a && !a.startsWith("0x")) a = "0x" + a
                if (a) live[a] = activeTls[j]
            }

            var aName = (currentItem.app && currentItem.app.name) ? currentItem.app.name : ""
            var clsFallback = currentItem.windowClass || "?"
            for (var i = 0; i < currentItem.toplevels.length; i++) {
                var tl = currentItem.toplevels[i]
                if (!tl) continue
                var addr = tl.address || ""
                if (addr && !addr.startsWith("0x")) addr = "0x" + addr
                if (!addr || !live[addr]) continue
                if (root.closingAddresses && root.closingAddresses[addr]) continue
                var liveTl = live[addr]
                var title = liveTl.title || aName || clsFallback
                newArr.push({ title: title, address: addr, tl: liveTl })
                newTlByAddr[addr] = liveTl
                newWanted[addr] = title
            }
        }

        // Actualizar mapa de toplevels solo si cambió alguna dirección/objeto
        var tlChanged = false
        var oldKeys = Object.keys(root._tlByAddr)
        var newKeys = Object.keys(newTlByAddr)
        if (oldKeys.length !== newKeys.length) {
            tlChanged = true
        } else {
            for (var k = 0; k < newKeys.length; k++) {
                var ak = newKeys[k]
                if (root._tlByAddr[ak] !== newTlByAddr[ak]) {
                    tlChanged = true
                    break
                }
            }
        }
        if (tlChanged) {
            root._tlByAddr = newTlByAddr
        }

        // Actualizar array público solo si hubo cambios reales (evita cascade de bindings en activewindow)
        var arrChanged = (root.windows.length !== newArr.length)
        if (!arrChanged) {
            for (var m = 0; m < newArr.length; m++) {
                if (root.windows[m].address !== newArr[m].address
                    || root.windows[m].title !== newArr[m].title
                    || root.windows[m].tl !== newArr[m].tl) {
                    arrChanged = true
                    break
                }
            }
        }
        if (arrChanged) {
            root.windows = newArr
        }

        // Diff incremental sobre ListModel: conserva delegados ScreencopyView existentes sin destruirlos
        for (var r = windowsModel.count - 1; r >= 0; r--) {
            var existingAddr = windowsModel.get(r).address
            if (newWanted[existingAddr] === undefined) {
                windowsModel.remove(r)
            }
        }
        for (var idx = 0; idx < newArr.length; idx++) {
            var item = newArr[idx]
            if (idx < windowsModel.count && windowsModel.get(idx).address === item.address) {
                if (windowsModel.get(idx).title !== item.title) {
                    windowsModel.setProperty(idx, "title", item.title)
                }
                continue
            }
            var foundIdx = -1
            for (var s = idx + 1; s < windowsModel.count; s++) {
                if (windowsModel.get(s).address === item.address) {
                    foundIdx = s
                    break
                }
            }
            if (foundIdx !== -1) {
                windowsModel.move(foundIdx, idx, 1)
                if (windowsModel.get(idx).title !== item.title) {
                    windowsModel.setProperty(idx, "title", item.title)
                }
            } else {
                windowsModel.insert(idx, { address: item.address, title: item.title })
            }
        }
    }

    function closeWindow(address, forceKill) {
        if (!address) return
        var addr = address.toString().trim()
        if (!addr.startsWith("0x") && !addr.startsWith("0X")) addr = "0x" + addr

        var m = Object.assign({}, closingAddresses)
        m[addr] = true
        closingAddresses = m

        if (forceKill)
            Hyprland.dispatch("hl.dsp.window.kill({window=\"address:" + addr + "\"})")
        else
            Hyprland.dispatch("hl.dsp.window.close({window=\"address:" + addr + "\"})")

        if (windows.length <= 1) {
            close()
        }
    }

    onWindowsChanged: {
        if (active && mode === "preview" && windows.length === 0)
            Qt.callLater(close)
    }

    // Datos para modo menú contextual
    readonly property var actions: currentItem && currentItem.app
        ? AppService.getActions(currentItem.app.id) : []

    readonly property string appName: {
        if (!currentItem) return ""
        if (currentItem.app && currentItem.app.name) return currentItem.app.name
        if (currentItem.windowClass && currentItem.windowClass !== "") return currentItem.windowClass
        
        if (currentItem.toplevels && currentItem.toplevels.length > 0) {
            var tl = currentItem.toplevels[0]
            if (tl) {
                var tid = tl.appId || ""
                if (tid !== "") return tid
                var tt = tl.title || ""
                if (tt !== "") return "Window: " + tt
            }
        }
        return "?"
    }

    readonly property var windowTitles: {
        if (!currentItem || !currentItem.toplevels) return []
        var titles = []
        for (var i = 0; i < currentItem.toplevels.length; i++) {
            var tl = currentItem.toplevels[i]
            var title = (tl && tl.title) ? tl.title : ""
            if (title === "") title = (currentItem.app && currentItem.app.name) ? currentItem.app.name : (currentItem.windowClass || "?")
            titles.push({ title: title, address: (tl && tl.address) ? tl.address : "" })
        }
        return titles
    }

    readonly property bool showWindows: windowTitles.length > 1

    readonly property bool showForceClose: currentItem !== null
        && currentItem.toplevels !== undefined
        && currentItem.toplevels.length > 0

    Timer {
        id: safetyTimer
        interval: 300
        running: false
        repeat: false
    }

    // Cierre suave para el caso "cursor sobre ícono sin ventanas".
    Timer {
        id: quickCloseTimer
        interval: 80
        repeat: false
        onTriggered: root.close()
    }

    // Hover-leave debounce.
    Timer {
        id: closeDebounce
        interval: 80
        repeat: false
        onTriggered: {
            // No cerrar por hover-leave si el menú contextual está activo
            if (root.mode === "menu") return
            root.close()
        }
    }

    // Retardo de 100ms en hover antes de mostrar la tarjeta; mientras está invisible,
    // _prewarmStepTimer activa las previews de a 1 para evitar picos SHM.
    Timer {
        id: _revealDelayTimer
        interval: 100
        repeat: false
        onTriggered: {
            if (!root.active || !root._awaitingReveal || root.mode !== "preview") return
            root._minDelayElapsed = true
            root._tryRevealPreview()
        }
    }

    Timer {
        id: _prewarmStepTimer
        interval: 18
        repeat: true
        running: root.active && root.mode === "preview" && root._prewarmLimit < windowsModel.count
        onTriggered: {
            if (root._prewarmLimit < windowsModel.count) {
                root._prewarmLimit++
            }
        }
    }

    Timer {
        id: _prewarmSafetyTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.active && root._awaitingReveal && root.mode === "preview") {
                if (closeDebounce.running && !root._shown) return
                root._revealPreview()
            }
        }
    }

    // Timer de estabilización tras mostrarse la tarjeta
    Timer {
        id: _entranceTimer
        interval: 100
        repeat: false
        onTriggered: root._isEntering = false
    }

    // Timer de salida: espera a que termine la animación de cierre antes de desmapear el Overlay
    Timer {
        id: _exitTimer
        interval: 85
        repeat: false
        onTriggered: {
            root.active = false
            root.currentItem = null
            root.closingAddresses = ({})
            windowsModel.clear()
            root._tlByAddr = ({})
            root.windows = []
            root._awaitingReveal = false
            root._minDelayElapsed = false
            root._prewarmLimit = 0
        }
    }

    function _revealPreview() {
        _revealDelayTimer.stop()
        _prewarmSafetyTimer.stop()
        safetyTimer.restart()
        _awaitingReveal = false
        _minDelayElapsed = true
        _isEntering = true
        _entranceTimer.restart()
        Qt.callLater(() => {
            if (root.active && root.mode === "preview") {
                root._shown = true
            }
        })
    }

    function _tryRevealPreview() {
        if (!root.active || !root._awaitingReveal || root.mode !== "preview") return
        if (!root._minDelayElapsed) return
        if (closeDebounce.running && !root._shown) return

        var rep = (winLoader.item && winLoader.item.tilesRepeater) ? winLoader.item.tilesRepeater : null
        if (!rep || rep.count <= 0) return

        var targetCount = Math.min(root._prewarmTargetMax, rep.count)
        for (var i = 0; i < targetCount; i++) {
            var tile = rep.itemAt(i)
            if (!tile) return
            if (tile.shouldWaitPrewarm && !tile.hasCapturedContent) {
                return
            }
        }
        root._revealPreview()
    }

    Timer {
        id: _tooltipDelayTimer
        interval: Math.max(0, DockConfig.tooltipShowDelay)
        repeat: false
        onTriggered: root._commitTooltipShow()
    }

    Timer {
        id: _tooltipSlideTimer
        interval: 180
        repeat: false
        onTriggered: root._tooltipSlideActive = false
    }

    Component.onDestruction: {
        _lingerUnloadTimer.stop()
        _tooltipDelayTimer.stop()
        _tooltipSlideTimer.stop()
        safetyTimer.stop()
        quickCloseTimer.stop()
        closeDebounce.stop()
        _revealDelayTimer.stop()
        _prewarmSafetyTimer.stop()
        _entranceTimer.stop()
        _exitTimer.stop()
    }

    function _commitTooltipShow() {
        var p = root._pendingTooltip
        if (!p || !DockConfig.showTooltipsWithoutPreview || root.isMenuMode) return
        root._pendingTooltip = null

        var wasVisible = root.active && root._shown
        var changedItem = (root.mode !== "tooltip" || root.tooltipItemKey !== p.itemKey || root.tooltipItemIndex !== p.itemIndex)
        if (wasVisible && changedItem) {
            root._tooltipSlideActive = true
            _tooltipSlideTimer.restart()
        } else {
            root._tooltipSlideActive = false
            _tooltipSlideTimer.stop()
        }

        root.animateTransition = wasVisible
        root.mode = "tooltip"
        root.currentItem = p.item
        root.tooltipItemKey = p.itemKey
        root.tooltipItemIndex = p.itemIndex
        root.tooltipText = p.text
        root.currentScreen = p.screen
        root.anchorX = p.ax
        root.anchorY = p.ay
        root.dockPos = p.dpos
        root.dockOffset = p.offset || 0
        root.closingAddresses = ({})
        windowsModel.clear()
        root._tlByAddr = ({})
        root.windows = []
        root._awaitingReveal = false
        root._minDelayElapsed = false
        root._prewarmLimit = 0

        if (wasVisible) {
            root._shown = true
        } else {
            root.active = true
            root._shown = false
            root._isEntering = true
            _entranceTimer.restart()
            Qt.callLater(() => {
                if (root.active && root.mode === "tooltip") root._shown = true
            })
        }
    }

    function openTooltipFor(item, itemKey, text, screen, itemIndex, ax, ay, dpos, offset) {
        if (!DockConfig.showTooltipsWithoutPreview || !text || !screen) return
        if (isMenuMode) return

        closeDebounce.stop()
        quickCloseTimer.stop()
        _exitTimer.stop()
        _revealDelayTimer.stop()
        _prewarmSafetyTimer.stop()
        _awaitingReveal = false
        _minDelayElapsed = false

        var payload = {
            item: item,
            itemKey: String(itemKey || ""),
            text: String(text),
            screen: screen,
            itemIndex: (itemIndex !== undefined && itemIndex !== null) ? Number(itemIndex) : -1,
            ax: ax,
            ay: ay,
            dpos: dpos || "bottom",
            offset: offset || 0
        }
        root._pendingTooltip = payload

        if ((root.active && root._shown) || DockConfig.tooltipShowDelay <= 0 || GamemodeService.gamemodeActive) {
            _tooltipDelayTimer.stop()
            _commitTooltipShow()
        } else {
            _tooltipDelayTimer.restart()
        }
    }

    function scheduleTooltipHide(itemKey) {
        var key = String(itemKey || "")
        if (_tooltipDelayTimer.running && (!key || (root._pendingTooltip && root._pendingTooltip.itemKey === key))) {
            _tooltipDelayTimer.stop()
            root._pendingTooltip = null
        }
        if (root.active && root.mode === "tooltip" && (!key || root.tooltipItemKey === key)) {
            closeDebounce.restart()
        }
    }

    function closeTooltipImmediate() {
        _tooltipDelayTimer.stop()
        root._pendingTooltip = null
        if (root.mode === "tooltip") {
            closeImmediate()
        }
    }

    // Funciones de Apertura / Cierre
    function openFor(item, screen, ax, ay, dpos, offset) {
        // NUNCA sobreescribir el menú contextual con una vista previa
        if (isMenuMode) return

        _tooltipDelayTimer.stop()
        _tooltipSlideTimer.stop()
        root._pendingTooltip = null
        root._tooltipSlideActive = false
        root.tooltipItemKey = ""
        root.tooltipItemIndex = -1

        closeDebounce.stop()
        quickCloseTimer.stop()
        _exitTimer.stop()
        safetyTimer.restart()
        closingAddresses = ({})

        var sameItem = (currentItem === item)
        if (active && _shown) {
            _revealDelayTimer.stop()
            _prewarmSafetyTimer.stop()
            _awaitingReveal   = false
            _minDelayElapsed  = true
            if (!sameItem) {
                _prewarmLimit = 1
                if (winLoader.item) winLoader.item.resetScroll()
            }
            // Sincronizar item y ventanas ANTES de cambiar mode a "preview"
            // para evitar que targetWidth_preview caiga a tileW+16 en el primer frame.
            currentItem   = item
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
            _syncWindows()
            animateTransition = true
            mode              = "preview"
        } else if (active && !sameItem) {
            // Cambió de ícono mientras aún estaba pre-calentando en invisible
            animateTransition = false
            _shown            = false
            _isEntering       = false
            _awaitingReveal   = true
            _minDelayElapsed  = false
            _prewarmLimit     = 1
            if (winLoader.item) winLoader.item.resetScroll()
            currentItem   = item
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
            _syncWindows()
            mode          = "preview"
            _revealDelayTimer.restart()
            _prewarmSafetyTimer.restart()
        } else if (active && sameItem && _awaitingReveal) {
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
            _syncWindows()
            mode          = "preview"
            Qt.callLater(_tryRevealPreview)
        } else {
            animateTransition = false
            _shown            = false
            _isEntering       = false
            _awaitingReveal   = true
            _minDelayElapsed  = false
            _prewarmLimit     = 1
            currentItem       = item
            currentScreen     = screen
            anchorX           = ax
            anchorY           = ay
            dockPos           = dpos
            dockOffset        = offset || 0
            _syncWindows()
            mode              = "preview"
            active            = true
            _revealDelayTimer.restart()
            _prewarmSafetyTimer.restart()
        }
    }

    function openMenuFor(item, screen, ax, ay, dpos, offset) {
        _tooltipDelayTimer.stop()
        _tooltipSlideTimer.stop()
        root._pendingTooltip = null
        root._tooltipSlideActive = false
        root.tooltipItemKey = ""
        root.tooltipItemIndex = -1
        closeDebounce.stop()
        quickCloseTimer.stop()
        _exitTimer.stop()
        _revealDelayTimer.stop()
        _prewarmSafetyTimer.stop()
        _awaitingReveal  = false
        _minDelayElapsed = true
        safetyTimer.restart()
        closingAddresses = ({})

        if (active && _shown) {
            currentItem   = item
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
            animateTransition = true
            mode          = "menu"
        } else {
            animateTransition = false
            currentItem   = item
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
            mode          = "menu"
            active        = true
            _shown        = false
            _isEntering   = true
            _entranceTimer.restart()
            Qt.callLater(() => {
                if (root.active && root.mode === "menu") root._shown = true
            })
        }
    }

    function closeImmediate() {
        _tooltipDelayTimer.stop()
        _tooltipSlideTimer.stop()
        root._pendingTooltip = null
        root._tooltipSlideActive = false
        root.tooltipItemKey = ""
        root.tooltipItemIndex = -1
        quickCloseTimer.stop()
        closeDebounce.stop()
        _revealDelayTimer.stop()
        _prewarmSafetyTimer.stop()
        _entranceTimer.stop()
        _exitTimer.stop()
        _awaitingReveal = false
        _minDelayElapsed = false
        _prewarmLimit = 0
        _isEntering = false
        animateTransition = false
        _shown = false
        active = false
        currentItem = null
        closingAddresses = ({})
        windowsModel.clear()
        _tlByAddr = ({})
        windows = []
    }

    function close() {
        _tooltipDelayTimer.stop()
        _tooltipSlideTimer.stop()
        root._pendingTooltip = null
        root._tooltipSlideActive = false
        quickCloseTimer.stop()
        closeDebounce.stop()
        _revealDelayTimer.stop()
        _prewarmSafetyTimer.stop()
        _entranceTimer.stop()
        _awaitingReveal = false
        _minDelayElapsed = false
        _isEntering = false
        animateTransition = false
        var wasShown = _shown
        _shown = false
        if (wasShown && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            _exitTimer.restart()
        } else {
            _prewarmLimit = 0
            active = false
            currentItem = null
            closingAddresses = ({})
            windowsModel.clear()
            _tlByAddr = ({})
            windows = []
        }
    }

    function cancelClose() {
        closeDebounce.stop()
        quickCloseTimer.stop()
        if (active && !_shown && _exitTimer.running) {
            _exitTimer.stop()
            _shown = true
        }
    }

    function scheduleClose() {
        if (mode === "menu") return
        closeDebounce.restart()
    }
    function quickClose() {
        if (mode === "menu") return
        quickCloseTimer.restart()
    }

    LazyLoader {
        id: winLoader
        active: root.active || root._lingerActive

        PanelWindow {
            id: win
            readonly property alias tilesRepeater: tilesRepeater
            function resetScroll() {
                tilesFlickable.contentX = 0
                tilesFlickable.contentY = 0
            }

            screen: root.currentScreen
            visible: root.active && root.currentItem !== null
            color: "transparent"
            mask: (root._shown && root.mode !== "tooltip") ? null : emptyInputRegion
            Region { id: emptyInputRegion }
        WlrLayershell.namespace: "qs-dock-preview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.mode === "menu" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        WlrLayershell.exclusiveZone: 0
        exclusionMode: ExclusionMode.Ignore

        // Anclar a los 4 lados para cubrir toda la pantalla útil
        anchors {
            top:    true
            bottom: true
            left:   true
            right:  true
        }

        // Aplicar márgenes del Layer Shell para evitar solapar el dock y respetar paneles/barras
        WlrLayershell.margins.bottom: root.dockPos === "bottom" ? root._effectiveBaseOffset : 0
        WlrLayershell.margins.top:    root.dockPos === "top"    ? root._effectiveBaseOffset : 0
        WlrLayershell.margins.left:   root.dockPos === "left"   ? root._effectiveBaseOffset : 0
        WlrLayershell.margins.right:  root.dockPos === "right"  ? root._effectiveBaseOffset : 0

        // Tarjeta Popup (Fondo y contenedor físico único)
        Item {
            id: previewRow
            z: 1
            clip: true

            readonly property int tileW: DockConfig.previewWidth
            readonly property int tileH: Math.round(tileW * 180 / 280)
            readonly property int titleH: 28
            readonly property int gap: 10
            readonly property bool isHorizontal: root.dockPos === "bottom" || root.dockPos === "top"
            readonly property int minTileW: Math.max(120, Math.round(tileW * 0.45))

            function _tileWidthForAddr(addr) {
                var c = root.clientsMap ? root.clientsMap[addr] : null
                if (!c || !c.size || c.size.length < 2) return tileW
                var w = c.size[0], h = c.size[1]
                if (w <= 0 || h <= 0) return tileW
                var fromAspect = Math.round(tileH * (w / h))
                return Math.max(minTileW, Math.min(tileW, fromAspect))
            }

            readonly property real maxAllowedWidth: isHorizontal ? (_winW * 0.75) : (tileW + 16)
            readonly property real maxAllowedHeight: isHorizontal ? (tileH + titleH + 22) : (_winH * 0.75)

            readonly property real unconstrainedWidth: {
                if (root.windows.length === 0) return tileW + 16
                if (isHorizontal) {
                    var total = 0
                    for (var i = 0; i < root.windows.length; i++)
                        total += _tileWidthForAddr(root.windows[i].address)
                    return total + Math.max(0, root.windows.length - 1) * gap + 16
                } else {
                    var maxW = minTileW
                    for (var j = 0; j < root.windows.length; j++) {
                        var w2 = _tileWidthForAddr(root.windows[j].address)
                        if (w2 > maxW) maxW = w2
                    }
                    return maxW + 16
                }
            }

            readonly property real unconstrainedHeight: isHorizontal
                ? (tileH + titleH + 16)
                : (root.windows.length * (tileH + titleH) + Math.max(0, root.windows.length - 1) * gap + 16)

            readonly property bool isOverflowing: isHorizontal
                ? (unconstrainedWidth > maxAllowedWidth)
                : (unconstrainedHeight > maxAllowedHeight)

            readonly property bool showScrollbar: isOverflowing && !Theme.hideScrollbars

            // Dimensiones para modo Preview
            readonly property real targetWidth_preview: Math.min(maxAllowedWidth, unconstrainedWidth)
            readonly property real targetHeight_preview: isHorizontal
                ? (showScrollbar ? (tileH + titleH + 22) : (tileH + titleH + 16))
                : Math.min(maxAllowedHeight, unconstrainedHeight)

            // Dimensiones para modo Menu
            readonly property int menuRowCount: 2
                + (root.actions.length > 0 ? 1 + root.actions.length : 0)
                + (root.showWindows ? 1 + root.windowTitles.length : 0)
                + (root.showForceClose ? 2 : 0)

            readonly property real targetWidth_menu: 220
            readonly property real targetHeight_menu: menuRowCount * 32 + 32

            // Dimensiones para modo Tooltip
            TextMetrics {
                id: tooltipMetrics
                font.family: Theme.fontFamilyRounded
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                text: root.tooltipText
            }
            readonly property real targetWidth_tooltip: Math.min(Math.max(120, Math.min(340, _winW - 16)), Math.max(44, Math.ceil(tooltipMetrics.advanceWidth) + 24))
            readonly property real targetHeight_tooltip: Math.max(26, Math.ceil(tooltipMetrics.height) + 12)

            // Dimensiones target combinadas
            readonly property real targetWidth: root.mode === "menu" ? targetWidth_menu : (root.mode === "tooltip" ? targetWidth_tooltip : targetWidth_preview)
            readonly property real targetHeight: root.mode === "menu" ? targetHeight_menu : (root.mode === "tooltip" ? targetHeight_tooltip : targetHeight_preview)

            readonly property var _tooltipLiveAnchor: (root.mode === "tooltip" && root.dockScreenScope && root.tooltipItemIndex >= 0 && typeof root.dockScreenScope.tooltipAnchorForIndex === "function")
                ? root.dockScreenScope.tooltipAnchorForIndex(root.tooltipItemIndex)
                : ({ valid: false })
            readonly property bool _liveTrackTooltip: root.mode === "tooltip" && DockConfig.macosAnimation && !root._tooltipSlideActive
            // Cuando macOS magnification está activo, el desplazamiento en vivo se aplica vía
            // Translate (magTranslate) en lugar de apagar Behavior on x/y/width/height, así
            // la transición tooltip -> preview/menu nunca hace snap en el primer frame.
            readonly property real _effectiveAnchorX: (!previewRow._liveTrackTooltip && _tooltipLiveAnchor && _tooltipLiveAnchor.valid && isHorizontal)
                ? _tooltipLiveAnchor.axisPos
                : root.anchorX
            readonly property real _effectiveAnchorY: (!previewRow._liveTrackTooltip && _tooltipLiveAnchor && _tooltipLiveAnchor.valid && !isHorizontal)
                ? _tooltipLiveAnchor.axisPos
                : root.anchorY

            // Posicionamiento
            readonly property real _dpr: (win.Screen && win.Screen.devicePixelRatio > 0) ? win.Screen.devicePixelRatio : 1.0
            readonly property real _winW: win.width > 0 ? win.width : (root.currentScreen ? root.currentScreen.width : 1920)
            readonly property real _winH: win.height > 0 ? win.height : (root.currentScreen ? root.currentScreen.height : 1080)

            readonly property real extraSeparation: {
                if (root.mode === "tooltip") {
                    if (!previewRow._liveTrackTooltip && _tooltipLiveAnchor && _tooltipLiveAnchor.valid) {
                        return Math.max(0, Math.round(_tooltipLiveAnchor.offset) - root._effectiveBaseOffset)
                    }
                    return (root.isHoveringIcons ? Math.max(0, root._effectiveHoverOffset - root._effectiveBaseOffset) : 2)
                }
                return (root.isHoveringIcons && root.mode !== "menu")
                    ? Math.max(0, root._effectiveHoverOffset - root._effectiveBaseOffset)
                    : 0
            }

            readonly property real targetMagTx: {
                if (!previewRow._liveTrackTooltip || !_tooltipLiveAnchor || !_tooltipLiveAnchor.valid) return 0
                if (isHorizontal) return _tooltipLiveAnchor.axisPos - root.anchorX
                var baseSep = root.isHoveringIcons ? Math.max(0, root._effectiveHoverOffset - root._effectiveBaseOffset) : 2
                var liveSep = Math.max(0, Math.round(_tooltipLiveAnchor.offset) - root._effectiveBaseOffset)
                return (root.dockPos === "left") ? (liveSep - baseSep) : -(liveSep - baseSep)
            }
            readonly property real targetMagTy: {
                if (!previewRow._liveTrackTooltip || !_tooltipLiveAnchor || !_tooltipLiveAnchor.valid) return 0
                if (!isHorizontal) return _tooltipLiveAnchor.axisPos - root.anchorY
                var baseSep = root.isHoveringIcons ? Math.max(0, root._effectiveHoverOffset - root._effectiveBaseOffset) : 2
                var liveSep = Math.max(0, Math.round(_tooltipLiveAnchor.offset) - root._effectiveBaseOffset)
                return (root.dockPos === "bottom") ? -(liveSep - baseSep) : (liveSep - baseSep)
            }

            property real magTx: 0
            property real magTy: 0

            NumberAnimation {
                id: magTxAnim
                target: previewRow
                property: "magTx"
                duration: 120
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                id: magTyAnim
                target: previewRow
                property: "magTy"
                duration: 120
                easing.type: Easing.OutCubic
            }

            onTargetMagTxChanged: {
                if (previewRow._liveTrackTooltip) {
                    magTxAnim.stop()
                    magTx = targetMagTx
                } else if (Theme.animationsEnabled && !GamemodeService.gamemodeActive && root.active && root._shown) {
                    magTxAnim.from = magTx
                    magTxAnim.to = 0
                    magTxAnim.restart()
                } else {
                    magTxAnim.stop()
                    magTx = 0
                }
            }
            onTargetMagTyChanged: {
                if (previewRow._liveTrackTooltip) {
                    magTyAnim.stop()
                    magTy = targetMagTy
                } else if (Theme.animationsEnabled && !GamemodeService.gamemodeActive && root.active && root._shown) {
                    magTyAnim.from = magTy
                    magTyAnim.to = 0
                    magTyAnim.restart()
                } else {
                    magTyAnim.stop()
                    magTy = 0
                }
            }

            readonly property real targetX: {
                if (root.dockPos === "bottom" || root.dockPos === "top") {
                    if (root.mode === "preview" && isOverflowing) {
                        return (_winW - targetWidth) / 2
                    }
                    var px = _effectiveAnchorX - targetWidth / 2
                    return Math.max(8, Math.min(_winW - targetWidth - 8, px))
                } else if (root.dockPos === "left") {
                    return extraSeparation
                } else { // right
                    return _winW - targetWidth - extraSeparation
                }
            }

            readonly property real targetY: {
                if (root.dockPos === "bottom") {
                    return _winH - targetHeight - extraSeparation
                } else if (root.dockPos === "top") {
                    return extraSeparation
                } else { // left | right
                    if (root.mode === "preview" && isOverflowing) {
                        return (_winH - targetHeight) / 2
                    }
                    var py = _effectiveAnchorY - targetHeight / 2
                    return Math.max(8, Math.min(_winH - targetHeight - 8, py))
                }
            }

            width: targetWidth
            height: targetHeight
            x: targetX
            y: targetY

            Behavior on x {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (root.animateTransition || root._shown)
                SpringAnimation {
                    spring: 10.00
                    damping: 0.65
                    mass: 1.00
                    epsilon: 1.00
                }
            }
            Behavior on y {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (root.animateTransition || root._shown)
                SpringAnimation {
                    spring: 10.00
                    damping: 0.65
                    mass: 1.00
                    epsilon: 1.00
                }
            }
            Behavior on width {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && root.animateTransition
                SpringAnimation {
                    spring: 10.00
                    damping: 0.65
                    mass: 1.00
                    epsilon: 1.00
                }
            }
            Behavior on height {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && root.animateTransition
                SpringAnimation {
                    spring: 10.00
                    damping: 0.65
                    mass: 1.00
                    epsilon: 1.00
                }
            }

            // Animación de expansión/colapso desde la base del icono
            readonly property real _anchorRelX: {
                if (root.dockPos === "left") return 0
                if (root.dockPos === "right") return width
                return Math.max(16, Math.min(width - 16, root.anchorX - x))
            }
            readonly property real _anchorRelY: {
                if (root.dockPos === "top") return 0
                if (root.dockPos === "bottom") return height
                return Math.max(16, Math.min(height - 16, root.anchorY - y))
            }

            transform: [
                Scale {
                    id: expandScale
                    origin.x: previewRow._anchorRelX
                    origin.y: previewRow._anchorRelY
                    xScale: root._shown ? 1.0 : 0.15
                    yScale: root._shown ? 1.0 : 0.08

                    Behavior on xScale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        SpringAnimation {
                            spring: 10.00
                            damping: 0.65
                            mass: 1.00
                            epsilon: 0.005
                        }
                    }
                    Behavior on yScale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        SpringAnimation {
                            spring: 10.00
                            damping: 0.65
                            mass: 1.00
                            epsilon: 0.005
                        }
                    }
                },
                Translate {
                    id: magTranslate
                    x: previewRow.magTx
                    y: previewRow.magTy
                }
            ]

            opacity: root._shown ? 1.0 : 0.0
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation {
                    duration: root._shown ? 75 : 50
                    easing.type: root._shown ? Easing.OutCubic : Easing.InCubic
                }
            }

            HoverHandler {
                id: rowHover
                enabled: root._shown && root.mode !== "tooltip"
                onHoveredChanged: {
                    if (hovered) root.cancelClose()
                    else         root.scheduleClose()
                }
            }

            ClippingRectangle {
                id: rowBg
                anchors.fill: parent
                radius: Math.max(0, Math.min(Math.floor(Math.min(width, height) / 2), DockConfig.effectivePopupRadius))
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation * (DockConfig.popupUseDockOpacity ? 1.05 : 1.0)),
                               Math.min(1, Theme.surface.hsvValue + 0.1),
                               DockConfig.effectivePopupBgOpacity)
                border.color: DockConfig.popupBorderFollowDock
                    ? (DockConfig.borderEnabled ? root.dockBorderColor : "transparent")
                    : (DockConfig.popupBorderEnabled ? Theme.borderDefault : "transparent")
                border.width: DockConfig.popupBorderFollowDock
                    ? (DockConfig.borderEnabled ? DockConfig.borderWidth : 0)
                    : (DockConfig.popupBorderEnabled ? DockConfig.popupBorderWidth : 0)

                Rectangle {
                    visible: DockConfig.popupBorderFollowDock
                        && DockConfig.borderEnabled
                        && DockConfig.borderColorMode === "ambient"
                        && DockConfig.specularHighlight
                        && rowBg.width > 12
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: rowBg.radius > 0 ? Math.max(8, rowBg.radius) : 0
                    anchors.rightMargin: rowBg.radius > 0 ? Math.max(8, rowBg.radius) : 0
                    height: 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.18; color: Qt.rgba(1.0, 1.0, 1.0, Theme.isDark ? 0.30 : 0.48) }
                        GradientStop { position: 0.82; color: Qt.rgba(1.0, 1.0, 1.0, Theme.isDark ? 0.30 : 0.48) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
            }

            // Nombre de app (modo Tooltip)
            Text {
                id: tooltipLabel
                anchors.centerIn: parent
                z: 2
                width: Math.max(0, Math.min(Math.ceil(tooltipMetrics.advanceWidth), previewRow.width - 24))
                text: root.tooltipText
                color: Theme.text
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                font.family: Theme.fontFamilyRounded
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                opacity: (root.mode === "tooltip") ? 1.0 : 0.0
                visible: opacity > 0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: root.mode === "tooltip" ? 65 : 35; easing.type: Easing.OutCubic }
                }
            }

            // Vistas previas (modo Preview)
            Flickable {
                id: tilesFlickable
                anchors.fill: parent
                anchors.topMargin: 8
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                anchors.bottomMargin: (previewRow.showScrollbar && previewRow.isHorizontal) ? 14 : 8
                contentWidth: previewRow.isHorizontal ? gridContent.width : width
                contentHeight: previewRow.isHorizontal ? height : gridContent.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                opacity: (root.mode === "preview") ? 1.0 : 0.0
                visible: opacity > 0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 65; easing.type: Easing.OutCubic }
                }

                Behavior on contentX {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.0
                        damping: 0.65
                        mass: 1.00
                        epsilon: 0.25
                    }
                }
                Behavior on contentY {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.0
                        damping: 0.65
                        mass: 1.00
                        epsilon: 0.25
                    }
                }

                // Planificador escalonado a máx. 5 FPS para todas las miniaturas (live: false):
                // evita ráfagas SHM en Vulkan/Wayland y mantiene un tope global de 20 capturas/s.
                ScreencopyScheduler {
                    id: captureScheduler
                    repeater: tilesRepeater
                    active: root.active && root._shown && !root._isEntering && root.mode === "preview" && windowsModel.count > 0
                    perWindowIntervalMs: 200
                    minTickIntervalMs: 50
                }

                WheelHandler {
                    id: wheelHnd
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: (event) => {
                        if (previewRow.isHorizontal) {
                            var delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
                            if (delta === 0) { event.accepted = false; return }
                            var targetX = tilesFlickable.contentX - delta * 0.8
                            var maxX = Math.max(0, tilesFlickable.contentWidth - tilesFlickable.width)
                            tilesFlickable.contentX = Math.max(0, Math.min(maxX, targetX))
                        } else {
                            var deltaY = event.angleDelta.y
                            if (deltaY === 0) { event.accepted = false; return }
                            var targetY = tilesFlickable.contentY - deltaY * 0.8
                            var maxY = Math.max(0, tilesFlickable.contentHeight - tilesFlickable.height)
                            tilesFlickable.contentY = Math.max(0, Math.min(maxY, targetY))
                        }
                    }
                }

                Item {
                    id: gridContent
                    width: previewRow.isHorizontal ? (flowRow.width) : tilesFlickable.width
                    height: previewRow.isHorizontal ? tilesFlickable.height : (flowRow.height)
                    x: (previewRow.isHorizontal && !previewRow.isOverflowing)
                        ? Math.max(0, (tilesFlickable.width - width) / 2)
                        : 0
                    y: (!previewRow.isHorizontal && !previewRow.isOverflowing)
                        ? Math.max(0, (tilesFlickable.height - height) / 2)
                        : 0

                    Grid {
                        id: flowRow
                        columns: previewRow.isHorizontal ? Math.max(1, windowsModel.count) : 1
                        spacing: previewRow.gap

                        Repeater {
                            id: tilesRepeater
                            model: windowsModel

                            delegate: Item {
                                id: tileClip
                                required property string address
                                required property string title
                                required property int index

                                property bool isClosing: !!(root.closingAddresses && root.closingAddresses[tileClip.address])
                                readonly property var tlObj: root._tlByAddr[tileClip.address] ?? null

                                readonly property int effW: previewRow._tileWidthForAddr(tileClip.address)
                                readonly property int effH: previewRow.tileH

                                width: previewRow.isHorizontal ? effW : previewRow.width - 16
                                height: previewRow.isHorizontal ? (previewRow.height - (previewRow.showScrollbar ? 22 : 16)) : (effH + previewRow.titleH)

                                HoverHandler { id: tileHov }

                                readonly property bool isTileInViewport: {
                                    if (previewRow.isHorizontal) {
                                        var tileLeft = flowRow.x + x
                                        var tileRight = tileLeft + width
                                        return tileRight >= tilesFlickable.contentX - 50 &&
                                               tileLeft <= tilesFlickable.contentX + tilesFlickable.width + 50
                                    } else {
                                        var tileTop = flowRow.y + y
                                        var tileBottom = tileTop + height
                                        return tileBottom >= tilesFlickable.contentY - 50 &&
                                               tileTop <= tilesFlickable.contentY + tilesFlickable.height + 50
                                    }
                                }

                                property double lastCaptureMs: 0
                                readonly property bool hasCapturedContent: capture.hasContent
                                readonly property bool shouldWaitPrewarm: !tileClip.isClosing && previewBox._validForCapture && tileClip.isTileInViewport && tileClip.tlObj !== null
                                readonly property bool canCapture: root.active && root.mode === "preview" && tileClip.shouldWaitPrewarm && (tileClip.index < root._prewarmLimit)
                                readonly property bool canRefresh: root._shown && !root._isEntering && canCapture && capture.captureSource !== null && capture.hasContent && tileClip.visible && tilesFlickable.visible && win.visible
                                readonly property bool isPriorityThumb: tileHov.hovered

                                function refreshThumb() {
                                    if (capture.captureSource && capture.hasContent && !capture.live) {
                                        capture.captureFrame()
                                    }
                                }

                                Item {
                                    id: previewBox
                                    width: tileClip.effW
                                    height: tileClip.effH
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom

                                    readonly property bool _validForCapture: width >= 4 && height >= 4

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 8
                                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.4)
                                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                        border.width: 1
                                    }

                                    ScreencopyView {
                                        id: capture
                                        anchors.fill: parent
                                        constraintSize: Qt.size(
                                            Math.max(1, Math.round(tileClip.effW * previewRow._dpr)),
                                            Math.max(1, Math.round(tileClip.effH * previewRow._dpr))
                                        )
                                        captureSource: (tileClip.canCapture && tileClip.tlObj)
                                            ? tileClip.tlObj.wayland
                                            : null
                                        live: false
                                        layer.enabled: false

                                        onCaptureSourceChanged: {
                                            tileClip.lastCaptureMs = (captureSource !== null) ? Date.now() : 0
                                        }
                                        onHasContentChanged: {
                                            if (hasContent) {
                                                tileClip.lastCaptureMs = Date.now()
                                                root._tryRevealPreview()
                                            }
                                        }

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 8
                                            color: "transparent"
                                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                            border.width: 1
                                        }
                                    }
                                }

                                Item {
                                    id: titleBar
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: previewRow.titleH
                                    z: 2

                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: closeBtn.left
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tileClip.title
                                        color: Theme.text
                                        font { pixelSize: 11; family: Theme.fontFamily; weight: Font.Medium }
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        id: closeBtn
                                        anchors.right: parent.right
                                        anchors.rightMargin: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 18
                                        height: 18
                                        radius: 4
                                        opacity: (tileHov.hovered || closeHov.hovered) ? 1.0 : 0.0
                                        visible: opacity > 0
                                        Behavior on opacity {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            NumberAnimation { duration: 100 }
                                        }
                                        color: closeHov.hovered
                                            ? Theme.danger
                                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            ColorAnimation { duration: 100 }
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "×"
                                            color: closeHov.hovered ? Theme.textOn(Theme.danger) : Theme.text
                                            font { pixelSize: 13; family: Theme.fontFamily; bold: true }
                                        }

                                        HoverHandler { id: closeHov }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            preventStealing: true
                                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                            onClicked: (mouse) => {
                                                var force = (mouse.button === Qt.MiddleButton) || ((mouse.modifiers & Qt.ShiftModifier) !== 0)
                                                root.closeWindow(tileClip.address, force)
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    z: 0
                                    onClicked: (mouse) => {
                                        var addr = tileClip.address
                                        if (mouse.button === Qt.MiddleButton) {
                                            var force = (mouse.modifiers & Qt.ShiftModifier) !== 0
                                            root.closeWindow(addr, force)
                                        } else {
                                            if (!addr.startsWith("0x")) addr = "0x" + addr
                                            Hyprland.dispatch("hl.dsp.focus({window=\"address:" + addr + "\"})")
                                            root.close()
                                        }
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.topMargin: previewRow.titleH
                                    color: tileHov.hovered
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                        : "transparent"
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        ColorAnimation { duration: 120 }
                                    }
                                    z: 1
                                }
                            }
                        }
                    }
                }
            }

            CustomScrollBar {
                id: previewSb
                orientation: previewRow.isHorizontal ? Qt.Horizontal : Qt.Vertical
                flickable: tilesFlickable
                visible: previewRow.showScrollbar && root.mode === "preview"
                z: 5

                anchors.bottom: previewRow.isHorizontal ? parent.bottom : undefined
                anchors.bottomMargin: previewRow.isHorizontal ? 3 : 0
                anchors.horizontalCenter: previewRow.isHorizontal ? parent.horizontalCenter : undefined
                width: previewRow.isHorizontal ? parent.width - 24 : thickness

                anchors.right: !previewRow.isHorizontal ? parent.right : undefined
                anchors.rightMargin: !previewRow.isHorizontal ? 3 : 0
                anchors.verticalCenter: !previewRow.isHorizontal ? parent.verticalCenter : undefined
                height: !previewRow.isHorizontal ? parent.height - 24 : thickness
            }

            readonly property string pinLabel: root.currentItem
                ? (DockConfig.isPinned(root.currentItem.appId)
                    ? I18n.t("launcher.dock.unpin", "Desfijar del dock")
                    : I18n.t("launcher.dock.pin",   "Fijar al dock"))
                : ""

            ColumnLayout {
                id: menuContent
                anchors.fill: parent
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 2
                z: 2

                opacity: (root.mode === "menu") ? 1.0 : 0.0
                visible: opacity > 0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation {
                        duration: 75
                        easing.type: Easing.OutCubic
                    }
                }

                // Desktop actions
                Repeater {
                    model: root.actions
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: actHov.hovered
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            : "transparent"
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 100 }
                        }
                        HoverHandler { id: actHov }

                        MenuMarqueeText {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                            text: modelData.name || ""
                            color: Theme.text
                            isHovered: actHov.hovered
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.currentItem || !root.currentItem.app) return
                                AppService.launchAction(root.currentItem.app.id, index)
                                root.close()
                            }
                        }
                    }
                }

                // Separador
                Item {
                    visible: root.actions.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 12
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 1
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    }
                }

                // Fijar / Desfijar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    opacity: (root.currentItem && !DockConfig.isPinned(root.currentItem.appId) && !DockConfig.canPinMoreApps) ? 0.65 : 1.0
                    color: pinHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }
                    HoverHandler { id: pinHov }
                    MenuMarqueeText {
                        anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                        text: previewRow.pinLabel
                        color: Theme.text
                        isHovered: pinHov.hovered
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.currentItem) return
                            var id = root.currentItem.appId
                            if (DockConfig.isPinned(id)) DockConfig.unpin(id)
                            else                         DockConfig.pin(id)
                            root.close()
                        }
                    }
                }

                // Mover al workspace actual
                Rectangle {
                    visible: Boolean(root.currentItem && root.currentItem.toplevels && root.currentItem.toplevels.length > 0)
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    color: moveWsHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }
                    HoverHandler { id: moveWsHov }
                    MenuMarqueeText {
                        anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                        text: I18n.t("launcher.dock.move_to_current_ws", "Mover al workspace actual")
                        color: Theme.text
                        isHovered: moveWsHov.hovered
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.currentItem || !root.currentItem.toplevels) { root.close(); return }
                            var ws = (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id !== undefined)
                                ? Hyprland.focusedWorkspace.id
                                : -1
                            if (ws <= 0) { root.close(); return }
                            var tls = root.currentItem.toplevels
                            for (var i = 0; i < tls.length; i++) {
                                var addr = (tls[i] && tls[i].address) ? String(tls[i].address).trim() : ""
                                if (!addr) continue
                                if (!addr.startsWith("0x") && !addr.startsWith("0X")) addr = "0x" + addr
                                Hyprland.dispatch("hl.dsp.window.move({workspace=" + ws + ",window=\"address:" + addr + "\"})")
                            }
                            root.close()
                        }
                    }
                }

                // Forzar cierre
                Rectangle {
                    visible: root.showForceClose
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    readonly property color _dangerColor: Theme.danger
                    color: killHov.hovered
                        ? Qt.rgba(_dangerColor.r, _dangerColor.g, _dangerColor.b, 0.22)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }
                    HoverHandler { id: killHov }
                    MenuMarqueeText {
                        anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                        text: I18n.t("launcher.dock.force_close", "Forzar cierre")
                        color: Theme.danger
                        bold: true
                        isHovered: killHov.hovered
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.currentItem) return
                            var tls = root.currentItem.toplevels
                            if (!tls || tls.length === 0) { root.close(); return }

                            var addrs = []
                            for (var i = 0; i < tls.length; i++) {
                                var addr = (tls[i].address || "").trim()
                                if (!addr) continue
                                if (!addr.startsWith("0x") && !addr.startsWith("0X")) addr = "0x" + addr
                                addrs.push(addr)
                            }

                            if (addrs.length === 0) { root.close(); return }

                            var jqFilter = addrs.map(function(a) {
                                return 'select(.address == "' + a + '" or .address == "' + a.substring(2) + '")'
                            }).join(" // ")

                            Quickshell.execDetached([
                                "sh", "-c",
                                "hyprctl clients -j | jq -r '[.[] | " + jqFilter + " | .pid] | unique | .[]' | xargs -r kill -9"
                            ])
                            root.close()
                        }
                    }
                }

                // Separador 2
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 12
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 1
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    }
                }

                // Ventanas abiertas (solo si hay más de 1)
                Repeater {
                    model: root.showWindows ? root.windowTitles.length : 0
                    delegate: Rectangle {
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: winHov.hovered
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            : "transparent"
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 100 }
                        }
                        HoverHandler { id: winHov }
                        MenuMarqueeText {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                            text: (index >= 0 && index < root.windowTitles.length) ? root.windowTitles[index].title : ""
                            color: Theme.text
                            isHovered: winHov.hovered
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (index < 0 || index >= root.windowTitles.length) { root.close(); return }
                                var addr = root.windowTitles[index].address
                                if (!addr || typeof addr !== 'string') { root.close(); return }
                                addr = addr.trim()
                                if (!addr.startsWith("0x") && !addr.startsWith("0X")) addr = "0x" + addr
                                var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
                                var alive = false
                                for (var i = 0; i < tls.length; i++) {
                                    var ta = (tls[i].address || "").trim()
                                    if (!ta) continue
                                    if (!ta.startsWith("0x") && !ta.startsWith("0X")) ta = "0x" + ta
                                    if (ta === addr) { alive = true; break }
                                }
                                if (alive) Hyprland.dispatch("hl.dsp.focus({window=\"address:" + addr + "\"})")
                                root.close()
                            }
                        }
                    }
                }

                // Separador ventanas
                Item {
                    visible: root.showWindows
                    Layout.fillWidth: true
                    Layout.preferredHeight: 12
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 1
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    }
                }

                // Ejecutar Nueva Instancia
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    color: launchHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }
                    HoverHandler { id: launchHov }
                    MenuMarqueeText {
                        anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                        text: root.appName
                        color: Theme.accent
                        bold: true
                        isHovered: launchHov.hovered
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.currentItem) return
                            var targetApp = AppService.resolveApp(root.currentItem.app, root.currentItem.appId)
                            if (targetApp) {
                                AppService.launch(targetApp)
                            } else {
                                var cmd = root.currentItem.appId || root.currentItem.windowClass
                                if (cmd) {
                                    if (cmd.startsWith("__cls:")) cmd = cmd.substring(6)
                                    AppService.launchByCommand(cmd)
                                }
                            }
                            root.close()
                        }
                    }
                }
            }
        }

        MouseArea {
            id: dismissArea
            z: 0
            enabled: root._shown && root.mode !== "tooltip"
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

            anchors.fill: parent

            readonly property real _marg: Math.max(100, Math.min(win.width, win.height) * 0.08)

            readonly property real excludeZoneY: {
                if (root.dockPos === "bottom") return 0
                else if (root.dockPos === "top") return parent.height - root._effectiveBaseOffset
                else if (root.dockPos === "left") return 0
                else return 0
            }
            readonly property real excludeZoneH: root._effectiveBaseOffset

            function _isInExcludeZone(mx, my) {
                return mx >= 0 && mx <= parent.width
                    && my >= excludeZoneY && my <= excludeZoneY + excludeZoneH
            }

            function _checkProx(mx, my) {
                if (!root.active || !root._shown || root._isEntering) return
                if (win.width <= 0 || win.height <= 0) return
                if (safetyTimer.running) return
                // Si el menú contextual o tooltip está activo, no cerrar por proximidad agresiva
                if (root.mode === "menu" || root.mode === "tooltip") return

                var rowX = previewRow.x
                var rowY = previewRow.y
                var rowW = previewRow.width
                var rowH = previewRow.height

                var minX = rowX - _marg
                var maxX = rowX + rowW + _marg
                var minY = rowY - _marg
                var maxY = rowY + rowH + _marg

                if (root.dockPos === "bottom") {
                    maxY = win.height
                } else if (root.dockPos === "top") {
                    minY = 0
                } else if (root.dockPos === "left") {
                    minX = 0
                } else if (root.dockPos === "right") {
                    maxX = win.width
                }

                var inZone = mx >= minX && mx <= maxX
                          && my >= minY && my <= maxY
                if (!inZone) root.close()
            }

            onClicked: (mouse) => {
                if (!_isInExcludeZone(mouse.x, mouse.y)) {
                    root.close()
                }
            }
            onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
        }
        }
    }
}
