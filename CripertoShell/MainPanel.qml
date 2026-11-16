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
import CripertoShell 1.0
import "./modules/overview"
import "./modules/bar"
import "./modules/bar/widgets"

Variants {
    model: Quickshell.screens

Scope {
    id: screenScope
    required property ShellScreen modelData

    property bool _hovered: false
    readonly property bool _barShown: !WallpaperConfig.selectorActive && (!BarStyleConfig.autoHide || _hovered || MediaPlayerState.isExpanded || !_anyOverlap)

    Connections {
        target: WallpaperConfig
        function onSelectorActiveChanged() {
            if (WallpaperConfig.selectorActive) {
                screenScope._hovered = false
            }
        }
    }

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



    // ── Overlap detection (mismo patrón que el Dock) ──────────────────────
    // Cuando autoHide=true, la barra se muestra si no hay ventanas que
    // solapen su área (igual que el dock). Se oculta solo cuando alguna
    // ventana tileada existe o una flotante intersecta la franja de la barra.

    // ── Overlap Controller Modular ───────────────────────────────────────
    BarOverlapController {
        id: overlapController
        screen: screenScope.modelData
    }

    readonly property var _monitor: overlapController.monitor
    readonly property int _activeWsId: overlapController.activeWsId
    readonly property var _currentWsToplevels: overlapController.currentWsToplevels
    readonly property bool _hasFullscreenWindow: overlapController.hasFullscreenWindow
    readonly property rect _barRect: overlapController.barRect
    readonly property bool _anyOverlap: overlapController.anyOverlap
    readonly property bool _isBarVisibleToUser: screenScope._barShown && !screenScope._hasFullscreenWindow

    on_IsBarVisibleToUserChanged: {
        if (screenScope.modelData && screenScope.modelData.name) {
            BarStyleConfig.setScreenBarVisibility(screenScope.modelData.name, _isBarVisibleToUser)
        }
    }

    Component.onCompleted: {
        if (screenScope.modelData && screenScope.modelData.name) {
            BarStyleConfig.setScreenBarVisibility(screenScope.modelData.name, _isBarVisibleToUser)
        }
    }

    Component.onDestruction: {
        if (screenScope.modelData && screenScope.modelData.name) {
            BarStyleConfig.setScreenBarVisibility(screenScope.modelData.name, false)
        }
    }



    // Poll periódico para detectar movimientos de flotantes solo en modo autohide.
    Timer {
        interval: 1000
        repeat: true
        running: BarStyleConfig.autoHide
        onTriggered: {
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
        }
    }

    PanelWindow {
        screen: screenScope.modelData
        visible: !WallpaperConfig.selectorActive && BarStyleConfig.autoHide && !screenScope._barShown
        anchors.top:    BarStyleConfig.barPosition !== "bottom"
        anchors.bottom: BarStyleConfig.barPosition === "bottom"
        anchors.left:   true
        anchors.right:  true
        implicitHeight: 2
        color: "transparent"
        WlrLayershell.namespace: "status_bar_hover"
        WlrLayershell.exclusiveZone: 0
        exclusionMode: ExclusionMode.Ignore
        HoverHandler {
            onHoveredChanged: {
                if (hovered) {
                    autoHideTimer.stop()
                    screenScope._hovered = true
                }
            }
        }
    }

    // ── Ventana Modular del Punto de Privacidad ───────────────────────────
    property bool _privacyActive: PrivacyState.iconCount > 0

    Timer {
        id: privacyLingerTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (PrivacyState.iconCount === 0) {
                screenScope._privacyActive = false
            }
        }
    }

    Connections {
        target: PrivacyState
        function onIconCountChanged() {
            if (PrivacyState.iconCount > 0) {
                privacyLingerTimer.stop()
                screenScope._privacyActive = true
            } else if (screenScope._privacyActive) {
                privacyLingerTimer.restart()
            }
        }
    }

    LazyLoader {
        active: BarStyleConfig.privacyDot && screenScope._privacyActive
        PrivacyDotWindow {
            screenScopeData: screenScope.modelData
            barShown: screenScope._barShown
            hasFullscreenWindow: screenScope._hasFullscreenWindow
            closing: PrivacyState.iconCount === 0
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
    readonly property int calculatedExclusiveZone: {
        if (_exiting) return 0
        if (WallpaperConfig.selectorActive) return 0
        if (BarStyleConfig.autoHide) return 0
        return BarStyleConfig.effectiveExclusionZone
    }

    // En modo flotante, mantener fija la altura física del PanelWindow en el tope del margen (barHeight + 80)
    // evita resizes de zwlr_layer_surface_v1 y realocaciones SHM al arrastrar floatingMargin o variar gapsOut.
    readonly property int _visualBarHeight: BarStyleConfig.barStyle === "bar-curved"
        ? BarStyleConfig.barHeight + barCurveR
        : (BarStyleConfig.barStyle === "floating" ? BarStyleConfig.barHeight + (BarStyleConfig.effectiveFloatingMargin * 2) : BarStyleConfig.barHeight)

    implicitHeight: BarStyleConfig.barStyle === "floating"
        ? (BarStyleConfig.barHeight + 80)
        : _visualBarHeight

    readonly property real _offscreenTarget: -(_visualBarHeight + (BarStyleConfig.barStyle === "floating" ? (BarStyleConfig.effectiveFloatingMargin * 2 + 12) : 12))

    WlrLayershell.namespace: "status_bar"
    WlrLayershell.margins.top:    0
    WlrLayershell.margins.bottom: 0
    color: "transparent"

    mask: Region {
        item: barInputRegion
    }

    Item {
        id: barInputRegion
        x: 0
        y: barRenderContainer ? (barRenderContainer.y + barRenderContainer.renderOffset) : 0
        width: (screenScope._barShown && !mainBar._exiting && !WallpaperConfig.selectorActive && !WallpaperConfig.selectorExiting) ? mainBar.width : 0
        height: (screenScope._barShown && !mainBar._exiting && !WallpaperConfig.selectorActive && !WallpaperConfig.selectorExiting) ? (barRenderContainer ? barRenderContainer.height : mainBar.height) : 0
    }

    property real _slideMargin: (WallpaperConfig.selectorActive || WallpaperConfig.selectorExiting || (BarStyleConfig.autoHide && !screenScope._barShown)) ? _offscreenTarget : 0
    Behavior on _slideMargin {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation {
            spring:  10.00
            damping: 0.65
            mass:    1.00
            epsilon: 2.00
        }
    }

    // 1.0 = completamente fuera de pantalla (_offscreenTarget); 0.0 = en reposo visible.
    // Evita que un NumberAnimation deje vivo un QQmlBinding directo sobre _posOffset:
    // al variar _offscreenTarget (ej. floatingMargin), _offscreenTarget * 0.0 sigue siendo 0.
    property real _hiddenFactor: 1.0
    readonly property real _posOffset: _offscreenTarget * _hiddenFactor
    property bool _entered:   false

    function triggerEntry() {
        if (_entered || _exiting) return
        _entered = true
        _myPosition = BarStyleConfig.barPosition
        _applyExclusiveZone()
        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            _hiddenFactor = 0.0
            return
        }
        entryPosAnim.from = _hiddenFactor
        entryPosAnim.to = 0.0
        entryPosAnim.start()
    }

    function startExitAnimation() {
        if (_exiting) return
        _exiting = true
        entryPosAnim.stop()
        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            _hiddenFactor = 1.0
            if (mainBar === barLoaderA.item) screenScope._aActive = false
            else                             screenScope._bActive = false
            return
        }
        exitPosAnim.from = _hiddenFactor
        exitPosAnim.to = 1.0
        exitPosAnim.start()
    }

    Timer {
        id: entrySettleTimer
        interval: 500
        repeat: false
        onTriggered: mainBar.triggerEntry()
    }

    Timer {
        id: entryFallbackTimer
        interval: 650
        repeat: false
        onTriggered: if (!mainBar._entered) mainBar.triggerEntry()
    }

    Connections {
        target: BarStyleConfig
        function onLoadedChanged() {
            if (BarStyleConfig.loaded && !mainBar._entered) {
                entrySettleTimer.restart()
            }
        }
    }

    NumberAnimation {
        id: exitPosAnim
        target: mainBar; property: "_hiddenFactor"
        to: 1.0
        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 260 : 0
        easing.type: Easing.InCubic
        onFinished: {
            mainBar._hiddenFactor = 1.0
            if (mainBar === barLoaderA.item) screenScope._aActive = false
            else                             screenScope._bActive = false
        }
    }
    NumberAnimation {
        id: entryPosAnim
        target: mainBar; property: "_hiddenFactor"
        to: 0.0
        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 320 : 0
        easing.type: Easing.OutCubic
        onFinished: {
            if (!mainBar._exiting) mainBar._hiddenFactor = 0.0
        }
    }

    // Actualiza exclusiveZone de forma coalescida/imperativa (evita tormentas en drag de sliders).
    function _applyExclusiveZone() {
        var targetEz = calculatedExclusiveZone
        if (WlrLayershell.exclusiveZone !== targetEz) {
            WlrLayershell.exclusiveZone = targetEz
        }
    }

    on_ExitingChanged: Qt.callLater(mainBar._applyExclusiveZone)
    onCalculatedExclusiveZoneChanged: Qt.callLater(mainBar._applyExclusiveZone)

    Timer {
        interval: 100
        repeat: false
        running: true
        onTriggered: mainBar._applyExclusiveZone()
    }

    Connections {
        target: BarStyleConfig
        function onAutoHideChanged() {
            if (typeof HyprlandConfig !== "undefined" && HyprlandConfig.snapWindowMove) {
                HyprlandConfig.snapWindowMove()
            }
            Qt.callLater(mainBar._applyExclusiveZone)
        }
        function onBarHeightChanged()               { Qt.callLater(mainBar._applyExclusiveZone) }
        function onEffectiveFloatingMarginChanged() { Qt.callLater(mainBar._applyExclusiveZone) }
        function onBarStyleChanged()                { Qt.callLater(mainBar._applyExclusiveZone) }
    }

    Connections {
        target: HyprlandConfig
        function onGapsOutChanged()        { Qt.callLater(mainBar._applyExclusiveZone) }
    }

    Component.onCompleted: {
        _myPosition = BarStyleConfig.barPosition  // snapshot — rompe el binding
        _applyExclusiveZone()                     // set correcto desde el inicio
        if (screenScope._hadPositionChange) {
            triggerEntry()
        } else if (BarStyleConfig.loaded) {
            entrySettleTimer.restart()
        } else {
            entryFallbackTimer.start()
        }
        // Log de debug BT removido (ruido por monitor en cada reload).
    }

    readonly property int barCurveR: Math.min(60, Math.max(0, HyprlandConfig.rounding + Math.max(0, HyprlandConfig.gapsOut)))
    property bool singleBar: true

    readonly property int barSideMargin: BarStyleConfig.barStyle === "floating"
        ? Math.round(BarStyleConfig.effectiveFloatingMargin * 1.5 + Math.max(14, BarStyleConfig.effectiveFloatingRadius + 4))
        : 14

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

    readonly property var _btAdapter: Bluetooth.defaultAdapter
    readonly property bool _btAvailable: BluetoothState.available || (Bluetooth.defaultAdapter != null)
    readonly property bool _btEnabled: BluetoothState.enabled || (_btAdapter ? _btAdapter.enabled : false)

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
        if (BluetoothState.hasConnectedDevice)
            return Theme.iconsPath + "bluetooth-connected.svg"
        var devs = _btAdapter ? _btAdapter.devices : null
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
        if (NotificationStore.doNotDisturb || NotificationStore.isRecordingMuted)
            return Theme.iconsPath + "notifications-off.svg"
        if (NotificationStore.unreadCount > 0)
            return Theme.iconsPath + "notifications-unread.svg"
        return Theme.iconsPath + "notifications.svg"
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

    // ── CONTENEDOR DE RENDERIZADO VISUAL CON TRANSFORM GPU ──────────────────
    // Permite que la capa Wayland tenga margins = 0 fijos y exclusiveZone asignado de golpe,
    // mientras el render visual se desliza libremente en la GPU sin relayouts de Wayland.
    Item {
        id: barRenderContainer
        anchors.left: parent.left
        anchors.right: parent.right
        y: mainBar._myPosition === "bottom" ? (mainBar.height - mainBar._visualBarHeight) : 0
        height: mainBar._visualBarHeight

        readonly property real renderOffset: mainBar._myPosition !== "bottom"
            ? (mainBar._slideMargin + mainBar._posOffset)
            : -(mainBar._slideMargin + mainBar._posOffset)

        transform: Translate {
            y: barRenderContainer.renderOffset
        }

        // Fondo sólido para estilos normales (no-curved, no-floating)
        Rectangle {
            id: standardBarBg
            anchors.fill: parent
            visible: BarStyleConfig.barStyle !== "bar-curved" && BarStyleConfig.barStyle !== "floating"
            color: mainBar.computedBgColor
            z: -1
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 200; easing.type: Easing.InOutQuad }
            }
        }

    // ── FONDO CURVO (solo en modo bar-curved) ────────────────────────────
    // Canvas pinta la barra principal + dos pies de cuarto de círculo en
    // las esquinas inferiores, creando el efecto de curvas internas.
    Canvas {
        id: curvedBgCanvas
        anchors.fill: parent
        visible: BarStyleConfig.barStyle === "bar-curved"
        z: -1

        readonly property color bgColor: mainBar.computedBgColor
        readonly property int curveR: mainBar.barCurveR

        onBgColorChanged: requestPaint()
        onCurveRChanged:  requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged:   requestPaint()
        onHeightChanged:  requestPaint()

        onPaint: {
            var ctx = getContext("2d")
            var bH  = BarStyleConfig.barHeight
            var r   = mainBar.barCurveR
            var atBottom = BarStyleConfig.barPosition === "bottom"

            ctx.clearRect(0, 0, width, height)
            ctx.fillStyle = Qt.rgba(bgColor.r, bgColor.g, bgColor.b, bgColor.a)

            if (r <= 0) {
                ctx.fillRect(0, atBottom ? (height - bH) : 0, width, bH)
                return
            }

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

    // ── FONDO FLOTANTE (solo en modo floating) ────────────────────────────
    Rectangle {
        id: floatingBgRect
        visible: BarStyleConfig.barStyle === "floating"
        anchors.fill: parent
        anchors.leftMargin: BarStyleConfig.effectiveFloatingMargin * 1.5
        anchors.rightMargin: BarStyleConfig.effectiveFloatingMargin * 1.5
        anchors.topMargin: BarStyleConfig.barPosition === "bottom" ? 0 : BarStyleConfig.effectiveFloatingMargin
        anchors.bottomMargin: BarStyleConfig.barPosition === "bottom" ? BarStyleConfig.effectiveFloatingMargin : 0
        radius: BarStyleConfig.effectiveFloatingRadius
        color: mainBar.computedBgColor
        border.width: 1
        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
        z: -1

        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 200; easing.type: Easing.InOutQuad }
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
            color: mainBar.transparentBgColor
            Behavior on color {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 200; easing.type: Easing.InOutQuad } }
        }
    }

    Row {
        id: leftContainer
        anchors.left:                 parent.left
        anchors.verticalCenter:       parent.verticalCenter
        anchors.verticalCenterOffset: BarStyleConfig.barStyle === "bar-curved"
            ? (BarStyleConfig.barPosition === "bottom" ? (mainBar.barCurveR / 2) : -(mainBar.barCurveR / 2))
            : (BarStyleConfig.barStyle === "floating" ? (BarStyleConfig.barPosition === "bottom" ? -(BarStyleConfig.effectiveFloatingMargin / 2) : (BarStyleConfig.effectiveFloatingMargin / 2)) : 0)
        anchors.leftMargin:           mainBar.barSideMargin
        spacing:                      3

        // BOTON DE WLOGOUT
        Rectangle {
            id: wlogoutBtn
            width:  Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
            height: BarStyleConfig.barHeight
            color:  "transparent"
            anchors.verticalCenter: parent.verticalCenter



            Image {
                width:      Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                height:     width
                anchors.centerIn: parent
                source:     Theme.iconsPath + "apps.svg"
                sourceSize: Qt.size(width, height)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                onClicked: Quickshell.execDetached(["bash", Theme.homeDir + "/.config/quickshell/CripertoShell/scripts/general-menu.sh"])
            }
        }

        // ── PÍLDORA REPRODUCTORA MODULAR ──────────────────────────────────────
        MediaWidget {
            screenScopeData: screenScope.modelData
            mediaRef: mediaRef
            modelData: modelData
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
            color: mainBar.transparentBgColor
            Behavior on color {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 200; easing.type: Easing.InOutQuad } }
        }
    }

    Row {
        id: rightContainer
        anchors.right:                parent.right
        anchors.verticalCenter:       parent.verticalCenter
        anchors.verticalCenterOffset: BarStyleConfig.barStyle === "bar-curved"
            ? (BarStyleConfig.barPosition === "bottom" ? (mainBar.barCurveR / 2) : -(mainBar.barCurveR / 2))
            : (BarStyleConfig.barStyle === "floating" ? (BarStyleConfig.barPosition === "bottom" ? -(BarStyleConfig.effectiveFloatingMargin / 2) : (BarStyleConfig.effectiveFloatingMargin / 2)) : 0)
        anchors.rightMargin:          mainBar.barSideMargin
        spacing:                      3



        // ── PÍLDORA DE GRABACIÓN ──────────────────────────────────────────────
        // Solo visible mientras el script de grabación corre.
        // Fondo rojo, texto oscuro, punto parpadeante + tiempo (m:s o h:m:s).
        // ─────────────────────────────────────────────────────────────────────
        ClippingRectangle {
            id:                     recordingPill
            anchors.verticalCenter: parent.verticalCenter
            height:                 Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
            radius:                 height / 2

            color: RecordingState.paused
                ? Qt.rgba(1.0, 0.75, 0.10, 1.0)
                : Qt.rgba(0.92, 0.15, 0.15, 1.0)
            Behavior on color {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 200 } }

            // dot + spacing + text + padding lateral
            readonly property int targetW: RecordingState.recording
                ? Math.ceil(recText.implicitWidth + recPillDot.width + 6 + (height * 0.9))
                : 0

            width: targetW
            Behavior on width {
                enabled: Theme.animationsEnabled
                
                NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
            }

            opacity: RecordingState.recording ? 1 : 0
            Behavior on opacity {
                enabled: Theme.animationsEnabled
                
                NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
            }

            Row {
                anchors.centerIn: parent
                spacing:          6

                Rectangle {
                    id:     recPillDot
                    width:  Math.max(4, Math.round(recordingPill.height * 0.4))
                    height: width
                    radius: width / 2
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
                    font { family: Theme.fontFamilyRounded; pixelSize: Math.max(9, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0))); bold: true }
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
                        SidePanelConfig.openWithSubmenu("recording")
                    }
                }
            }
        }

        // Separador tras la píldora (solo cuando visible)
        Item {
            width:  RecordingState.recording ? 4 : 0
            height: 1
            Behavior on width {
                enabled: Theme.animationsEnabled
                 NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
        }

        // ── ÍCONO SYSTEM TRAY (flecha abajo) ──────────────────────────────────
        Rectangle {
            id:     trayBtn
            width:  Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
            height: BarStyleConfig.barHeight
            color:  "transparent"
            anchors.verticalCenter: parent.verticalCenter

            property real arrowAngle: 0
            property bool trayOpen: sidePanel.trayMenuOpen
            property bool _ready:   false
            Component.onCompleted: {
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
                width:            Math.max(10, Math.round(BarStyleConfig.barHeight * (18.0 / 30.0)))
                height:           width
                anchors.centerIn: parent
                source:           Theme.iconsPath + "chevron-down.svg"
                sourceSize:       Qt.size(width, height)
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
                    SidePanelConfig.openWithSubmenu("tray")
                }
            }
        }

        // ── CLUSTER DE ESTADO UNIFICADO (Notificaciones, Volumen, Bluetooth, Red) ──
        Item {
            id: statusCluster
            height: BarStyleConfig.barHeight
            width: statusClusterRow.implicitWidth
            anchors.verticalCenter: parent.verticalCenter

            Row {
                id: statusClusterRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                // ── ÍCONO NOTIFICACIONES ──────────────────────────────────────────────
                Rectangle {
                    id:     notifBtn
                    width:  Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
                    height: BarStyleConfig.barHeight
                    color:  "transparent"
                    anchors.verticalCenter: parent.verticalCenter

                    property color iconColor: {
                        if (NotificationStore.doNotDisturb) return Theme.muted
                        if (NotificationStore.unreadCount > 0) return Theme.accent
                        return Theme.text
                    }
                    Behavior on iconColor {
                        enabled: Theme.animationsEnabled
                         ColorAnimation { duration: 120 } }

                    Image {
                        id:               notifIcon
                        width:            Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                        height:           width
                        anchors.centerIn: parent
                        source: NotificationStore.doNotDisturb
                            ? Theme.iconsPath + "notifications-off.svg"
                            : (NotificationStore.unreadCount > 0
                                ? Theme.iconsPath + "notifications-unread.svg"
                                : Theme.iconsPath + "notifications.svg")
                        sourceSize:       Qt.size(width, height)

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
                }

                // ── ÍCONO VOLUMEN ─────────────────────────────────────────────────────
                Rectangle {
                    id: volumeBtn
                    width:  Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
                    height: BarStyleConfig.barHeight
                    color:  "transparent"
                    anchors.verticalCenter: parent.verticalCenter

                    PwObjectTracker { objects: [ Pipewire.defaultAudioSink ] }

                    Image {
                        width:      Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                        height:     width
                        anchors.centerIn: parent
                        source:     mainBar.volumeIconSource()
                        sourceSize: Qt.size(width, height)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization:      1
                            colorizationColor: Theme.text
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        propagateComposedEvents: true
                        onWheel: (wheel) => {
                            var sink = Pipewire.defaultAudioSink
                            if (sink && sink.audio) {
                                var delta = wheel.angleDelta.y / 120
                                sink.audio.volume = AudioConfig.clampVolume(sink.audio.volume + delta * 0.01)
                            }
                        }
                    }
                }

                // ── ÍCONO BLUETOOTH ───────────────────────────────────────────────────
                Rectangle {
                    id: bluetoothBtn
                    visible: mainBar._btAvailable
                    width:  Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
                    height: BarStyleConfig.barHeight
                    color:  "transparent"
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        width:      Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                        height:     width
                        anchors.centerIn: parent
                        source:     mainBar.bluetoothIconSource()
                        sourceSize: Qt.size(width, height)
                        opacity:    mainBar._btEnabled ? 1.0 : 0.45
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization:      1
                            colorizationColor: Theme.text
                        }
                    }
                }

                // ── ÍCONO DE RED ──────────────────────────────────────────────────────
                Rectangle {
                    id: networkBtn
                    visible: WifiState.wifiAvailable || WifiState.ethernetConnected
                    width:  Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
                    height: BarStyleConfig.barHeight
                    color:  "transparent"
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        width:      Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                        height:     width
                        anchors.centerIn: parent
                        source:     mainBar.networkIconSource()
                        sourceSize: Qt.size(width, height)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization:      1
                            colorizationColor: Theme.text
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                onClicked: {
                    SidePanelConfig.toggle()
                }
            }
        }

        // ── BATERÍA ───────────────────────────────────────────────────────────
        ClippingRectangle {
            id: batteryBtn
            visible:                BatteryState.hasBattery
            anchors.verticalCenter: parent.verticalCenter
            height:                 Math.max(12, Math.round(BarStyleConfig.barHeight * (16.0 / 30.0)))
            width:                  Math.max(20, Math.round(BarStyleConfig.barHeight * (26.0 / 30.0)))
            radius:                 height / 2

            // Fondo: parte sin cargar
            Rectangle {
                anchors.fill: parent
                color: BatteryState.state === 1
                    ? Qt.hsva(Theme.color1.hsvHue,  Theme.color1.hsvSaturation,  Theme.color1.hsvValue  * 0.50, 1)
                    : Qt.hsva(Theme.color15.hsvHue, Theme.color15.hsvSaturation, Theme.color15.hsvValue * 0.40, 1)
                Behavior on color {
                    enabled: Theme.animationsEnabled
                     ColorAnimation { duration: 400 } }
            }

            // Relleno izquierda → derecha según porcentaje
            Rectangle {
                width:        Math.max(0, Math.min(parent.width, parent.width * (BatteryState.percentage / 100)))
                height:       parent.height
                anchors.left: parent.left
                color: BatteryState.state === 1 ? Theme.color1 : Theme.color15
                Behavior on width {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
                Behavior on color {
                    enabled: Theme.animationsEnabled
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
                    enabled: Theme.animationsEnabled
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
                        font { pixelSize: Math.max(8, Math.round(batteryBtn.height * 0.68)); bold: true; family: Theme.fontFamilyRounded }
                        Behavior on color {
                            enabled: Theme.animationsEnabled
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
                        font { pixelSize: Math.max(8, Math.round(batteryBtn.height * 0.68)); bold: true; family: Theme.fontFamilyRounded }
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 400 } }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                onClicked: {
                    SidePanelConfig.toggle()
                }
            }
        }

        // ── RELOJ MODULAR ─────────────────────────────────────────────────────
        ClockWidget {
            modelData: modelData
        }



        // ── PÍLDORA DE PRIVACIDAD ─────────────────────────────────────────────
        Item {
            visible: PrivacyState.iconCount > 0 || width > 0
            width: PrivacyState.iconCount > 0 ? 7 : 0
            height: 1
            Behavior on width {
                enabled: Theme.animationsEnabled
                
                NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
            }
        }

        // ── ClippingRectangle: clip correcto con radius ───────────────────────
        ClippingRectangle {
            id:                     privacyPill
            visible:                PrivacyState.iconCount > 0 || width > 0
            anchors.verticalCenter: parent.verticalCenter
            height:                 Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
            radius:                 height / 2



            readonly property int iconSize: Math.max(9, Math.round(height * 0.65))
            readonly property int iconItemWidth: Math.round(height * 1.2)
            width: PrivacyState.iconCount > 0 ? Math.ceil(height * 0.2 + PrivacyState.iconCount * iconItemWidth) : 0
            Behavior on width {
                enabled: Theme.animationsEnabled
                
                NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
            }

            opacity: PrivacyState.iconCount > 0 ? 1 : 0
            Behavior on opacity {
                enabled: Theme.animationsEnabled
                
                NumberAnimation { duration: 120; easing.type: Easing.InOutQuad }
            }

            color: PrivacyState.sshActive ? '#FF8C00' : '#3DDC84'
            Behavior on color {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 200 } }

            Row {
                anchors.centerIn: parent
                spacing:          5

                // ── Ícono cámara ──────────────────────────────────────────────
                Image {
                    visible:    PrivacyState.cameraActive
                    width:      privacyPill.iconSize
                    height:     privacyPill.iconSize
                    source:     Theme.iconsPath + "camera.svg"
                    sourceSize: Qt.size(width, height)
                    layer.enabled: visible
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
                    layer.enabled: visible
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
                    layer.enabled: visible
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
                    layer.enabled: visible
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
                    SidePanelConfig.openWithSubmenu("privacy")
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

    // ── WORKSPACES MODULAR ───────────────────────────────────────────────────
    WorkspacesWidget {
        screenScopeData: screenScope.modelData
        mainBarRef: mainBar
        anchors.verticalCenterOffset: BarStyleConfig.barStyle === "bar-curved"
            ? (BarStyleConfig.barPosition === "bottom" ? (mainBar.barCurveR / 2) : -(mainBar.barCurveR / 2))
            : (BarStyleConfig.barStyle === "floating" ? (BarStyleConfig.barPosition === "bottom" ? -(BarStyleConfig.effectiveFloatingMargin / 2) : (BarStyleConfig.effectiveFloatingMargin / 2)) : 0)
    }
    }
}
}
Loader { id: barLoaderA; active: screenScope._aActive; sourceComponent: mainBarComponent }
Loader { id: barLoaderB; active: screenScope._bActive; sourceComponent: mainBarComponent }
}
}
