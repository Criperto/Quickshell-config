// ─────────────────────────────────────────────────────────────────────────────
// DockItemPreview.qml — Popup de vistas previas de ventanas (hover dock item).
// Muestra un tile por toplevel con título + botón cerrar + preview live
// (ScreencopyView de la wayland-handle). Mismo dismiss-por-proximidad que
// DockItemMenu. Mientras esté abierto, el dock no se auto-oculta.
//
// Arquitectura de eventos:
//   El PanelWindow usa anclaje de 3 lados (excluye el borde del dock), así
//   la franja del dock nunca queda cubierta por el Overlay. El dock
//   (WlrLayer.Top) recibe eventos directamente en esa franja: clicks derechos
//   llegan al itemMa de Dock.qml, que llama previewMenu.close() y luego
//   contextMenu.openFor(). El cambio de ícono con la preview abierta funciona
//   vía el itemHov.onHoveredChanged del propio dock.
// ─────────────────────────────────────────────────────────────────────────────

import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    property bool active: false
    property bool _shown: false
    property bool _isEntering: false
    property var currentItem: null
    property ShellScreen currentScreen: null
    property real anchorX: 0
    property real anchorY: 0
    property string dockPos: "bottom"
    property int dockOffset: 0
    property bool animateTransition: false

    // Mapa address→client (hyprctl clients -j) pasado desde Dock.
    // Usado para leer size[] real de cada ventana y calcular aspect ratio.
    property var clientsMap: ({})

    // Duración fija de transición de contenido (fade-out + fade-in).
    // Reducida para respuesta más rápida al cambiar entre iconos.
    readonly property int _transitionDuration: 25

    // ── Parámetros de física de SpringAnimation ─────────────────────────
    readonly property real _previewSpringK: {
        var d = Math.max(30, DockConfig.animSlideResizeDuration)
        return Math.max(2.5, Math.min(6.5, 4.2 * (180 / d)))
    }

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
        if (active && windows.length === 0)
            Qt.callLater(close)
    }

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
    // Reducido significativamente para respuesta más rápida al cambiar entre iconos.
    Timer {
        id: closeDebounce
        interval: 120
        repeat: false
        onTriggered: root.close()
    }

    // Timer de estabilización de entrada: durante este tiempo ScreencopyView está en pausa
    Timer {
        id: _entranceTimer
        interval: 220
        repeat: false
        onTriggered: root._isEntering = false
    }

    // Timer de salida: espera a que termine la animación de cierre antes de desmapear el Overlay
    Timer {
        id: _exitTimer
        interval: 180
        repeat: false
        onTriggered: {
            root.active = false
            root.currentItem = null
        }
    }

    function openFor(item, screen, ax, ay, dpos, offset) {
        closeDebounce.stop()
        quickCloseTimer.stop()
        _exitTimer.stop()
        safetyTimer.restart()

        if (active && _shown) {
            animateTransition = true
            currentItem   = item
            currentScreen = screen
            anchorX       = ax
            anchorY       = ay
            dockPos       = dpos
            dockOffset    = offset || 0
        } else {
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

    readonly property var currentCardGeometry: ({
        x: previewRow.x,
        y: previewRow.y,
        width: previewRow.width,
        height: previewRow.height
    })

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

    function scheduleClose() { closeDebounce.restart() }
    function quickClose()   { quickCloseTimer.restart() }

    PanelWindow {
        id: win
        screen: root.currentScreen
        visible: root.active
        color: "transparent"
        WlrLayershell.namespace: "qs-dock-preview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.exclusiveZone: 0  // Sin reserva de espacio — overlay puro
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

        // ── Row/Column de tiles ─────────────────────────────────────────────
        Item {
            id: previewRow
            z: 1
            clip: true

            // ── Rigidez dinámica adaptada a la distancia de deformación/traslación ──
            // Mayor distancia a expandir -> mayor fuerza/rapidez para cubrir el tramo con agilidad
            // Menor distancia -> deformación suave, pausada y orgánica (efecto plastilina)
            readonly property real _deltaW: Math.abs(targetWidth - width)
            readonly property real _deltaH: Math.abs(targetHeight - height)
            readonly property real _deltaX: Math.abs(targetX - x)
            readonly property real _deltaY: Math.abs(targetY - y)

            readonly property real _dynSpringKWidth: {
                var baseK = root._previewSpringK
                if (_deltaW <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaW) / 150.0, 0.28)
                return Math.max(2.5, Math.min(7.5, baseK * factor))
            }
            readonly property real _dynSpringKHeight: {
                var baseK = root._previewSpringK
                if (_deltaH <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaH) / 150.0, 0.28)
                return Math.max(2.5, Math.min(7.5, baseK * factor))
            }
            readonly property real _dynSpringKX: {
                var baseK = root._previewSpringK
                if (_deltaX <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaX) / 150.0, 0.28)
                return Math.max(2.5, Math.min(7.5, baseK * factor))
            }
            readonly property real _dynSpringKY: {
                var baseK = root._previewSpringK
                if (_deltaY <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaY) / 150.0, 0.28)
                return Math.max(2.5, Math.min(7.5, baseK * factor))
            }

            Behavior on x {
                enabled: Theme.animationsEnabled && (root.animateTransition)
                SpringAnimation {
                    spring: previewRow._dynSpringKX
                    damping: 0.85
                    mass: 0.75
                    epsilon: 0.25
                }
            }
            Behavior on y {
                enabled: Theme.animationsEnabled && (root.animateTransition)
                SpringAnimation {
                    spring: previewRow._dynSpringKY
                    damping: 0.85
                    mass: 0.75
                    epsilon: 0.25
                }
            }
            Behavior on width {
                enabled: Theme.animationsEnabled && (root.animateTransition)
                SpringAnimation {
                    spring: previewRow._dynSpringKWidth
                    damping: 0.85
                    mass: 0.75
                    epsilon: 0.25
                }
            }
            Behavior on height {
                enabled: Theme.animationsEnabled && (root.animateTransition)
                SpringAnimation {
                    spring: previewRow._dynSpringKHeight
                    damping: 0.85
                    mass: 0.75
                    epsilon: 0.25
                }
            }

            readonly property int tileW: DockConfig.previewWidth   // ancho máximo por tile
            readonly property int tileH: Math.round(tileW * 180 / 280)
            readonly property int titleH: 28
            readonly property int gap: 10
            readonly property bool isHorizontal: root.dockPos === "bottom" || root.dockPos === "top"

            // Piso de ancho: evita tiles ridículamente angostos.
            readonly property int minTileW: Math.max(120, Math.round(tileW * 0.45))

            // Calcula el ancho efectivo de una ventana por su address,
            // usando el aspect ratio real de clientsMap (si disponible).
            // Fallback a tileW (ancho máximo) si no hay datos.
            function _tileWidthForAddr(addr) {
                var c = root.clientsMap ? root.clientsMap[addr] : null
                if (!c || !c.size || c.size.length < 2) return tileW
                var w = c.size[0], h = c.size[1]
                if (w <= 0 || h <= 0) return tileW
                var fromAspect = Math.round(tileH * (w / h))
                return Math.max(minTileW, Math.min(tileW, fromAspect))
            }

            // targetWidth es la suma de anchos individuales de cada tile +
            // gaps + padding. Cada ventana puede tener ancho distinto.
            // targetWidth es la suma de anchos individuales de cada tile +
            // gaps + padding. Cada ventana puede tener ancho distinto.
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
                    // Vertical: usar el ancho del único tile visible (el más ancho si hay varios)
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

            readonly property real targetWidth: Math.min(maxAllowedWidth, unconstrainedWidth)
            readonly property real targetHeight: isHorizontal
                ? (showScrollbar ? (tileH + titleH + 22) : (tileH + titleH + 16))
                : Math.min(maxAllowedHeight, unconstrainedHeight)

            // ── Posicionamiento usando dimensiones de ventana o screen en fallback ──
            readonly property real _winW: win.width > 0 ? win.width : (root.currentScreen?.width ?? 1920)
            readonly property real _winH: win.height > 0 ? win.height : (root.currentScreen?.height ?? 1080)

            readonly property real targetX: {
                if (root.dockPos === "bottom" || root.dockPos === "top") {
                    if (isOverflowing) {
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
                    if (isOverflowing) {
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
                        mass: 0.75
                        epsilon: 0.005
                    }
                }
                Behavior on yScale {
                    enabled: Theme.animationsEnabled
                    SpringAnimation {
                        spring: root._previewSpringK
                        damping: 0.85
                        mass: 0.75
                        epsilon: 0.005
                    }
                }
            }

            opacity: root._shown ? 1.0 : 0.0
            Behavior on opacity {
                enabled: Theme.animationsEnabled
                NumberAnimation {
                    duration: root._shown ? 120 : 90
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
                flickableDirection: previewRow.isHorizontal ? Flickable.HorizontalFlick : Flickable.VerticalFlick

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    propagateComposedEvents: true
                    onWheel: (wheel) => {
                        var delta = (wheel.angleDelta.y !== 0 ? -wheel.angleDelta.y : -wheel.angleDelta.x)
                        if (previewRow.isHorizontal) {
                            smoothScrollAnimX.stop()
                            var startX = smoothScrollAnimX.running ? smoothScrollAnimX.to : tilesFlickable.contentX
                            var targetX = Math.max(0, Math.min(tilesFlickable.contentWidth - tilesFlickable.width, startX + delta * 1.5))
                            smoothScrollAnimX.from = tilesFlickable.contentX
                            smoothScrollAnimX.to = targetX
                            smoothScrollAnimX.start()
                        } else {
                            smoothScrollAnimY.stop()
                            var startY = smoothScrollAnimY.running ? smoothScrollAnimY.to : tilesFlickable.contentY
                            var targetY = Math.max(0, Math.min(tilesFlickable.contentHeight - tilesFlickable.height, startY + delta * 1.5))
                            smoothScrollAnimY.from = tilesFlickable.contentY
                            smoothScrollAnimY.to = targetY
                            smoothScrollAnimY.start()
                        }
                    }
                }

                SpringAnimation {
                    id: smoothScrollAnimX
                    target: tilesFlickable
                    property: "contentX"
                    spring: root._previewSpringK
                    damping: 0.85
                    mass: 0.75
                    epsilon: 0.5
                }

                SpringAnimation {
                    id: smoothScrollAnimY
                    target: tilesFlickable
                    property: "contentY"
                    spring: root._previewSpringK
                    damping: 0.85
                    mass: 0.75
                    epsilon: 0.5
                }

                Row {
                    id: gridContent
                    spacing: previewRow.gap
                    height: tilesFlickable.height

                    Repeater {
                        model: root.windows

                        delegate: ClippingRectangle {
                            id: tileClip
                            required property var modelData
                            required property int index
                            property bool isClosing: false

                            readonly property int _effectiveTileW: previewRow._tileWidthForAddr(modelData.address)

                            width: previewRow.isHorizontal ? _effectiveTileW : previewRow.tileW
                            height: previewRow.isHorizontal ? (previewRow.tileH + previewRow.titleH) : (previewRow.tileH + previewRow.titleH)

                            // Culling de viewport: sólo cargar/renderear la screencopy si el tile está dentro de la zona visible del scroll
                            readonly property bool isTileInViewport: {
                                if (!root.active) return false
                                if (!previewRow.isOverflowing) return true
                                if (previewRow.isHorizontal) {
                                    var tileLeft = x
                                    var tileRight = x + width
                                    var viewLeft = tilesFlickable.contentX - 40
                                    var viewRight = tilesFlickable.contentX + tilesFlickable.width + 40
                                    return tileRight >= viewLeft && tileLeft <= viewRight
                                } else {
                                    var tileTop = y
                                    var tileBottom = y + height
                                    var viewTop = tilesFlickable.contentY - 40
                                    var viewBottom = tilesFlickable.contentY + tilesFlickable.height + 40
                                    return tileBottom >= viewTop && tileTop <= viewBottom
                                }
                            }

                            radius: 8
                            color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.35)

                            // ── Title bar ──────────────────────────────────────
                            Rectangle {
                                id: titleBar
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: previewRow.titleH
                                color: Qt.rgba(0, 0, 0, 0.25)
                                z: 2

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: closeBtn.width + 16
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                    text: tileClip.modelData.title
                                    color: Theme.text
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                }

                                MouseArea {
                                    id: closeBtn
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.rightMargin: 4
                                    width: 24; height: 24
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    Text {
                                        anchors.centerIn: parent
                                        text: "×"
                                        color: closeBtn.containsMouse
                                            ? Qt.rgba(0.9, 0.3, 0.3, 1.0)
                                            : Theme.text
                                        font { pixelSize: 18; bold: true; family: Theme.fontFamily }
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                             ColorAnimation { duration: 100 } }
                                    }
                                    onClicked: {
                                        tileClip.isClosing = true
                                        var addr = tileClip.modelData.address
                                        if (addr) {
                                            if (!addr.startsWith("0x")) addr = "0x" + addr
                                            if (root.windows.length <= 1) {
                                                root.close()
                                            }
                                            Hyprland.dispatch("hl.dsp.window.close({window=\"address:" + addr + "\"})")
                                        }
                                    }
                                }
                            }

                            // ── Preview live (ScreencopyView) ──────────────────
                            Rectangle {
                                id: previewBox
                                anchors.top: titleBar.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                color: "transparent"
                                clip: true

                                // Gate: require both the QML box AND the real
                                // Hyprland surface to have positive dimensions.
                                // Without the surface check, ScreencopyView asks
                                // the compositor for a zero-sized frame → fatal
                                // wl_shm protocol error → crash.
                                readonly property bool _validForCapture: {
                                    if (tileClip.isClosing) return false
                                    if (width < 4 || height < 4) return false
                                    if (!tileClip.modelData || !tileClip.modelData.tl || tileClip.modelData.tl.wayland == null) return false
                                    var addr = tileClip.modelData.address || ""
                                    var c = root.clientsMap ? root.clientsMap[addr] : null
                                    if (c && c.size && c.size.length >= 2) {
                                        if (c.size[0] <= 0 || c.size[1] <= 0) return false
                                    } else {
                                        // Fallback: check lastIpcObject from the toplevel
                                        var ipc = tileClip.modelData.tl?.lastIpcObject
                                        if (ipc && ipc.size && ipc.size.length >= 2) {
                                            if (ipc.size[0] <= 0 || ipc.size[1] <= 0) return false
                                        }
                                    }
                                    return true
                                }

                                ScreencopyView {
                                    id: capture
                                    anchors.fill: parent
                                    captureSource: (root.active && root._shown && !root._isEntering && !tileClip.isClosing && previewBox._validForCapture && tileClip.isTileInViewport)
                                        ? (tileClip.modelData.tl?.wayland ?? null)
                                        : null
                                    live: root.active && root._shown && !root._isEntering && !tileClip.isClosing && captureSource !== null && tileClip.isTileInViewport
                                    paintCursor: false
                                    smooth: true

                                    opacity: 0
                                    Behavior on opacity {
                                        enabled: Theme.animationsEnabled
                                        
                                        NumberAnimation {
                                            duration: Math.max(120, root._transitionDuration * 2.5)
                                            easing.type: Easing.OutCubic
                                        }
                                    }

                                    layer.enabled: true
                                    layer.smooth: true
                                    layer.effect: MultiEffect {
                                        blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
                                        blurMax: HyprlandConfig.quickshellBlurMax
                                        blur: DockConfig.previewUseOverviewBlur ? (OverviewState?.blurStrength ?? 0) : 0
                                        blurMultiplier: 1.2
                                    }

                                    onCaptureSourceChanged: {
                                        // FIX: Limpiar opacity residual antes de iniciar nueva captura
                                        _cleanupTimer.restart()
                                        _renderDelayTimer.stop()
                                        capture.opacity = 0
                                        if (captureSource !== null) {
                                            _renderDelayTimer.restart()
                                        }
                                    }
                                }

                                AppIcon {
                                    id: fallbackIcon
                                    anchors.centerIn: parent
                                    readonly property real iconSize: Math.min(parent.width, parent.height) * 0.45
                                    width: Math.max(16, Math.min(64, iconSize))
                                    height: width
                                    appClass: root.currentItem?.windowClass || ""
                                    visible: width >= 16 && (!previewBox._validForCapture || !tileClip.isTileInViewport || capture.opacity < 0.5)
                                }
                            }

                            // ── Renderizado con timer de delay para evitar parpadeo ──────
                            // Reducido para respuesta más rápida.
                            Timer {
                                id: _renderDelayTimer
                                interval: Math.max(20, root._transitionDuration)
                                repeat: false
                                onTriggered: {
                                    // Verificar que aún es válido antes de mostrar
                                    if (capture.visible && capture.opacity < 0.5) {
                                        capture.opacity = 1
                                    }
                                }
                            }

                            // FIX: Timer para limpieza de opacity residual
                            // Si el captureSource cambia mientras está animando, limpiar opacity
                            // Reducido para respuesta más rápida.
                            Timer {
                                id: _cleanupTimer
                                interval: 15
                                repeat: false
                                onTriggered: capture.opacity = 0
                            }

                            // Click sobre tile → focus a esa ventana
                            MouseArea {
                                anchors.fill: parent
                                anchors.topMargin: previewRow.titleH
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: (mouse) => {
                                    var addr = tileClip.modelData.address
                                    if (!addr) { root.close(); return }
                                    if (!addr.startsWith("0x")) addr = "0x" + addr
                                    if (mouse.button === Qt.MiddleButton) {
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

                            // Tinte hover suave
                            Rectangle {
                                anchors.fill: parent
                                anchors.topMargin: previewRow.titleH
                                color: tileHov.hovered
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                    : "transparent"
                                Behavior on color {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 120 } }
                                z: 1
                                HoverHandler { id: tileHov }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: scrollbarTrack
                visible: previewRow.showScrollbar && previewRow.isHorizontal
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
        }

        MouseArea {
            id: dismissArea
            z: 0
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton

            anchors.fill: parent

            // Margen de proximidad: radio alrededor del previewRow
            readonly property real _marg: Math.max(100, Math.min(win.width, win.height) * 0.08)

            // Zona excluida de clicks: donde están los iconos del dock
            // Para dock en bottom: excludeZoneY = 0, excludeZoneH = dockOffset
            // Esto deja libre la zona donde están los iconos del dock
            readonly property real excludeZoneY: {
                if (root.dockPos === "bottom") return 0
                else if (root.dockPos === "top") return parent.height - root.dockOffset
                else if (root.dockPos === "left") return 0
                else return 0
            }
            readonly property real excludeZoneH: root.dockOffset

            // Verificar si el punto está en la zona excluida (zona del dock)
            function _isInExcludeZone(mx, my) {
                return mx >= 0 && mx <= parent.width
                    && my >= excludeZoneY && my <= excludeZoneY + excludeZoneH
            }

            function _checkProx(mx, my) {
                if (!root.active || !root._shown || root._isEntering) return
                if (win.width <= 0 || win.height <= 0) return
                if (safetyTimer.running) return

                var rowX = previewRow.x
                var rowY = previewRow.y
                var rowW = previewRow.width
                var rowH = previewRow.height

                var minX = rowX - _marg
                var maxX = rowX + rowW + _marg
                var minY = rowY - _marg
                var maxY = rowY + rowH + _marg

                // Para dock en la posición correspondiente, extiende la zona de seguridad
                // hasta el borde del dock para permitir que el cursor viaje desde el dock
                // a la preview sin cerrar.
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

            // Rechazar clicks en la zona del dock
            onClicked: (mouse) => {
                if (!_isInExcludeZone(mouse.x, mouse.y)) {
                    root.close()
                }
            }
            onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
        }
    }
}
