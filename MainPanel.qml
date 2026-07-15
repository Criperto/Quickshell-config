// ─────────────────────────────────────────────────────────────────────────────
// MainPanel.qml  —  Barra de estado superior
// ─────────────────────────────────────────────────────────────────────────────

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "."
import "./Overview"

Variants {
    model: Quickshell.screens

Scope {
    id: screenScope
    required property ShellScreen modelData

    property bool _hovered: false
    readonly property bool _barShown: !BarStyleConfig.autoHide || _hovered || AppletManager.current !== "" || !_anyOverlap

    // Dos slots alternos: durante cambio de posición ambos coexisten — viejo sale
    // hacia su borde, nuevo entra desde el suyo, simultáneamente. Evita
    // anchor-swap en surface activo (corrompe input region en Hyprland).
    property bool _hadPositionChange: false
    property bool _aActive: true
    property bool _bActive: false

    Connections {
        target: BarStyleConfig
        function onBarPositionChanged() {
            screenScope._hadPositionChange = true
            // Activar slot entrante (el que no está activo)
            if (screenScope._aActive && !screenScope._bActive)       screenScope._bActive = true
            else if (!screenScope._aActive && screenScope._bActive)  screenScope._aActive = true
            // Tras un tick (nueva barra instanciada), disparar salida en la vieja
            Qt.callLater(() => {
                if (barLoaderA.item && barLoaderA.item._myPosition !== BarStyleConfig.barPosition)
                    barLoaderA.item.startExitAnimation()
                if (barLoaderB.item && barLoaderB.item._myPosition !== BarStyleConfig.barPosition)
                    barLoaderB.item.startExitAnimation()
            })
        }
    }

    Timer {
        id: autoHideTimer
        interval: 500
        repeat: false
        onTriggered: screenScope._hovered = false
    }

    // ── Fix exclusiveZone en reload ───────────────────────────────────────
    // Component.onCompleted dispara antes de que BarStyleConfig cargue su valor
    // del disco, por lo que no se puede leer autoHide ahí. En cambio, arrancamos
    // el timer automáticamente (running: true); 500ms después BarStyleConfig ya
    // cargó y si autoHide es true hacemos el ciclo false → true para forzar que
    // Hyprland reciba el commit correcto de exclusiveZone=0.
    Timer {
        id: autoHideReloadFixTimer
        interval: 500
        repeat: false
        running: true
        onTriggered: {
            if (BarStyleConfig.autoHide) {
                BarStyleConfig.autoHide = false
                autoHideReloadFixTimer2.start()
            }
        }
    }
    Timer {
        id: autoHideReloadFixTimer2
        interval: 50
        repeat: false
        onTriggered: BarStyleConfig.autoHide = true
    }

    // ── Overlap detection (mismo patrón que el Dock) ──────────────────────
    // Cuando autoHide=true, la barra se muestra si no hay ventanas que
    // solapen su área (igual que el dock). Se oculta solo cuando alguna
    // ventana tileada existe o una flotante intersecta la franja de la barra.

    readonly property var _monitor: {
        var mons = Hyprland.monitors?.values ?? []
        for (var i = 0; i < mons.length; i++)
            if (mons[i].name === modelData.name) return mons[i]
        return null
    }
    readonly property int _activeWsId: _monitor?.activeWorkspace?.id ?? -1

    // Toplevels del workspace activo de este monitor.
    readonly property var _currentWsToplevels: {
        var _trigger = Hyprland.toplevels?.count ?? 0
        var out = []
        var tls = Hyprland.toplevels?.values ?? []
        for (var i = 0; i < tls.length; i++) {
            if ((tls[i].workspace?.id ?? -2) === _activeWsId) out.push(tls[i])
        }
        return out
    }

    readonly property bool _hasFullscreenWindow: {
        for (var i = 0; i < _currentWsToplevels.length; i++) {
            var t = _currentWsToplevels[i]
            var c = t.lastIpcObject
            if (c && c.fullscreen !== 0) return true
        }
        return false
    }

    // Rect global de la barra para detección de overlap con flotantes.
    readonly property rect _barRect: {
        var monX = _monitor?.x ?? 0
        var monY = _monitor?.y ?? 0
        var barH = BarStyleConfig.barHeight
        if (BarStyleConfig.barPosition === "bottom")
            return Qt.rect(monX, monY + modelData.height - barH, modelData.width, barH)
        return Qt.rect(monX, monY, modelData.width, barH)
    }

    // true si alguna ventana solaparía la barra:
    //   • tileada en el workspace activo → overlap siempre
    //   • flotante cuyo rect intersecta _barRect → overlap
    readonly property bool _anyOverlap: {
        var _trigger = Hyprland.toplevels?.count ?? 0
        for (var i = 0; i < _currentWsToplevels.length; i++) {
            var t = _currentWsToplevels[i]
            var c = t.lastIpcObject
            if (!c) continue
            if (!c.floating) return true
            var at = c.at; var sz = c.size
            if (!at || !sz || at.length < 2 || sz.length < 2) continue
            var r = Qt.rect(at[0], at[1], sz[0], sz[1])
            if (r.x + r.width  > _barRect.x && r.x < _barRect.x + _barRect.width
             && r.y + r.height > _barRect.y && r.y < _barRect.y + _barRect.height)
                return true
        }
        return false
    }

    // Refresca toplevels cuando alguno cambia (valuesChanged = open/close).
    Connections {
        target: Hyprland.toplevels
        function onValuesChanged() {
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
        }
    }

    // Poll periódico para detectar movimientos de flotantes (no disparan
    // valuesChanged, igual que en el Dock).
    Timer {
        interval: 1000
        repeat: true
        running: BarStyleConfig.autoHide || BarStyleConfig.privacyDot
        onTriggered: {
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
        }
    }

    PanelWindow {
        screen: screenScope.modelData
        visible: BarStyleConfig.autoHide && !screenScope._barShown
        anchors.top:    BarStyleConfig.barPosition !== "bottom"
        anchors.bottom: BarStyleConfig.barPosition === "bottom"
        anchors.left:   true
        anchors.right:  true
        implicitHeight: 2
        color: "transparent"
        WlrLayershell.namespace: "status_bar_hover"
        WlrLayershell.exclusiveZone: 0
        HoverHandler {
            onHoveredChanged: {
                if (hovered) {
                    autoHideTimer.stop()
                    screenScope._hovered = true
                }
            }
        }
    }

    // ── VENTANA DEL PUNTO DE PRIVACIDAD (SISTEMA ASIMÉTRICO INMUNE A CLIPPING) ──
    PanelWindow {
        id: privacyDotWindow
        screen: screenScope.modelData

        visible: BarStyleConfig.privacyDot && (PrivacyState.iconCount > 0) && (!screenScope._barShown || screenScope._hasFullscreenWindow)

        anchors.right:  true
        anchors.top:    BarStyleConfig.barPosition !== "bottom"
        anchors.bottom: BarStyleConfig.barPosition === "bottom"

        property bool isExpanded: false

        property int physicalWidth: 16
        property int physicalHeight: 16

        implicitWidth:  physicalWidth
        implicitHeight: physicalHeight

        color: "transparent"
        WlrLayershell.namespace: "privacy_dot"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.margins.right:  4
        WlrLayershell.margins.top:    BarStyleConfig.barPosition !== "bottom" ? 4 : 0
        WlrLayershell.margins.bottom: BarStyleConfig.barPosition === "bottom" ? 4 : 0

        mask: Region {}

        readonly property int targetVisualWidth: isExpanded ? (4 + PrivacyState.iconCount * 24) : 8
        readonly property int targetVisualHeight: isExpanded ? 20 : 8

        property int pendingPhysicalWidth: 16
        property int pendingPhysicalHeight: 16

        function updatePhysicalDimensions() {
            var nextWidth = targetVisualWidth + 8
            var nextHeight = targetVisualHeight + 4

            if (nextWidth > physicalWidth) {
                physicalWidth = nextWidth
                widthShrinkTimer.stop()
            } else if (nextWidth < physicalWidth) {
                pendingPhysicalWidth = nextWidth
                widthShrinkTimer.restart()
            }

            if (nextHeight > physicalHeight) {
                physicalHeight = nextHeight
                heightShrinkTimer.stop()
            } else if (nextHeight < physicalHeight) {
                pendingPhysicalHeight = nextHeight
                heightShrinkTimer.restart()
            }
        }

        onTargetVisualWidthChanged:  updatePhysicalDimensions()
        onTargetVisualHeightChanged: updatePhysicalDimensions()

        Timer {
            id: widthShrinkTimer
            interval: 300
            repeat: false
            onTriggered: privacyDotWindow.physicalWidth = privacyDotWindow.pendingPhysicalWidth
        }

        Timer {
            id: heightShrinkTimer
            interval: 300
            repeat: false
            onTriggered: privacyDotWindow.physicalHeight = privacyDotWindow.pendingPhysicalHeight
        }

        readonly property string activeSensorsKey: [
            PrivacyState.cameraActive,
            PrivacyState.micActive,
            PrivacyState.castActive,
            PrivacyState.sshActive
        ].join("-")

        onActiveSensorsKeyChanged: {
            if (BarStyleConfig.privacyDotAnimation && PrivacyState.iconCount > 0) {
                privacyDotWindow.isExpanded = true
                expansionTimer.restart()
            }
        }

        Timer {
            id: expansionTimer
            interval: 4000
            repeat: false
            onTriggered: privacyDotWindow.isExpanded = false
        }

        ClippingRectangle {
            id: morphingDot

            anchors.right:          parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin:    4

            width:  privacyDotWindow.targetVisualWidth
            height: privacyDotWindow.targetVisualHeight
            radius: privacyDotWindow.isExpanded ? 10 : 4

            color: PrivacyState.sshActive ? '#FF8C00' : '#3DDC84'

            Behavior on width  { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
            Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
            Behavior on radius { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
            Behavior on color  { ColorAnimation  { duration: 200 } }

            Row {
                id: iconRow
                anchors.centerIn: parent
                spacing:          5

                opacity: privacyDotWindow.isExpanded ? 1.0 : 0.0
                scale:   privacyDotWindow.isExpanded ? 1.0 : 0.4

                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on scale   { NumberAnimation { duration: 250; easing.type: Easing.OutBack } }

                Image {
                    visible:    PrivacyState.cameraActive
                    width:      13; height: 13
                    source:     Theme.iconsPath + "camera.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: "#000000"
                    }
                }

                Image {
                    visible:    PrivacyState.micActive
                    width:      13; height: 13
                    source:     Theme.iconsPath + "microphone.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: "#000000"
                    }
                }

                Image {
                    visible:    PrivacyState.castActive
                    width:      13; height: 13
                    source:     Theme.iconsPath + "cast.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: "#000000"
                    }
                }

                Image {
                    visible:    PrivacyState.sshActive
                    width:      13; height: 13
                    source:     Theme.iconsPath + "terminal.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: "#000000"
                    }
                }
            }
        }
    }

