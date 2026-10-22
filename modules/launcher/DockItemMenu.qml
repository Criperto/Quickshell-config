// ─────────────────────────────────────────────────────────────────────────────
// DockItemMenu.qml  ─── Popup contextual del Dock (clic derecho).
// Muestra: fijar/desfijar app + lista de Desktop Actions del .desktop.
// ─────────────────────────────────────────────────────────────────────────────

import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    property bool active: false
    property bool _shown: false
    property bool _isEntering: false
    property bool _isMorphing: false
    property var currentItem: null
    property ShellScreen currentScreen: null
    property real anchorX: 0
    property real anchorY: 0
    property string dockPos: "bottom"
    property int dockThick: 60
    property int baseThick: 0
    property int hoverThick: 0
    property bool isHoveringIcons: false
    property var initialGeometry: null

    readonly property int _effectiveBaseThick: baseThick > 0 ? baseThick : dockThick
    readonly property int _effectiveHoverThick: hoverThick > 0 ? hoverThick : (dockThick > 0 ? dockThick : _effectiveBaseThick)

    // ── Parámetros de física de SpringAnimation ─────────────────────────
    readonly property real _menuSpringK: {
        var d = Math.max(30, DockConfig.animSlideResizeDuration)
        return Math.max(2.5, Math.min(6.5, 4.2 * (180 / d)))
    }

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

    // «Forzar cierre» solo aparece si la app tiene al menos una ventana abierta
    readonly property bool showForceClose: currentItem !== null
        && currentItem.toplevels !== undefined
        && currentItem.toplevels.length > 0

    Timer {
        id: safetyTimer
        interval: 300
        running: false
        repeat: false
    }

    // Timer de estabilización de entrada
    Timer {
        id: _entranceTimer
        interval: 200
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
            root.initialGeometry = null
        }
    }

    // Process para matar todos los PIDs del item
    Process {
        id: forceKillProc
        running: false
    }

    function openFor(item, screen, ax, ay, dpos, thick, fromGeom) {
        _exitTimer.stop()
        safetyTimer.restart()

        currentItem   = item
        currentScreen = screen
        anchorX       = ax
        anchorY       = ay
        dockPos       = dpos
        dockThick     = thick || 60

        if (fromGeom && fromGeom.width > 0 && fromGeom.height > 0) {
            // Venimos de una preview abierta -> Morphing continuo
            initialGeometry = fromGeom
            _isMorphing = true
            _isEntering = false
            active = true
            _shown = true
            Qt.callLater(() => {
                root._isMorphing = false
            })
        } else {
            // Apertura estándar (brotar desde el icono)
            initialGeometry = null
            _isMorphing = false
            active = true
            _shown = false
            _isEntering = true
            _entranceTimer.restart()
            Qt.callLater(() => {
                root._shown = true
            })
        }
    }

    function close() {
        _entranceTimer.stop()
        _isEntering = false
        _isMorphing = false
        _shown = false
        if (Theme.animationsEnabled) {
            _exitTimer.restart()
        } else {
            active = false
            currentItem = null
            initialGeometry = null
        }
    }

    function cancelClose() {
        if (active && !_shown) {
            _exitTimer.stop()
            _shown = true
        }
    }

    PanelWindow {
        id: win
        screen: root.currentScreen
        visible: root.active && root.currentItem !== null
        color: "transparent"
        WlrLayershell.namespace: "qs-dock-menu"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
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
        WlrLayershell.margins.bottom: root.dockPos === "bottom" ? root._effectiveBaseThick : 0
        WlrLayershell.margins.top:    root.dockPos === "top"    ? root._effectiveBaseThick : 0
        WlrLayershell.margins.left:   root.dockPos === "left"   ? root._effectiveBaseThick : 0
        WlrLayershell.margins.right:  root.dockPos === "right"  ? root._effectiveBaseThick : 0

        // Cierra por proximidad: si el cursor se aleja más del 8% de la pantalla
        // del borde del menú, se cierra. Un click fuera también cierra.
        // z:0 → el menú (z:1) intercepta los eventos sobre su área primero.
        MouseArea {
            id: dismissArea
            anchors.fill: parent
            z: 0
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

            // Margen = 8% de la dimensión más pequeña del PanelWindow (con un mínimo de 100px para robustez)
            // Inicializar con valor seguro para evitar NaN antes de que win.width/height estén disponibles
            property real _marg: Math.max(100, Math.min(Math.max(1, win.width), Math.max(1, win.height)) * 0.08)

            function _checkProx(mx, my) {
                if (!root.active || !root._shown || root._isEntering) return
                if (!safetyTimer || safetyTimer.running) return
                if (win.width <= 1 || win.height <= 1) return

                var minX = menu.x - _marg
                var maxX = menu.x + menu.width + _marg
                var minY = menu.y - _marg
                var maxY = menu.y + menu.height + _marg

                // Extend safety zone to the edge of the screen towards the dock
                // so the cursor can travel from the dock to the menu safely.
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

            // Cada vez que el cursor se mueve en el área transparente, verificar distancia.
            onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
            // Click fuera del menú (la zona z:1 absorbe los clicks sobre el menú).
            onClicked: root.close()
        }

        Rectangle {
            id: menu
            z: 1
            radius: 12
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Math.min(1, Theme.surface.hsvValue + 0.1),
                           DockConfig.effectiveBgOpacity)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
            border.width: 1
            clip: true

            readonly property int itemH: 32
            readonly property int rowCount: 2
                + (root.actions.length > 0 ? 1 + root.actions.length : 0)
                + (root.showWindows ? 1 + root.windowTitles.length : 0)
                + (root.showForceClose ? 1 : 0)  // botón forzar cierre (sin sep propio)

            readonly property real _winW: win.width > 0 ? win.width : (root.currentScreen?.width ?? 1920)
            readonly property real _winH: win.height > 0 ? win.height : (root.currentScreen?.height ?? 1080)

            readonly property real targetWidth: Math.min(320, Math.max(220, longestTxt.implicitWidth + 36))
            readonly property real targetHeight: rowCount * itemH + 32

            readonly property real extraSeparation: (root.isHoveringIcons)
                ? Math.max(0, root._effectiveHoverThick - root._effectiveBaseThick)
                : 0

            readonly property real targetX: {
                if (root.dockPos === "bottom" || root.dockPos === "top") {
                    var px = root.anchorX - targetWidth / 2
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
                    var py = root.anchorY - targetHeight / 2
                    return Math.max(8, Math.min(_winH - targetHeight - 8, py))
                }
            }

            width: (root._isMorphing && root.initialGeometry) ? root.initialGeometry.width : targetWidth
            height: (root._isMorphing && root.initialGeometry) ? root.initialGeometry.height : targetHeight
            x: (root._isMorphing && root.initialGeometry) ? root.initialGeometry.x : targetX
            y: (root._isMorphing && root.initialGeometry) ? root.initialGeometry.y : targetY

            // ── Rigidez dinámica adaptada a la distancia de deformación/traslación ──
            readonly property real _deltaW: Math.abs(targetWidth - width)
            readonly property real _deltaH: Math.abs(targetHeight - height)
            readonly property real _deltaX: Math.abs(targetX - x)
            readonly property real _deltaY: Math.abs(targetY - y)

            readonly property real _dynSpringKWidth: {
                var baseK = root._menuSpringK
                if (_deltaW <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaW) / 150.0, 0.28)
                return Math.max(2.5, Math.min(7.5, baseK * factor))
            }
            readonly property real _dynSpringKHeight: {
                var baseK = root._menuSpringK
                if (_deltaH <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaH) / 150.0, 0.28)
                return Math.max(2.5, Math.min(7.5, baseK * factor))
            }
            readonly property real _dynSpringKX: {
                var baseK = root._menuSpringK
                if (_deltaX <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaX) / 150.0, 0.28)
                return Math.max(2.5, Math.min(7.5, baseK * factor))
            }
            readonly property real _dynSpringKY: {
                var baseK = root._menuSpringK
                if (_deltaY <= 1) return baseK
                var factor = Math.pow(Math.max(30, _deltaY) / 150.0, 0.28)
                return Math.max(2.5, Math.min(7.5, baseK * factor))
            }

            Behavior on x {
                enabled: Theme.animationsEnabled && !root._isEntering
                SpringAnimation {
                    spring: 10.00
                    damping: 0.65
                    mass: 1.00
                    epsilon: 1.00
                }
            }
            Behavior on y {
                enabled: Theme.animationsEnabled && !root._isEntering
                SpringAnimation {
                    spring: 10.00
                    damping: 0.65
                    mass: 1.00
                    epsilon: 1.00
                }
            }
            Behavior on width {
                enabled: Theme.animationsEnabled && !root._isEntering
                SpringAnimation {
                    spring: 10.00
                    damping: 0.65
                    mass: 1.00
                    epsilon: 1.00
                }
            }
            Behavior on height {
                enabled: Theme.animationsEnabled && !root._isEntering
                SpringAnimation {
                    spring: 10.00
                    damping: 0.65
                    mass: 1.00
                    epsilon: 1.00
                }
            }

            // ── Animación de expansión/colapso desde la base del icono ──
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
                origin.x: menu._anchorRelX
                origin.y: menu._anchorRelY
                xScale: root.initialGeometry ? 1.0 : (root._shown ? 1.0 : 0.15)
                yScale: root.initialGeometry ? 1.0 : (root._shown ? 1.0 : 0.08)

                Behavior on xScale {
                    enabled: Theme.animationsEnabled && !root.initialGeometry
                    SpringAnimation {
                        spring: 10.00
                        damping: 0.65
                        mass: 1.00
                        epsilon: 0.005
                    }
                }
                Behavior on yScale {
                    enabled: Theme.animationsEnabled && !root.initialGeometry
                    SpringAnimation {
                        spring: 10.00
                        damping: 0.65
                        mass: 1.00
                        epsilon: 0.005
                    }
                }
            }

            opacity: root._shown ? 1.0 : 0.0
            Behavior on opacity {
                enabled: Theme.animationsEnabled
                NumberAnimation {
                    duration: root._shown ? 130 : 90
                    easing.type: root._shown ? Easing.OutCubic : Easing.InCubic
                }
            }

            // Texto invisible para medir el más largo
            Text {
                id: longestTxt
                visible: false
                font { pixelSize: 13; family: Theme.fontFamily }
                text: {
                    var max = menu.pinLabel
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

                opacity: root._shown ? 1.0 : 0.0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled
                    NumberAnimation {
                        duration: root._shown ? 150 : 80
                        easing.type: root._shown ? Easing.OutCubic : Easing.InCubic
                    }
                }

                // ── Desktop actions ──────────────────────────────────────
                Repeater {
                    model: root.actions
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: menu.itemH
                        radius: 8
                        color: actHov.hovered
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            : "transparent"
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 100 } }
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
                    Layout.preferredHeight: menu.itemH
                    radius: 8
                    color: pinHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                         ColorAnimation { duration: 100 } }
                    HoverHandler { id: pinHov }
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        text: menu.pinLabel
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

                // ── Forzar cierre (junto al pin, solo si app abierta) ───────
                Rectangle {
                    visible: root.showForceClose
                    Layout.fillWidth: true
                    Layout.preferredHeight: menu.itemH
                    radius: 8
                    readonly property color _dangerColor: "#e05555"
                    color: killHov.hovered
                        ? Qt.rgba(_dangerColor.r, _dangerColor.g, _dangerColor.b, 0.22)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                         ColorAnimation { duration: 100 } }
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

                            // Construir lista de addresses para pasar a hyprctl
                            var addrs = []
                            for (var i = 0; i < tls.length; i++) {
                                var addr = (tls[i].address || "").trim()
                                if (!addr) continue
                                if (!addr.startsWith("0x") && !addr.startsWith("0X")) addr = "0x" + addr
                                addrs.push(addr)
                            }

                            if (addrs.length === 0) { root.close(); return }

                            // Obtener los PIDs desde hyprctl clients -j y matarlos con SIGKILL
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
                        Layout.preferredHeight: menu.itemH
                        radius: 8
                        color: winHov.hovered
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            : "transparent"
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 100 } }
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
                                // Normalizar address: asegurar formato 0x
                                addr = addr.trim()
                                if (!addr.startsWith("0x") && !addr.startsWith("0X")) addr = "0x" + addr
                                // Verificar que el toplevel aún existe antes de despachar
                                // (windowTitles es snapshot congelado del momento en que abrió el menú)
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
                    Layout.preferredHeight: menu.itemH
                    radius: 8
                    color: launchHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                         ColorAnimation { duration: 100 } }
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
    }
}
