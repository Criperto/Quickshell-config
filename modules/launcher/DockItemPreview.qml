// ─────────────────────────────────────────────────────────────────────────────
// DockItemPreview.qml — Popup unificado del Dock (Vistas previas y Menú contextual).
//
// Soporta 2 modos compartiendo exactamente el mismo PanelWindow y tarjeta de fondo:
//   1. mode == "preview": Vistas previas de ventanas en vivo (hover).
//   2. mode == "menu":    Menú contextual de la app (clic derecho).
//
// Al pasar de vista previa a menú contextual sobre el mismo icono o entre iconos,
// el fondo de la tarjeta NO se cierra: se expande/contrae y deforma continuamente
// mediante SpringAnimation adaptativa, mientras el contenido realiza un cross-fade
// suave de opacidad.
// ─────────────────────────────────────────────────────────────────────────────

import quickshell 1.0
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
    property string mode: "preview" // "preview" | "menu"
    property var currentItem: null
    property ShellScreen currentScreen: null
    property real anchorX: 0
    property real anchorY: 0
    property string dockPos: "bottom"
    property int dockOffset: 0
    property bool animateTransition: false

    readonly property bool isMenuMode: active && mode === "menu"

    // Mapa address→client (hyprctl clients -j) pasado desde Dock.
    // Usado para leer size[] real de cada ventana y calcular aspect ratio.
    property var clientsMap: ({})

    // Duración fija de transición de contenido (fade-out + fade-in).
    readonly property int _transitionDuration: 25

    // ── Parámetros de física de SpringAnimation ─────────────────────────
    readonly property real _previewSpringK: {
        var d = Math.max(30, DockConfig.animSlideResizeDuration)
        return Math.max(4.5, Math.min(12.0, 7.8 * (180 / d)))
    }

    // ── Ventanas activas para modo preview ──────────────────────────────
    readonly property var windows: {
        var _trigger = Hyprland.toplevels?.count ?? 0
        if (!currentItem || !currentItem.toplevels) return []

        var live = ({})
        var activeTls = Hyprland.toplevels?.values ?? []
        for (var j = 0; j < activeTls.length; j++) {
            var a = activeTls[j].address || ""
            if (a && !a.startsWith("0x")) a = "0x" + a
            if (a) live[a] = true
        }

        var arr = []
        for (var i = 0; i < currentItem.toplevels.length; i++) {
            var tl = currentItem.toplevels[i]
            if (!tl) continue
            var addr = tl.address || ""
            if (addr && !addr.startsWith("0x")) addr = "0x" + addr
            if (!addr || !live[addr]) continue
            var title = tl.title || currentItem.app?.name || currentItem.windowClass || "?"
            arr.push({ title: title, address: addr, tl: tl })
        }
        return arr
    }

    onWindowsChanged: {
        if (active && mode === "preview" && windows.length === 0)
            Qt.callLater(close)
    }

    // ── Datos para modo menú contextual ─────────────────────────────────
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
            var title = tl?.title || ""
            if (title === "") title = currentItem.app?.name || currentItem.windowClass || "?"
            titles.push({ title: title, address: tl?.address || "" })
        }
        return titles
    }

    readonly property bool showWindows: windowTitles.length > 1

    readonly property bool showForceClose: currentItem !== null
        && currentItem.toplevels !== undefined
        && currentItem.toplevels.length > 0

    // Process para matar todos los PIDs del item
    Process {
        id: forceKillProc
        running: false
    }

    // ── Timers de control ───────────────────────────────────────────────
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

    // Timer de estabilización de entrada: durante este tiempo ScreencopyView está en pausa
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
        }
    }

    // ── Funciones de Apertura / Cierre ──────────────────────────────────
    function openFor(item, screen, ax, ay, dpos, offset) {
        closeDebounce.stop()
        quickCloseTimer.stop()
        _exitTimer.stop()
        safetyTimer.restart()

        if (active && _shown) {
            animateTransition = true
            mode          = "preview"
            currentItem   = item
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
        } else {
            mode          = "preview"
            animateTransition = false
            currentItem   = item
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
            active        = true
            _shown        = false
            _isEntering   = true
            _entranceTimer.restart()
            Qt.callLater(() => {
                root._shown = true
            })
        }
    }

    function openMenuFor(item, screen, ax, ay, dpos, offset) {
        closeDebounce.stop()
        quickCloseTimer.stop()
        _exitTimer.stop()
        safetyTimer.restart()

        if (active && _shown) {
            animateTransition = true
            mode          = "menu"
            currentItem   = item
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
        } else {
            mode          = "menu"
            animateTransition = false
            currentItem   = item
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
            active        = true
            _shown        = false
            _isEntering   = true
            _entranceTimer.restart()
            Qt.callLater(() => {
                root._shown = true
            })
        }
    }

    function closeImmediate() {
        quickCloseTimer.stop()
        closeDebounce.stop()
        _entranceTimer.stop()
        _exitTimer.stop()
        _isEntering = false
        animateTransition = false
        _shown = false
        active = false
        currentItem = null
    }

    function close() {
        quickCloseTimer.stop()
        closeDebounce.stop()
        _entranceTimer.stop()
        _isEntering = false
        animateTransition = false
        _shown = false
        if (Theme.animationsEnabled) {
            _exitTimer.restart()
        } else {
            active = false
            currentItem = null
        }
    }

    function cancelClose() {
        closeDebounce.stop()
        quickCloseTimer.stop()
        if (active && !_shown) {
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

    PanelWindow {
        id: win
        screen: root.currentScreen
        visible: root.active && root.currentItem !== null
        color: "transparent"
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
        WlrLayershell.margins.bottom: root.dockPos === "bottom" ? root.dockOffset : 0
        WlrLayershell.margins.top:    root.dockPos === "top"    ? root.dockOffset : 0
        WlrLayershell.margins.left:   root.dockPos === "left"   ? root.dockOffset : 0
        WlrLayershell.margins.right:  root.dockPos === "right"  ? root.dockOffset : 0

        // ── Tarjeta Popup (Fondo y contenedor físico único) ─────────────────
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
                + (root.showForceClose ? 1 : 0)

            readonly property real targetWidth_menu: Math.min(320, Math.max(220, longestTxt.implicitWidth + 36))
            readonly property real targetHeight_menu: menuRowCount * 32 + 32

            // Dimensiones target combinadas
            readonly property real targetWidth: root.mode === "menu" ? targetWidth_menu : targetWidth_preview
            readonly property real targetHeight: root.mode === "menu" ? targetHeight_menu : targetHeight_preview

            // Posicionamiento
            readonly property real _winW: win.width > 0 ? win.width : (root.currentScreen?.width ?? 1920)
            readonly property real _winH: win.height > 0 ? win.height : (root.currentScreen?.height ?? 1080)

            readonly property real targetX: {
                if (root.dockPos === "bottom" || root.dockPos === "top") {
                    if (root.mode !== "menu" && isOverflowing) {
                        return (_winW - targetWidth) / 2
                    }
                    var px = root.anchorX - targetWidth / 2
                    return Math.max(8, Math.min(_winW - targetWidth - 8, px))
                } else if (root.dockPos === "left") {
                    return 8
                } else { // right
                    return _winW - targetWidth - 8
                }
            }

            readonly property real targetY: {
                if (root.dockPos === "bottom") {
                    return _winH - targetHeight - 8
                } else if (root.dockPos === "top") {
                    return 8
                } else { // left | right
                    if (root.mode !== "menu" && isOverflowing) {
                        return (_winH - targetHeight) / 2
                    }
                    var py = root.anchorY - targetHeight / 2
                    return Math.max(8, Math.min(_winH - targetHeight - 8, py))
                }
            }

            width: targetWidth
            height: targetHeight
            x: targetX
            y: targetY

            // ── Rigidez dinámica adaptada a la distancia de deformación/traslación ──
            readonly property real _deltaW: Math.abs(targetWidth - width)
            readonly property real _deltaH: Math.abs(targetHeight - height)
            readonly property real _deltaX: Math.abs(targetX - x)
            readonly property real _deltaY: Math.abs(targetY - y)

            readonly property real _dynSpringKWidth: {
                var baseK = root._previewSpringK
                if (_deltaW <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaW) / 150.0, 0.28)
                return Math.max(4.5, Math.min(14.5, baseK * factor))
            }
            readonly property real _dynSpringKHeight: {
                var baseK = root._previewSpringK
                if (_deltaH <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaH) / 150.0, 0.28)
                return Math.max(4.5, Math.min(14.5, baseK * factor))
            }
            readonly property real _dynSpringKX: {
                var baseK = root._previewSpringK
                if (_deltaX <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaX) / 150.0, 0.28)
                return Math.max(4.5, Math.min(14.5, baseK * factor))
            }
            readonly property real _dynSpringKY: {
                var baseK = root._previewSpringK
                if (_deltaY <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaY) / 150.0, 0.28)
                return Math.max(4.5, Math.min(14.5, baseK * factor))
            }

            Behavior on x {
                enabled: Theme.animationsEnabled && root.animateTransition
                SpringAnimation {
                    spring: previewRow._dynSpringKX
                    damping: 0.85
                    mass: 0.45
                    epsilon: 0.25
                }
            }
            Behavior on y {
                enabled: Theme.animationsEnabled && root.animateTransition
                SpringAnimation {
                    spring: previewRow._dynSpringKY
                    damping: 0.85
                    mass: 0.45
                    epsilon: 0.25
                }
            }
            Behavior on width {
                enabled: Theme.animationsEnabled && root.animateTransition
                SpringAnimation {
                    spring: previewRow._dynSpringKWidth
                    damping: 0.85
                    mass: 0.45
                    epsilon: 0.25
                }
            }
            Behavior on height {
                enabled: Theme.animationsEnabled && root.animateTransition
                SpringAnimation {
                    spring: previewRow._dynSpringKHeight
                    damping: 0.85
                    mass: 0.45
                    epsilon: 0.25
                }
            }

            // ── Animación de expansión/colapso desde la base del icono (cuadrado rojo) ──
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

            transform: Scale {
                id: expandScale
                origin.x: previewRow._anchorRelX
                origin.y: previewRow._anchorRelY
                xScale: root._shown ? 1.0 : 0.15
                yScale: root._shown ? 1.0 : 0.08

                Behavior on xScale {
                    enabled: Theme.animationsEnabled
                    SpringAnimation {
                        spring: root._previewSpringK
                        damping: 0.85
                        mass: 0.45
                        epsilon: 0.005
                    }
                }
                Behavior on yScale {
                    enabled: Theme.animationsEnabled
                    SpringAnimation {
                        spring: root._previewSpringK
                        damping: 0.85
                        mass: 0.45
                        epsilon: 0.005
                    }
                }
            }

            opacity: root._shown ? 1.0 : 0.0
            Behavior on opacity {
                enabled: Theme.animationsEnabled
                NumberAnimation {
                    duration: root._shown ? 65 : 45
                    easing.type: root._shown ? Easing.OutCubic : Easing.InCubic
                }
            }

            HoverHandler {
                id: rowHover
                onHoveredChanged: {
                    if (hovered) root.cancelClose()
                    else         root.scheduleClose()
                }
            }

            Rectangle {
                id: rowBg
                anchors.fill: parent
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.1),
                               DockConfig.effectiveBgOpacity)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                border.width: 1
            }

            // ── Vistas previas (modo Preview) ───────────────────────────────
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
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 65; easing.type: Easing.OutCubic }
                }

                Behavior on contentX {
                    enabled: Theme.animationsEnabled
                    SpringAnimation {
                        spring: 6.5
                        damping: 0.85
                        mass: 0.45
                        epsilon: 0.25
                    }
                }
                Behavior on contentY {
                    enabled: Theme.animationsEnabled
                    SpringAnimation {
                        spring: 6.5
                        damping: 0.85
                        mass: 0.45
                        epsilon: 0.25
                    }
                }

                WheelHandler {
                    id: wheelHnd
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: (event) => {
                        if (previewRow.isHorizontal) {
                            var delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
                            var targetX = tilesFlickable.contentX - delta * 0.8
                            var maxX = Math.max(0, tilesFlickable.contentWidth - tilesFlickable.width)
                            tilesFlickable.contentX = Math.max(0, Math.min(maxX, targetX))
                        } else {
                            var deltaY = event.angleDelta.y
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

                    Row {
                        id: flowRow
                        spacing: previewRow.gap

                        Repeater {
                            model: root.windows

                            delegate: Item {
                                id: tileClip
                                required property var modelData
                                required property int index

                                property bool isClosing: false

                                readonly property int effW: previewRow._tileWidthForAddr(modelData.address)
                                readonly property int effH: previewRow.tileH

                                width: previewRow.isHorizontal ? effW : previewRow.width - 16
                                height: previewRow.isHorizontal ? (previewRow.height - (previewRow.showScrollbar ? 22 : 16)) : (effH + previewRow.titleH)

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
                                        captureSource: (root.active && root._shown && !root._isEntering && root.mode === "preview" && !tileClip.isClosing && previewBox._validForCapture && tileClip.isTileInViewport)
                                            ? (tileClip.modelData.tl?.wayland ?? null)
                                            : null
                                        live: root.active && root._shown && !root._isEntering && root.mode === "preview" && !tileClip.isClosing && captureSource !== null && tileClip.isTileInViewport
                                        layer.enabled: false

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

                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: closeBtn.left
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tileClip.modelData.title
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
                                        radius: 9
                                        color: closeHov.hovered
                                            ? Qt.rgba(1, 0.2, 0.2, 0.8)
                                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                            ColorAnimation { duration: 100 }
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "×"
                                            color: closeHov.hovered ? "white" : Theme.text
                                            font { pixelSize: 13; bold: true }
                                        }

                                        HoverHandler { id: closeHov }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                tileClip.isClosing = true
                                                var a = tileClip.modelData.address
                                                if (a && !a.startsWith("0x")) a = "0x" + a
                                                Hyprland.dispatch("hl.dsp.window.close({window=\"address:" + a + "\"})")
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    onClicked: (mouse) => {
                                        var addr = tileClip.modelData.address
                                        if (!addr.startsWith("0x")) addr = "0x" + addr
                                        if (mouse.button === Qt.MiddleButton) {
                                            tileClip.isClosing = true
                                            if (mouse.modifiers & Qt.ShiftModifier)
                                                Hyprland.dispatch("killwindow address:" + addr)
                                            else
                                                Hyprland.dispatch("hl.dsp.window.close({window=\"address:" + addr + "\"})")
                                        } else {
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
                                        enabled: Theme.animationsEnabled
                                        ColorAnimation { duration: 120 }
                                    }
                                    z: 1
                                    HoverHandler { id: tileHov }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: scrollbarTrack
                visible: previewRow.showScrollbar && previewRow.isHorizontal && root.mode === "preview"
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 24
                height: 4
                radius: 2
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                z: 5

                Rectangle {
                    id: scrollbarThumb
                    height: parent.height
                    radius: 2
                    color: Theme.accent
                    width: Math.max(24, parent.width * (tilesFlickable.width / Math.max(1, tilesFlickable.contentWidth)))
                    x: Math.max(0, Math.min(parent.width - width, (tilesFlickable.contentX / Math.max(1, tilesFlickable.contentWidth - tilesFlickable.width)) * (parent.width - width)))
                }
            }

            // ── Menú contextual (modo Menu) ─────────────────────────────────
            Text {
                id: longestTxt
                visible: false
                font { pixelSize: 13; family: Theme.fontFamily }
                text: {
                    var max = previewRow.pinLabel
                    var launchLbl = root.appName
                    if (launchLbl.length > max.length) max = launchLbl
                    for (var i = 0; i < root.actions.length; i++) {
                        var n = root.actions[i].name || ""
                        if (n.length > max.length) max = n
                    }
                    for (var j = 0; j < root.windowTitles.length; j++) {
                        var t = root.windowTitles[j].title || ""
                        if (t.length > max.length) max = t
                    }
                    var fc = I18n.t("launcher.dock.force_close", "Forzar cierre")
                    if (fc.length > max.length) max = fc
                    return max
                }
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
                    enabled: Theme.animationsEnabled
                    NumberAnimation {
                        duration: 75
                        easing.type: Easing.OutCubic
                    }
                }

                // ── Desktop actions ──────────────────────────────────────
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
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 100 }
                        }
                        HoverHandler { id: actHov }

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            verticalAlignment: Text.AlignVCenter
                            text: modelData.name || ""
                            color: Theme.text
                            elide: Text.ElideRight
                            font { pixelSize: 13; family: Theme.fontFamily }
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

                // ── Separador ────────────────────────────────────────────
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

                // ── Fijar / Desfijar ─────────────────────────────────────
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    color: pinHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 100 }
                    }
                    HoverHandler { id: pinHov }
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        text: previewRow.pinLabel
                        color: Theme.text
                        elide: Text.ElideRight
                        font { pixelSize: 13; family: Theme.fontFamily }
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

                // ── Forzar cierre ────────────────────────────────────────
                Rectangle {
                    visible: root.showForceClose
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    readonly property color _dangerColor: "#e05555"
                    color: killHov.hovered
                        ? Qt.rgba(_dangerColor.r, _dangerColor.g, _dangerColor.b, 0.22)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 100 }
                    }
                    HoverHandler { id: killHov }
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        text: I18n.t("launcher.dock.force_close", "Forzar cierre")
                        color: "#e05555"
                        elide: Text.ElideRight
                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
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

                            forceKillProc.command = [
                                "sh", "-c",
                                "hyprctl clients -j | jq -r '[.[] | " + jqFilter + " | .pid] | unique | .[]' | xargs -r kill -9"
                            ]
                            forceKillProc.running = false
                            forceKillProc.running = true
                            root.close()
                        }
                    }
                }

                // ── Separador 2 ──────────────────────────────────────────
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

                // ── Ventanas abiertas (solo si hay más de 1) ─────────────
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
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 100 }
                        }
                        HoverHandler { id: winHov }
                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            verticalAlignment: Text.AlignVCenter
                            text: root.windowTitles[index].title
                            color: Theme.text
                            elide: Text.ElideRight
                            font { pixelSize: 13; family: Theme.fontFamily }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var addr = root.windowTitles[index].address
                                if (!addr || typeof addr !== 'string') { root.close(); return }
                                addr = addr.trim()
                                if (!addr.startsWith("0x") && !addr.startsWith("0X")) addr = "0x" + addr
                                var tls = Hyprland.toplevels?.values ?? []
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

                // ── Separador ventanas ────────────────────────────────────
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

                // ── Ejecutar Nueva Instancia ──────────────────────────────
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    color: launchHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 100 }
                    }
                    HoverHandler { id: launchHov }
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        text: root.appName
                        color: Theme.accent
                        elide: Text.ElideRight
                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.currentItem) return
                            if (root.currentItem.app) {
                                AppService.launch(root.currentItem.app)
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
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

            anchors.fill: parent

            readonly property real _marg: Math.max(100, Math.min(win.width, win.height) * 0.08)

            readonly property real excludeZoneY: {
                if (root.dockPos === "bottom") return 0
                else if (root.dockPos === "top") return parent.height - root.dockOffset
                else if (root.dockPos === "left") return 0
                else return 0
            }
            readonly property real excludeZoneH: root.dockOffset

            function _isInExcludeZone(mx, my) {
                return mx >= 0 && mx <= parent.width
                    && my >= excludeZoneY && my <= excludeZoneY + excludeZoneH
            }

            function _checkProx(mx, my) {
                if (!root.active || !root._shown || root._isEntering) return
                if (win.width <= 0 || win.height <= 0) return
                if (safetyTimer.running) return
                // Si el menú contextual está abierto, no cerrar por proximidad agresiva
                if (root.mode === "menu") return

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