Component {
    id: mainBarComponent

PanelWindow {
    id: mainBar
    property ShellScreen modelData: screenScope.modelData
    screen: modelData
    visible: true

    // Snapshot de posición al instanciar — nunca cambia. Permite que vieja y nueva
    // barra coexistan ancladas a bordes opuestos durante la transición.
    property string _myPosition: "top"
    property bool   _exiting:    false

    anchors.top:    _myPosition !== "bottom"
    anchors.bottom: _myPosition === "bottom"
    anchors.left:   true
    anchors.right:  true
    implicitHeight: BarStyleConfig.barStyle === "bar-curved" ? BarStyleConfig.barHeight + barCurveR : BarStyleConfig.barHeight
    WlrLayershell.namespace: "status_bar"
    WlrLayershell.exclusiveZone: BarStyleConfig.barHeight  // valor inicial; gestionado imperativamente en onCompleted + Connections
    WlrLayershell.margins.top:    _myPosition !== "bottom" ? (_slideMargin + _posOffset) : 0
    WlrLayershell.margins.bottom: _myPosition === "bottom" ? (_slideMargin + _posOffset) : 0

    property int _slideMargin: BarStyleConfig.autoHide && !screenScope._barShown ? -implicitHeight : 0
    Behavior on _slideMargin {
        enabled: !GamemodeService.gamemodeActive
        
        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
    }

    property real _posOffset: 0

    function startExitAnimation() {
        _exiting = true
        exitPosAnim.start()
    }

    NumberAnimation {
        id: exitPosAnim
        target: mainBar; property: "_posOffset"
        to: -mainBar.implicitHeight
        duration: 260; easing.type: Easing.InCubic
        onFinished: {
            if (mainBar === barLoaderA.item) screenScope._aActive = false
            else                             screenScope._bActive = false
        }
    }
    NumberAnimation {
        id: entryPosAnim
        target: mainBar; property: "_posOffset"
        to: 0
        duration: 260; easing.type: Easing.OutCubic
    }

    // Actualiza exclusiveZone de forma imperativa (evita race-condition al recargar).
    function _applyExclusiveZone() {
        WlrLayershell.exclusiveZone = (BarStyleConfig.autoHide || _exiting) ? 0 : BarStyleConfig.barHeight
    }

    on_ExitingChanged: _applyExclusiveZone()

    Connections {
        target: BarStyleConfig
        function onAutoHideChanged()  { mainBar._applyExclusiveZone() }
        function onBarHeightChanged() { mainBar._applyExclusiveZone() }
    }

    Component.onCompleted: {
        _myPosition = BarStyleConfig.barPosition  // snapshot — rompe el binding
        _applyExclusiveZone()                     // set correcto desde el inicio
        if (screenScope._hadPositionChange) {
            _posOffset = -implicitHeight
            Qt.callLater(() => entryPosAnim.start())
        }
        // Log de debug BT removido (ruido por monitor en cada reload).
    }

    readonly property int barCurveR: 22
    property bool singleBar: BarStyleConfig.barStyle !== "pills"

    property color computedBgColor: Qt.hsva(Theme.surface.hsvHue,
                                            Math.min(1, Theme.surface.hsvSaturation),
                                            Math.min(1, Theme.surface.hsvValue + 0.1),
                                            BarStyleConfig.effectiveBgOpacity)
    property color transparentBgColor: Qt.hsva(
        Theme.surface.hsvHue,
        Math.min(1.0, Theme.surface.hsvSaturation),
        Math.min(1.0, Theme.surface.hsvValue + 0.1),
        0.0
    )

    color: BarStyleConfig.barStyle === "bar-curved"
        ? "transparent"
        : (singleBar ? computedBgColor : transparentBgColor)

    Behavior on color {
        enabled: !GamemodeService.gamemodeActive
         ColorAnimation { duration: 200; easing.type: Easing.InOutQuad } }

    HoverHandler {
        onHoveredChanged: {
            if (hovered) {
                autoHideTimer.stop()
                screenScope._hovered = true
            } else {
                autoHideTimer.restart()
            }
        }
    }

    SystemClock { id: clock; precision: SystemClock.Seconds }

    readonly property var _btAdapter: Bluetooth.defaultAdapter
    readonly property bool _btAvailable: Bluetooth.defaultAdapter != null

    readonly property bool _btEnabled: _btAdapter?.enabled ?? false

    function networkIconSource() {
        if (WifiState.ethernetConnected)    return Theme.iconsPath + "ethernet.svg"
        if (!WifiState.isConnected)         return Theme.iconsPath + "wifi-off.svg"
        if (WifiState.signalLevel === 1)    return Theme.iconsPath + "wifi-1.svg"
        if (WifiState.signalLevel === 2)    return Theme.iconsPath + "wifi-2.svg"
        return Theme.iconsPath + "wifi-3.svg"
    }

    function bluetoothIconSource() {
        if (!_btAvailable || !_btEnabled)
            return Theme.iconsPath + "bluetooth-off.svg"
        var devs = _btAdapter?.devices
        if (devs && devs.values) {
            var arr = devs.values
            for (var i = 0; i < arr.length; i++) {
                if (arr[i] && arr[i].connected)
                    return Theme.iconsPath + "bluetooth-connected.svg"
            }
        }
        return Theme.iconsPath + "bluetooth.svg"
    }

    function volumeIconSource() {
        var sink = Pipewire.defaultAudioSink
        if (!sink || !sink.audio) return Theme.iconsPath + "audio-volume-high.svg"
        var v = sink.audio.volume
        if (v <= 0.0)  return Theme.iconsPath + "audio-volume-low.svg"
        if (v <= 0.33) return Theme.iconsPath + "audio-volume-low.svg"
        if (v <= 0.66) return Theme.iconsPath + "audio-volume-medium.svg"
        return Theme.iconsPath + "audio-volume-high.svg"
    }

    function notifIconSource() {
        if (NotificationStore.doNotDisturb)
            return Theme.iconsPath + "notifications-off.svg"
        if (NotificationStore.unreadCount > 0)
            return Theme.iconsPath + "notifications-unread.svg"
        return Theme.iconsPath + "notifications.svg"
    }


    //abrir el general-menu
    Process {
        id: openGeneralMenu
        command: ["bash", Theme.homeDir + "/.config/quickshell/scripts/general-menu.sh"]
        running: false
    }

    // IPC para click derecho en iconos de la barra
    Process {
        id: rightClickIpcProc
        running: false
    }

    // ─────────────────────────────────────────────────────────────────────────
    // REPRODUCTOR DE MEDIOS — referencia al player activo
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: mediaRef
        visible: false

        property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)

        readonly property bool hasCover: player !== null && (player.trackArtUrl || "") !== ""
    }

    // ── EXTRACTOR DE COLOR + PRELOAD DE LETRAS ───────────────────────────────
    // Lógica vive en MediaColorSource.qml. Loader gateado a la pantalla primaria
    // pa que solo se cargue una vez, no por cada monitor (Variants).
    // Tiene que vivir adentro del PanelWindow (no en ShellRoot) pa que el Canvas
    // tenga scene graph y pueda pintar.
    Loader {
        active: modelData === Quickshell.screens[0]
        sourceComponent: MediaColorSource {}
    }

    // (Auto-DND movido a NotificationStore — singleton, corre una sola vez)

    // ── FONDO CURVO (solo en modo bar-curved) ────────────────────────────
    // Canvas pinta la barra principal + dos pies de cuarto de círculo en
    // las esquinas inferiores, creando el efecto de curvas internas.
    Canvas {
        id: curvedBgCanvas
        anchors.fill: parent
        visible: BarStyleConfig.barStyle === "bar-curved"
        z: -1

        readonly property color bgColor: mainBar.computedBgColor

        onBgColorChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged:   requestPaint()

        onPaint: {
            var ctx = getContext("2d")
            var bH  = BarStyleConfig.barHeight
            var r   = mainBar.barCurveR
            var atBottom = BarStyleConfig.barPosition === "bottom"

            ctx.clearRect(0, 0, width, height)
            ctx.fillStyle = Qt.rgba(bgColor.r, bgColor.g, bgColor.b, bgColor.a)

            if (!atBottom) {
                // Barra en TOP: barra principal en los primeros 30px,
                // pies de cuarto de círculo en esquinas inferiores.
                ctx.fillRect(0, 0, width, bH)

                // Pie izquierdo: arco cóncavo CCW 270°→180°
                ctx.beginPath()
                ctx.moveTo(0, bH)
                ctx.lineTo(r, bH)
                ctx.arc(r, bH + r, r, Math.PI * 1.5, Math.PI, true)
                ctx.lineTo(0, bH)
                ctx.closePath()
                ctx.fill()

                // Pie derecho: arco cóncavo CCW 0°→270°
                ctx.beginPath()
                ctx.moveTo(width - r, bH)
                ctx.lineTo(width, bH)
                ctx.lineTo(width, bH + r)
                ctx.arc(width - r, bH + r, r, 0, Math.PI * 1.5, true)
                ctx.closePath()
                ctx.fill()
            } else {
                // Barra en BOTTOM: barra principal en los últimos 30px,
                // pies de cuarto de círculo en esquinas superiores.
                var bY = height - bH
                ctx.fillRect(0, bY, width, bH)

                // Oreja izquierda: arco cóncavo CW 90°→0° (esquina superior-izquierda)
                ctx.beginPath()
                ctx.moveTo(0, bY)
                ctx.lineTo(0, bY - r)
                ctx.arc(r, bY - r, r, Math.PI, Math.PI * 0.5, true)
                ctx.lineTo(r, bY)
                ctx.closePath()
                ctx.fill()

                // Oreja derecha: arco cóncavo CW 90°→180° (esquina superior-derecha)
                ctx.beginPath()
                ctx.moveTo(width, bY)
                ctx.lineTo(width - r, bY)
                ctx.arc(width - r, bY - r, r, Math.PI * 0.5, 0, true)
                ctx.lineTo(width, bY - r)
                ctx.closePath()
                ctx.fill()
            }
        }
    }

    // ── ZONA IZQUIERDA — PÍLDORA DE MEDIOS ───────────────────────────────────
    Item {
        anchors.left: parent.left
        anchors.right: leftContainer.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: 0
        anchors.rightMargin: -5
        clip: true

        Rectangle {
            anchors.fill: parent
            anchors.topMargin:    BarStyleConfig.barPosition === "bottom" ? 0 : -(BarStyleConfig.barHeight / 2)
            anchors.bottomMargin: BarStyleConfig.barPosition === "bottom" ? -(BarStyleConfig.barHeight / 2) : 0
            anchors.leftMargin: -15
            radius: BarStyleConfig.barHeight / 2
            color: mainBar.singleBar ? mainBar.transparentBgColor : mainBar.computedBgColor
            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 200; easing.type: Easing.InOutQuad } }
        }
    }

    Row {
        id: leftContainer
        anchors.left:                 parent.left
        anchors.verticalCenter:       parent.verticalCenter
        anchors.verticalCenterOffset: BarStyleConfig.barStyle === "bar-curved"
            ? (BarStyleConfig.barPosition === "bottom" ? (mainBar.barCurveR / 2) : -(mainBar.barCurveR / 2))
            : 0
        anchors.leftMargin:           10
        spacing:                      3

        // BOTON DE WLOGOUT
        Rectangle {
            id: wlogoutBtn
            width:  20
            height: 30
            color:  "transparent"
            anchors.verticalCenter: parent.verticalCenter

            Component.onCompleted: AppletManager.registerAnchor("wlogout", wlogoutBtn, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("wlogout", wlogoutBtn)

            Image {
                width:      15
                height:     15
                anchors.centerIn: parent
                source:     Theme.iconsPath + "apps.svg"
                sourceSize: Qt.size(15, 15)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                onClicked: openGeneralMenu.running = true
            }
        }

        // ── PÍLDORA REPRODUCTORA ──────────────────────────────────────────────
        // Ancho animado: 0 (oculta) ↔ 150 (visible).
        // Fondo: portada borrosa (blur) + overlay semitransparente.
        // ─────────────────────────────────────────────────────────────────────
        Item {
            anchors.verticalCenter: parent.verticalCenter

            readonly property int pillTargetWidth: 150

            width:  mediaRef.player !== null ? pillTargetWidth : 0
            height: 20
            clip:   true

            Behavior on width {
                enabled: !GamemodeService.gamemodeActive
                
                NumberAnimation { duration: 220; easing.type: Easing.InOutQuad }
            }

            // ── ClippingRectangle: clip correcto con radius ───────────────────
            ClippingRectangle {
                id: mediaPill
                anchors.fill: parent
                radius:       10
                color:        "transparent"

                Component.onCompleted: AppletManager.registerAnchor("mediaplayer", mediaPill, modelData)
                Component.onDestruction: AppletManager.unregisterAnchor("mediaplayer", mediaPill)

                // Color adaptivo: WCAG luminance + umbral 0.179 (ver MediaColors.qml)
                readonly property color adaptiveText: mediaRef.hasCover
                    ? MediaColors.adaptiveOnAccent
                    : MediaColors.textOn(Theme.surface)

                // ── Fondo: portada ────────────────────────────────────────────
                Image {
                    id: pillCoverImg
                    anchors.fill:  parent
                    source:        mediaRef.hasCover ? (mediaRef.player.trackArtUrl || "") : ""
                    fillMode:      Image.PreserveAspectCrop
                    smooth:        true
                    asynchronous:  true
                    visible:       mediaRef.hasCover
                }

                // Fallback: color muted cuando no hay portada
                Rectangle {
                    anchors.fill: parent
                    color:        Qt.hsva(
                                        Theme.surface.hsvHue,
                                        Math.min(1.0, Theme.surface.hsvSaturation),
                                        Math.min(1.0, Theme.surface.hsvValue + 0.2),
                                        BarStyleConfig.effectiveAppletOpacity
                                    )
                    visible:      !mediaRef.hasCover
                }

                // Dim overlay: baja brillo cuando texto adaptativo cae en negro (portada clara)
                Rectangle {

                    anchors.fill: parent
                    color: "#000000"
                    visible: mediaRef.hasCover
                    opacity: (MediaColors.adaptiveOnAccent.r
                            + MediaColors.adaptiveOnAccent.g
                            + MediaColors.adaptiveOnAccent.b) < 1.5 ? 0.35 : 0
                    Behavior on opacity {
                        enabled: !GamemodeService.gamemodeActive
                         NumberAnimation { duration: 200 } }


                }

                // Viñeta de color (igual que en el applet) — oscurece bordes con el accentColor
                Item {
                    anchors.fill: parent
                    visible: mediaRef.hasCover

                    Rectangle {
                        anchors { top: parent.top; left: parent.left; right: parent.right }
                        height: parent.height * 0.65
                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop { position: 0.0; color: Qt.rgba(MediaColors.accentColor.r * 0.60, MediaColors.accentColor.g * 0.60, MediaColors.accentColor.b * 0.60, 0.90) }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }
                    Rectangle {
                        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
                        height: parent.height * 0.605
                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: Qt.rgba(MediaColors.accentColor.r * 0.60, MediaColors.accentColor.g * 0.60, MediaColors.accentColor.b * 0.60, 0.90) }
                        }
                    }
                    Rectangle {
                        anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
                        width: parent.width * 0.30
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: Qt.rgba(MediaColors.accentColor.r * 0.60, MediaColors.accentColor.g * 0.60, MediaColors.accentColor.b * 0.60, 0.72) }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }
                    Rectangle {
                        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                        width: parent.width * 0.30
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: Qt.rgba(MediaColors.accentColor.r * 0.60, MediaColors.accentColor.g * 0.60, MediaColors.accentColor.b * 0.60, 0.72) }
                        }
                    }
                }

                // ── Texto: "Título — Artista" con marquee ─────────────────────
                Item {
                    id: pillTextClip
                    anchors {
                        left:           parent.left
                        right:          parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin:     9
                        rightMargin:    9
                    }
                    height: pillTextA.implicitHeight
                    clip:   true

                    readonly property bool overflows: pillTextA.implicitWidth > pillTextClip.width
                    readonly property real gap:    32
                    readonly property real stride: pillTextA.implicitWidth + gap
                    property real offset: 0

                    SequentialAnimation on offset {
                        running: pillTextClip.overflows
                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                        PauseAnimation { duration: 1500 }
                        NumberAnimation {
                            from: 0; to: -pillTextClip.stride
                            duration: pillTextClip.stride * 12
                            easing.type: Easing.Linear
                        }
                    }

                    // Texto A (primario)
                    Text {
                        id: pillTextA
                        x: pillTextClip.offset
                        text: {
                            var t = mediaRef.player ? (mediaRef.player.trackTitle  || "") : ""
                            var a = mediaRef.player ? (mediaRef.player.trackArtist || "") : ""
                            if (t && a) return t + ": " + a
                            return t || a
                        }
                        color: Theme.text
                        font  { pixelSize: 11; family: Theme.fontFamilyRounded }
                        onTextChanged: pillTextClip.offset = 0
                    }

                    // Texto B (copia para el loop sin corte)
                    Text {
                        x:       pillTextClip.offset + pillTextClip.stride
                        visible: pillTextClip.overflows
                        text:    pillTextA.text
                        color:   pillTextA.color
                        font:    pillTextA.font
                    }
                }

                // Click → abrir/cerrar popup del reproductor
                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: {
                        var p = mediaPill.mapToItem(null, mediaPill.width/2, 0)
                        AppletManager.toggle("mediaplayer", p.x, modelData)
                    }
                }
            }
        }
    }

    // ── ZONA DERECHA ──────────────────────────────────────────────────────────
    Item {
        anchors.left: rightContainer.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: -5
        anchors.rightMargin: 0
        clip: true

        Rectangle {
            anchors.fill: parent
            anchors.topMargin:    BarStyleConfig.barPosition === "bottom" ? 0 : -(BarStyleConfig.barHeight / 2)
            anchors.bottomMargin: BarStyleConfig.barPosition === "bottom" ? -(BarStyleConfig.barHeight / 2) : 0
            anchors.rightMargin: -15
            radius: BarStyleConfig.barHeight / 2
            color: mainBar.singleBar ? mainBar.transparentBgColor : mainBar.computedBgColor
            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 200; easing.type: Easing.InOutQuad } }
        }
    }

    Row {
        id: rightContainer
        anchors.right:                parent.right
        anchors.verticalCenter:       parent.verticalCenter
        anchors.verticalCenterOffset: BarStyleConfig.barStyle === "bar-curved"
            ? (BarStyleConfig.barPosition === "bottom" ? (mainBar.barCurveR / 2) : -(mainBar.barCurveR / 2))
            : 0
        anchors.rightMargin:          10
        spacing:                      3



        // ── PÍLDORA DE GRABACIÓN ──────────────────────────────────────────────
        // Solo visible mientras el script de grabación corre.
        // Fondo rojo, texto oscuro, punto parpadeante + tiempo (m:s o h:m:s).
        // ─────────────────────────────────────────────────────────────────────
        ClippingRectangle {
            id:                     recordingPill
            anchors.verticalCenter: parent.verticalCenter
            height:                 20
            radius:                 10

            Component.onCompleted: AppletManager.registerAnchor("recording", recordingPill, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("recording", recordingPill)

            color: RecordingState.paused
                ? Qt.rgba(1.0, 0.75, 0.10, 1.0)
                : Qt.rgba(0.92, 0.15, 0.15, 1.0)
            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 200 } }

            // dot(8) + spacing(6) + text + padding lateral(9*2)
            readonly property int targetW: RecordingState.recording
                ? Math.ceil(recText.implicitWidth + 8 + 6 + 18)
                : 0

            width: targetW
            Behavior on width {
                enabled: !GamemodeService.gamemodeActive
                
                NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
            }

            opacity: RecordingState.recording ? 1 : 0
            Behavior on opacity {
                enabled: !GamemodeService.gamemodeActive
                
                NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
            }

            Row {
                anchors.centerIn: parent
                spacing:          6

                Rectangle {
                    id:     recPillDot
                    width:  8; height: 8; radius: 4
                    color:  "#000000"
                    anchors.verticalCenter: parent.verticalCenter

                    SequentialAnimation on opacity {
                        running: RecordingState.recording && !RecordingState.paused
                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                        NumberAnimation { to: 0.25; duration: 500 }
                        NumberAnimation { to: 1.00; duration: 500 }
                        onStopped: recPillDot.opacity = 1.0
                    }
                }

                Text {
                    id: recText
                    anchors.verticalCenter: parent.verticalCenter
                    text:  RecordingState.elapsedFormatted
                    color: "#000000"
                    font { family: Theme.fontFamilyRounded; pixelSize: 11; bold: true }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        ConfigAppState.select("recording")
                    }
                }
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        var p = recordingPill.mapToItem(null, recordingPill.width/2, 0)
                        AppletManager.toggle("recording", p.x, modelData)
                    }
                }
            }
        }

        // Separador tras la píldora (solo cuando visible)
        Item {
            width:  RecordingState.recording ? 4 : 0
            height: 1
            Behavior on width {
                enabled: !GamemodeService.gamemodeActive
                 NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
        }

        // ── ÍCONO SYSTEM TRAY (flecha abajo) ──────────────────────────────────
        Rectangle {
            id:     trayBtn
            width:  20
            height: 30
            color:  "transparent"
            anchors.verticalCenter: parent.verticalCenter

            Component.onDestruction: AppletManager.unregisterAnchor("tray", trayBtn)

            property real arrowAngle: 0

            property bool trayOpen: AppletManager.isOpen("tray")
            property bool _ready:   false
            Component.onCompleted: {
                AppletManager.registerAnchor("tray", trayBtn, modelData)
                _ready = true
            }

            onTrayOpenChanged: {
                if (!_ready) return
                if (trayOpen) {
                    closeAnim.stop()
                    arrowAngle = 0
                    openAnim.start()
                } else {
                    openAnim.stop()
                    arrowAngle = 180
                    closeAnim.start()
                }
            }

            NumberAnimation {
                id:          openAnim
                target:      trayBtn
                property:    "arrowAngle"
                from:        0
                to:          180
                duration:    220
                easing.type: Easing.InOutQuad
            }

            NumberAnimation {
                id:          closeAnim
                target:      trayBtn
                property:    "arrowAngle"
                from:        180
                to:          360
                duration:    220
                easing.type: Easing.InOutQuad
                onFinished:  trayBtn.arrowAngle = 0
            }

            Image {
                width:            18
                height:           18
                anchors.centerIn: parent
                source:           Theme.iconsPath + "chevron-down.svg"
                sourceSize:       Qt.size(14, 14)
                rotation:         trayBtn.arrowAngle

                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                onClicked: {
                    var p = trayBtn.mapToItem(null, trayBtn.width/2, 0)
                    AppletManager.toggle("tray", p.x, modelData)
                }
            }
        }

        // ── ÍCONO SCREEN-RECORD (visible cuando NO hay grabación) ─────────────
        Rectangle {
            id: screenRecordBtn
            visible: !RecordingState.recording
            width:   20
            height:  30
            color:   "transparent"
            anchors.verticalCenter: parent.verticalCenter

            Component.onCompleted: AppletManager.registerAnchor("recording", screenRecordBtn, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("recording", screenRecordBtn)

            Image {
                width:      15
                height:     15
                anchors.centerIn: parent
                source:     Theme.iconsPath + "screen-record.svg"
                sourceSize: Qt.size(15, 15)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        ConfigAppState.select("recording")
                    }
                }
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        var p = parent.mapToItem(null, parent.width/2, 0)
                        AppletManager.toggle("recording", p.x, modelData)
                    }
                }
            }
        }

        // ── ÍCONO NOTIFICACIONES ──────────────────────────────────────────────
        Rectangle {
            id:     notifBtn
            width:  20
            height: 30
            color:  "transparent"
            anchors.verticalCenter: parent.verticalCenter

            Component.onCompleted: AppletManager.registerAnchor("notifications", notifBtn, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("notifications", notifBtn)

            property color iconColor: {
                if (NotificationStore.doNotDisturb) return Theme.muted
                if (NotificationStore.unreadCount > 0) return Theme.accent
                return Theme.text
            }
            Behavior on iconColor {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 120 } }

            Image {
                id:               notifIcon
                width:            15
                height:           15
                anchors.centerIn: parent
                source:           mainBar.notifIconSource()
                sourceSize:       Qt.size(15, 15)

                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: notifBtn.iconColor
                }

                property real _prevUnread: 0
                Connections {
                    target: NotificationStore
                    function onUnreadCountChanged() {
                        if (NotificationStore.unreadCount > notifIcon._prevUnread
                            && !NotificationStore.doNotDisturb) {
                            notifPop.restart()
                        }
                        notifIcon._prevUnread = NotificationStore.unreadCount
                    }
                }
                SequentialAnimation {
                    id: notifPop
                    NumberAnimation { target: notifIcon; property: "scale"; to: 1.35; duration: 100; easing.type: Easing.OutQuad }
                    NumberAnimation { target: notifIcon; property: "scale"; to: 1.0;  duration: 160; easing.type: Easing.InOutQuad }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        ConfigAppState.select("notifosd")
                    }
                }
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        var p = parent.mapToItem(null, parent.width/2, 0)
                        AppletManager.toggle("notifications", p.x, modelData)
                        if (AppletManager.isOpen("notifications"))
                            NotificationStore.markAllRead()
                    }
                }
            }
        }

        // ── ÍCONO VOLUMEN ─────────────────────────────────────────────────────
        Rectangle {
            id: volumeBtn
            width:  20
            height: 30
            color:  "transparent"
            anchors.verticalCenter: parent.verticalCenter

            Component.onCompleted: AppletManager.registerAnchor("volume", volumeBtn, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("volume", volumeBtn)

            PwObjectTracker { objects: [ Pipewire.defaultAudioSink ] }

            Image {
                width:      15
                height:     15
                anchors.centerIn: parent
                source:     mainBar.volumeIconSource()
                sourceSize: Qt.size(15, 15)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        if (!AudioConfig.useConfigAppForMixer) {
                            AppletManager.triggerByName("volume")
                        } else {
                            ConfigAppState.select("audio")
                        }
                    }
                }
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        var p = parent.mapToItem(null, parent.width/2, 0)
                        AppletManager.toggle("volume", p.x, modelData)
                    }
                }
                onWheel: (wheel) => {
                    var sink = Pipewire.defaultAudioSink
                    if (sink && sink.audio) {
                        var delta = wheel.angleDelta.y / 120
                        sink.audio.volume = Math.max(0.0, Math.min(1.0,
                            sink.audio.volume + delta * 0.01))
                    }
                }
            }
        }

        // ── ÍCONO BLUETOOTH ───────────────────────────────────────────────────
        Rectangle {
            id: bluetoothBtn
            visible: mainBar._btAvailable
            width:  20
            height: 30
            color:  "transparent"
            anchors.verticalCenter: parent.verticalCenter

            Component.onCompleted: AppletManager.registerAnchor("bluetooth", bluetoothBtn, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("bluetooth", bluetoothBtn)

            Image {
                width:      15
                height:     15
                anchors.centerIn: parent
                source:     mainBar.bluetoothIconSource()
                sourceSize: Qt.size(15, 15)
                opacity:    mainBar._btEnabled ? 1.0 : 0.45
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        ConfigAppState.select("bluetooth")
                    }
                }
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        var p = parent.mapToItem(null, parent.width/2, 0)
                        AppletManager.toggle("bluetooth", p.x, modelData)
                    }
                }
            }
        }

        // ── ÍCONO DE RED ──────────────────────────────────────────────────────
        Rectangle {
            id: networkBtn
            visible: WifiState.wifiAvailable || WifiState.ethernetConnected
            width:  20
            height: 30
            color:  "transparent"
            anchors.verticalCenter: parent.verticalCenter

            Component.onCompleted: AppletManager.registerAnchor("wifi", networkBtn, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("wifi", networkBtn)

            Image {
                width:      15
                height:     15
                anchors.centerIn: parent
                source:     mainBar.networkIconSource()
                sourceSize: Qt.size(15, 15)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        ConfigAppState.select("wifi")
                    }
                }
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        var p = parent.mapToItem(null, parent.width/2, 0)
                        AppletManager.toggle("wifi", p.x, modelData)
                    }
                }
            }
        }



        // ── BATERÍA ───────────────────────────────────────────────────────────
        ClippingRectangle {
            id: batteryBtn
            visible:                BatteryState.hasBattery
            anchors.verticalCenter: parent.verticalCenter
            width:                  26
            height:                 16
            radius:                 8

            Component.onCompleted: AppletManager.registerAnchor("battery", batteryBtn, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("battery", batteryBtn)

            // Fondo: parte sin cargar
            Rectangle {
                anchors.fill: parent
                color: BatteryState.state === 1
                    ? Qt.hsva(Theme.color1.hsvHue,  Theme.color1.hsvSaturation,  Theme.color1.hsvValue  * 0.50, 1)
                    : Qt.hsva(Theme.color15.hsvHue, Theme.color15.hsvSaturation, Theme.color15.hsvValue * 0.40, 1)
                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 400 } }
            }

            // Relleno izquierda → derecha según porcentaje
            Rectangle {
                width:        Math.max(0, Math.min(parent.width, parent.width * (BatteryState.percentage / 100)))
                height:       parent.height
                anchors.left: parent.left
                color: BatteryState.state === 1 ? Theme.color1 : Theme.color15
                Behavior on width {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 400 } }
            }

            // Número centrado — contraste por píxel
            // Dos copias idénticas del texto, cada una recortada a su zona:
            //   · izquierda (sobre el relleno) → color que contraste con fillColor
            //   · derecha   (sobre el vacío)   → color que contraste con bgColor
            // Así cada carácter (o mitad de carácter) tiene el color correcto
            // sin importar dónde cae la frontera del relleno.
            Item {
                anchors.fill: parent

                // Ancho animado del relleno, sincronizado con el Rectangle de relleno
                property real fillW: Math.max(0, Math.min(parent.width,
                                        parent.width * (BatteryState.percentage / 100)))
                Behavior on fillW {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }

                // Colores de fondo en cada zona
                property color fillColor:  BatteryState.state === 1 ? Theme.color1 : Theme.color15
                property color emptyColor: Qt.hsva(fillColor.hsvHue, fillColor.hsvSaturation,
                                               fillColor.hsvValue * (BatteryState.state === 1 ? 0.50 : 0.40), 1)

                // Color de texto que contraste con cada zona (luminancia ITU-R BT.601)
                property color colorOnFill:  (0.299*fillColor.r  + 0.587*fillColor.g  + 0.114*fillColor.b)  > 0.5
                                             ? "#111111" : "#ffffff"
                property color colorOnEmpty: (0.299*emptyColor.r + 0.587*emptyColor.g + 0.114*emptyColor.b) > 0.5
                                             ? "#111111" : "#ffffff"

                // — Zona izquierda: sobre el relleno —
                Item {
                    clip:   true
                    x:      0
                    width:  parent.fillW
                    height: parent.height

                    Text {
                        // Posicionado como si estuviera centrado en el padre completo
                        x:                    (parent.parent.width - implicitWidth) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(BatteryState.percentage)
                        color: parent.parent.colorOnFill
                        font { pixelSize: 11; bold: true; family: Theme.fontFamilyRounded }
                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 400 } }
                    }
                }

                // — Zona derecha: sobre el vacío —
                Item {
                    clip:   true
                    x:      parent.fillW
                    width:  parent.width - parent.fillW
                    height: parent.height

                    Text {
                        // Mismo centro absoluto; se descuenta el offset de este Item
                        x:                    (parent.parent.width - implicitWidth) / 2 - parent.x
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(BatteryState.percentage)
                        color: parent.parent.colorOnEmpty
                        font { pixelSize: 11; bold: true; family: Theme.fontFamilyRounded }
                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 400 } }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                onClicked: {
                    var p = parent.mapToItem(null, parent.width/2, 0)
                    AppletManager.toggle("battery", p.x, modelData)
                }
            }
        }

        // ── RELOJ ─────────────────────────────────────────────────────────────
        Text {
            id: clockBtn
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: 7
            text:  Qt.formatDateTime(clock.date, "hh:mm")
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 16; bold: true }

            Component.onCompleted: AppletManager.registerAnchor("calendar", clockBtn, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("calendar", clockBtn)

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        ConfigAppState.select("datetime")
                    }
                }
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        var p = parent.mapToItem(null, parent.width/2, 0)
                        AppletManager.toggle("calendar", p.x, modelData)
                    }
                }
            }
        }



        // ── PÍLDORA DE PRIVACIDAD ─────────────────────────────────────────────
        Item {
            width: PrivacyState.iconCount > 0 ? 7 : 0
            height: 1
            Behavior on width {
                enabled: !GamemodeService.gamemodeActive
                
                NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
            }
        }

        // ── ClippingRectangle: clip correcto con radius ───────────────────────
        ClippingRectangle {
            id:                     privacyPill
            anchors.verticalCenter: parent.verticalCenter
            height:                 20
            radius:                 10

            Component.onCompleted: AppletManager.registerAnchor("privacy", privacyPill, modelData)
            Component.onDestruction: AppletManager.unregisterAnchor("privacy", privacyPill)

            width: PrivacyState.iconCount > 0 ? (4 + PrivacyState.iconCount * 24) : 0
            Behavior on width {
                enabled: !GamemodeService.gamemodeActive
                
                NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
            }

            opacity: PrivacyState.iconCount > 0 ? 1 : 0
            Behavior on opacity {
                enabled: !GamemodeService.gamemodeActive
                
                NumberAnimation { duration: 120; easing.type: Easing.InOutQuad }
            }

            color: PrivacyState.sshActive ? '#FF8C00' : '#3DDC84'
            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 200 } }

            Row {
                anchors.centerIn: parent
                spacing:          5

                // ── Ícono cámara ──────────────────────────────────────────────
                Image {
                    visible:    PrivacyState.cameraActive
                    width:      13
                    height:     13
                    source:     Theme.iconsPath + "camera.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: "#000000"
                    }
                }

                // ── Ícono micrófono ───────────────────────────────────────────
                Image {
                    visible:    PrivacyState.micActive
                    width:      13
                    height:     13
                    source:     Theme.iconsPath + "microphone.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: "#000000"
                    }
                }

                // ── Ícono cast (pantalla compartida) ──────────────────────────
                Image {
                    visible:    PrivacyState.castActive
                    width:      13
                    height:     13
                    source:     Theme.iconsPath + "cast.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: "#000000"
                    }
                }

                // ── Ícono SSH (terminal) ──────────────────────────────────────
                Image {
                    visible:    PrivacyState.sshActive
                    width:      13
                    height:     13
                    source:     Theme.iconsPath + "terminal.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: "#000000"
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                onClicked: {
                    var p = privacyPill.mapToItem(null, privacyPill.width/2, 0)
                    AppletManager.toggle("privacy", p.x, modelData)
                }
            }
        }
    }

    // ── ESTADO DE GRABACIÓN ──────────────────────────────────────────────────
    // Movido al singleton RecordingState (consume desde RecordingApplet también).
    // ─────────────────────────────────────────────────────────────────────────

    // ── LÓGICA DE PRIVACIDAD ─────────────────────────────────────────────────
    // Movida al singleton PrivacyState (consumido por PrivacyApplet también).
    // ─────────────────────────────────────────────────────────────────────────

    // ── ESTADO DE BATERÍA ────────────────────────────────────────────────────
    // Movido al singleton BatteryState (consume desde múltiples applets).
    // ─────────────────────────────────────────────────────────────────────────

    // ── WORKSPACES ────────────────────────────────────────────────────────────
    Item {
        anchors.centerIn: workspacesRoot
        width: workspacesRoot.width + 10
        height: BarStyleConfig.barHeight
        clip: true

        Rectangle {
            anchors.fill: parent
            anchors.topMargin:    BarStyleConfig.barPosition === "bottom" ? 0 : -(BarStyleConfig.barHeight / 2)
            anchors.bottomMargin: BarStyleConfig.barPosition === "bottom" ? -(BarStyleConfig.barHeight / 2) : 0
            radius: BarStyleConfig.barHeight / 2
            color: mainBar.singleBar ? mainBar.transparentBgColor : mainBar.computedBgColor
            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 200; easing.type: Easing.InOutQuad } }
        }
    }

    Item {
        id:               workspacesRoot
        anchors.centerIn: parent
        anchors.verticalCenterOffset: BarStyleConfig.barStyle === "bar-curved"
            ? (BarStyleConfig.barPosition === "bottom" ? (mainBar.barCurveR / 2) : -(mainBar.barCurveR / 2))
            : 0

        readonly property var wsList: {
            var _trigger = OverviewState.workspaceMonitors // force reactivity
            return OverviewState.getWorkspacesForMonitor(modelData.name)
        }
        readonly property int count: wsList.length
        readonly property bool animationsEnabled: !GamemodeService.gamemodeActive && HyprlandConfig.animationsEnabled

        readonly property int targetPillW: BarStyleConfig.hideWorkspaceLabels ? pillH : 30
        property real pillW: targetPillW
        Behavior on pillW {
            enabled: !GamemodeService.gamemodeActive && (workspacesRoot.animationsEnabled)
            NumberAnimation {
                duration: 200
                easing.type: Easing.InOutQuad
            }
        }
        readonly property int pillH:   20
        readonly property int pillGap: 5

        width:  count * pillW + Math.max(0, count - 1) * pillGap + (count > 5 ? BarStyleConfig.notchSpace : 0)
        height: pillH

        function getActiveIndex() {
            var actId = Hyprland.focusedWorkspace?.id ?? -1
            for (var i = 0; i < wsList.length; i++) {
                if (wsList[i] === actId) return i
            }
            return -1
        }
        property int activeIndex: getActiveIndex()

        function toRoman(num) {
            if (num <= 0) return num.toString();
            var val = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
            var syb = ["M", "CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"];
            var roman = "";
            for (var i = 0; i < val.length; i++) {
                while (num >= val[i]) {
                    roman += syb[i];
                    num -= val[i];
                }
            }
            return roman;
        }

        function toJapanese(num) {
            if (num < 0) return num.toString();
            if (num === 0) return "〇";
            var kanji = ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"];
            if (num < 10) return kanji[num];
            if (num === 10) return "十";
            if (num < 20) return "十" + kanji[num % 10];
            if (num < 100) {
                var tens = Math.floor(num / 10);
                var ones = num % 10;
                return kanji[tens] + "十" + kanji[ones];
            }
            return num.toString();
        }

        readonly property real targetX: activeIndex >= 0
            ? activeIndex * (pillW + pillGap) + (activeIndex >= 5 ? BarStyleConfig.notchSpace : 0)
            : 0

        // Propiedad animada con resortes para el efecto elástico
        property real animX: targetX
        Behavior on animX {
            enabled: !GamemodeService.gamemodeActive && (workspacesRoot.animationsEnabled)
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutQuint
            }
        }

        // ── CAPA 1: Fondos de los Workspaces ─────────────────────────────────
        Repeater {
            model: workspacesRoot.wsList
            ClippingRectangle {
                x:      index * (workspacesRoot.pillW + workspacesRoot.pillGap) + (index >= 5 ? BarStyleConfig.notchSpace : 0)
                y:      0
                width:  workspacesRoot.pillW
                height: workspacesRoot.pillH
                radius: workspacesRoot.pillH / 2

                readonly property int wsId: modelData
                property var  ws: Hyprland.workspaces.values.find(w => w.id === wsId)
                z: ws ? 2 : 0

                // El color de fondo de las burbujas inactivas
                color: ws
                    ? Qt.rgba(Theme.color9.r, Theme.color9.g, Theme.color9.b, 0.40)
                    : Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.20)

                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive && (workspacesRoot.animationsEnabled)
                    ColorAnimation { duration: 200 }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    Hyprland.dispatch("hl.dsp.focus({workspace=" + wsId + "})")
                }
            }
        }

        // ── CAPA 2: Píldora Activa (Efecto Elástico estilo end-4) ────────────
        ClippingRectangle {
            id:      activePill
            visible: workspacesRoot.activeIndex >= 0
            width:   workspacesRoot.pillW + Math.abs(workspacesRoot.animX - workspacesRoot.targetX)
            height:  workspacesRoot.pillH
            radius:  workspacesRoot.pillH / 2
            y:       0
            color:   Theme.color9
            z:       1

            x: Math.min(workspacesRoot.animX, workspacesRoot.targetX)
        }

        // ── CAPA 4: Números (Siempre arriba de todo) ────────────────────────
        Repeater {
            model: workspacesRoot.wsList
            Text {
                readonly property int wsId: modelData
                readonly property bool isActive: Hyprland.focusedWorkspace?.id === wsId
                property var ws: Hyprland.workspaces.values.find(w => w.id === wsId)
                z: 3
                opacity: BarStyleConfig.hideWorkspaceLabels ? 0.0 : 1.0
                visible: opacity > 0.0
                Behavior on opacity {
                    enabled: !GamemodeService.gamemodeActive && (workspacesRoot.animationsEnabled)
                    NumberAnimation {
                        duration: 150
                        easing.type: Easing.InOutQuad
                    }
                }

                x: index * (workspacesRoot.pillW + workspacesRoot.pillGap) + (index >= 5 ? BarStyleConfig.notchSpace : 0)
                width:  workspacesRoot.pillW
                height: workspacesRoot.pillH

                text: {
                    var style = BarStyleConfig.workspaceLabelStyle;
                    if (style === "roman") return workspacesRoot.toRoman(wsId);
                    if (style === "japanese") return workspacesRoot.toJapanese(wsId);
                    return wsId.toString();
                }
                color: isActive
                    ? Theme.textOn(Theme.color9)
                    : (ws ? Theme.color9 : Theme.color8)
                font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                verticalAlignment:   Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter

                // Hacer que los números también sean clickeables
                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    Hyprland.dispatch("hl.dsp.focus({workspace=" + wsId + "})")
                }
            }
        }

        Process {
            id: overviewToggleProc
            command: ["qs", "ipc", "call", "overview", "toggle"]
            running: false
        }

        // ── Click medio sobre la zona de pills → toggle Overview ──
        MouseArea {
            id: pillsMiddleClickArea
            anchors.fill: parent
            acceptedButtons: Qt.MiddleButton
            propagateComposedEvents: true
            z: -1                           // detrás de los pills (left clicks pasan)
            onClicked: {
                overviewToggleProc.running = false
                overviewToggleProc.running = true
            }
        }
    }
}
}
Loader { id: barLoaderA; active: screenScope._aActive; sourceComponent: mainBarComponent }
Loader { id: barLoaderB; active: screenScope._bActive; sourceComponent: mainBarComponent }
}
}
