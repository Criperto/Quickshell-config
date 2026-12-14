// Barra de estado superior

import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

Scope {
    id: root

    readonly property bool _hasAnyFloatingWindow: {
        var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        for (var i = 0; i < tls.length; i++) {
            var t = tls[i]
            var c = t ? t.lastIpcObject : null
            if (c && c.floating) return true
        }
        return false
    }

    Connections {
        target: HyprlandEvents
        enabled: BarStyleConfig.autoHide && !GamemodeService.gamemodeActive
        function onWindowChanged() {
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
        }
    }

    // Poll periódico único (multi-monitor) para detectar movimientos de flotantes solo en modo autohide.
    Timer {
        interval: 1000
        repeat: true
        running: BarStyleConfig.autoHide && root._hasAnyFloatingWindow && !GamemodeService.gamemodeActive
        onTriggered: {
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
        }
    }

Variants {
    model: Quickshell.screens

Scope {
    id: screenScope
    required property ShellScreen modelData

    property bool _hovered: false
    readonly property bool _barShown: !WallpaperConfig.selectorActive && !BarStyleConfig.forceHidden && (!BarStyleConfig.autoHide || _hovered || MediaPlayerState.isExpanded || !_anyOverlap)

    Connections {
        target: WallpaperConfig
        function onSelectorActiveChanged() {
            if (WallpaperConfig.selectorActive) {
                screenScope._hovered = false
            }
        }
    }

    Connections {
        target: BarStyleConfig
        function onForceHiddenChanged() {
            if (BarStyleConfig.forceHidden) {
                autoHideTimer.stop()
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



    // Overlap detection (mismo patrón que el Dock)
    // Cuando autoHide=true, la barra se muestra si no hay ventanas que
    // solapen su área (igual que el dock). Se oculta solo cuando alguna
    // ventana tileada existe o una flotante intersecta la franja de la barra.

    // Overlap Controller Modular
    BarOverlapController {
        id: overlapController
        screen: screenScope.modelData
    }

    readonly property bool _hasFullscreenWindow: overlapController.hasFullscreenWindow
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

    LazyLoader {
        id: hoverSensorLoader
        active: BarStyleConfig.autoHide && !WallpaperConfig.selectorActive && !BarStyleConfig.forceHidden && !screenScope._barShown

        PanelWindow {
            screen: screenScope.modelData
            visible: true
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
    }

    // Ventana Modular del Punto de Privacidad
    readonly property bool _shouldShowPrivacyDot: BarStyleConfig.privacyDot && PrivacyState.iconCount > 0 && (!screenScope._barShown || screenScope._hasFullscreenWindow)
    property bool _privacyActive: _shouldShowPrivacyDot

    Timer {
        id: privacyLingerTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (!screenScope._shouldShowPrivacyDot) {
                screenScope._privacyActive = false
            }
        }
    }

    on_ShouldShowPrivacyDotChanged: {
        if (_shouldShowPrivacyDot) {
            privacyLingerTimer.stop()
            _privacyActive = true
        } else if (_privacyActive) {
            privacyLingerTimer.restart()
        }
    }

    LazyLoader {
        active: screenScope._privacyActive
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
        if (WallpaperConfig.selectorActive || BarStyleConfig.forceHidden) return 0
        if (BarStyleConfig.autoHide) return 0
        return BarStyleConfig.effectiveExclusionZone
    }

    // En modo flotante, elevar a (barHeight + 80) solo mientras ConfigApp está abierta
    // para evitar resizes SHM al arrastrar floatingMargin; en reposo ajustar al margen real + 8px.
    readonly property int _visualBarHeight: BarStyleConfig.effectiveBarStyle === "bar-curved"
        ? BarStyleConfig.barHeight + barCurveR
        : (BarStyleConfig.effectiveBarStyle === "floating" ? BarStyleConfig.barHeight + (BarStyleConfig.effectiveFloatingMargin * 2) : BarStyleConfig.barHeight)

    implicitHeight: BarStyleConfig.effectiveBarStyle === "floating"
        ? (ConfigAppState.visible
            ? (BarStyleConfig.barHeight + 80)
            : (BarStyleConfig.barHeight + BarStyleConfig.effectiveFloatingMargin * 2 + 8))
        : _visualBarHeight

    readonly property real _offscreenTarget: -(_visualBarHeight + (BarStyleConfig.effectiveBarStyle === "floating" ? (BarStyleConfig.effectiveFloatingMargin * 2 + 12) : 12))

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
        width: (screenScope._barShown && !mainBar._exiting && !WallpaperConfig.selectorActive && !WallpaperConfig.selectorExiting && !BarStyleConfig.forceHidden) ? mainBar.width : 0
        height: (screenScope._barShown && !mainBar._exiting && !WallpaperConfig.selectorActive && !WallpaperConfig.selectorExiting && !BarStyleConfig.forceHidden) ? (barRenderContainer ? barRenderContainer.height : mainBar.height) : 0
    }

    property real _slideMargin: (WallpaperConfig.selectorActive || WallpaperConfig.selectorExiting || BarStyleConfig.forceHidden || (BarStyleConfig.autoHide && !screenScope._barShown)) ? _offscreenTarget : 0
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
        function onEffectiveBarStyleChanged()       { Qt.callLater(mainBar._applyExclusiveZone) }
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

    readonly property int barSideMargin: BarStyleConfig.effectiveBarStyle === "floating"
        ? Math.round(BarStyleConfig.effectiveFloatingMargin * 1.5 + Math.max(14, BarStyleConfig.effectiveFloatingRadius + 4))
        : 14

    readonly property color _elevatedBg: Theme.elevatedSurface(Theme.surface, 0.10, -0.06, 1.0)
    property color computedBgColor: Theme.tint(_elevatedBg, BarStyleConfig.effectiveBgOpacity)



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

    // REPRODUCTOR DE MEDIOS — referencia al player activo
    Item {
        id: mediaRef
        visible: false

        property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)

        readonly property bool hasCover: player !== null && (player.trackArtUrl || "") !== ""
    }

    // (Auto-DND movido a NotificationStore — singleton, corre una sola vez)
    // (Extracción de color de portada movida a MediaColors — singleton vía matugen --dry-run)

    // Contenedor de renderizado visual con transform gpu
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
            visible: BarStyleConfig.effectiveBarStyle !== "bar-curved" && BarStyleConfig.effectiveBarStyle !== "floating"
            color: mainBar.computedBgColor
            z: -1
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 200; easing.type: Easing.InOutQuad }
            }
        }

    // FONDO CURVO (solo en modo bar-curved)
    CurvedBarBackground {
        id: curvedBgCanvas
        anchors.fill: parent
        visible: BarStyleConfig.effectiveBarStyle === "bar-curved"
        z: -1
        bgColor: mainBar.computedBgColor
        curveR: mainBar.barCurveR
        barPosition: mainBar._myPosition
    }

    // FONDO FLOTANTE (solo en modo floating)
    Rectangle {
        id: floatingBgRect
        visible: BarStyleConfig.effectiveBarStyle === "floating"
        anchors.fill: parent
        anchors.leftMargin: BarStyleConfig.effectiveFloatingMargin * 1.5
        anchors.rightMargin: BarStyleConfig.effectiveFloatingMargin * 1.5
        anchors.topMargin: mainBar._myPosition === "bottom" ? 0 : BarStyleConfig.effectiveFloatingMargin
        anchors.bottomMargin: mainBar._myPosition === "bottom" ? BarStyleConfig.effectiveFloatingMargin : 0
        radius: BarStyleConfig.effectiveFloatingRadius
        color: mainBar.computedBgColor
        border.width: 1
        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
        z: -1

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 200; easing.type: Easing.InOutQuad }
        }
    }

    Row {
        id: leftContainer
        anchors.left:                 parent.left
        anchors.verticalCenter:       parent.verticalCenter
        anchors.verticalCenterOffset: BarStyleConfig.effectiveBarStyle === "bar-curved"
            ? (mainBar._myPosition === "bottom" ? (mainBar.barCurveR / 2) : -(mainBar.barCurveR / 2))
            : (BarStyleConfig.effectiveBarStyle === "floating" ? (mainBar._myPosition === "bottom" ? -(BarStyleConfig.effectiveFloatingMargin / 2) : (BarStyleConfig.effectiveFloatingMargin / 2)) : 0)
        anchors.leftMargin:           mainBar.barSideMargin
        spacing:                      3

        // Boton de wlogout
        Rectangle {
            id: wlogoutBtn
            width:  Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
            height: BarStyleConfig.barHeight
            radius: Theme.radiusSm
            color:  wlogoutMouse.containsMouse ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent"
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: Theme.animFast }
            }

            Image {
                width:      Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                height:     width
                anchors.centerIn: parent
                source:     Theme.iconsPath + "apps.svg"
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization:      1
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                id: wlogoutMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape:  Qt.PointingHandCursor
                onClicked: Quickshell.execDetached(["bash", ConfigIO.shellDir + "/scripts/runtime/general-menu.sh"])
            }
        }

        // Píldora reproductora modular
        MediaWidget {
            screenScopeData: screenScope.modelData
            mediaRef: mediaRef
            modelData: modelData
        }
    }

    Row {
        id: rightContainer
        anchors.right:                parent.right
        anchors.verticalCenter:       parent.verticalCenter
        anchors.verticalCenterOffset: BarStyleConfig.effectiveBarStyle === "bar-curved"
            ? (mainBar._myPosition === "bottom" ? (mainBar.barCurveR / 2) : -(mainBar.barCurveR / 2))
            : (BarStyleConfig.effectiveBarStyle === "floating" ? (mainBar._myPosition === "bottom" ? -(BarStyleConfig.effectiveFloatingMargin / 2) : (BarStyleConfig.effectiveFloatingMargin / 2)) : 0)
        anchors.rightMargin:          mainBar.barSideMargin
        spacing:                      3



        // Píldora de grabación
        RecordingPill {
            barVisibleToUser: screenScope._isBarVisibleToUser
        }

        // Separador tras la píldora (solo cuando visible)
        Item {
            width:  RecordingState.recording ? 4 : 0
            height: 1
            Behavior on width {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
            }
        }

        // ÍCONO SYSTEM TRAY (flecha abajo)
        Rectangle {
            id:     trayBtn
            width:  Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
            height: BarStyleConfig.barHeight
            radius: Theme.radiusSm
            color:  trayMouse.containsMouse ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent"
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: Theme.animFast }
            }

            property real arrowAngle: 0
            property bool trayOpen: typeof sidePanel !== "undefined" && sidePanel ? sidePanel.trayMenuOpen : false
            property bool _ready:   false
            Component.onCompleted: {
                _ready = true
            }

            onTrayOpenChanged: {
                if (!_ready) return
                if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                    openAnim.stop()
                    closeAnim.stop()
                    arrowAngle = trayOpen ? 180 : 0
                    return
                }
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
                duration:    (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 0
                easing.type: Easing.InOutQuad
            }

            NumberAnimation {
                id:          closeAnim
                target:      trayBtn
                property:    "arrowAngle"
                from:        180
                to:          360
                duration:    (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 0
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

                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                id: trayMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape:  Qt.PointingHandCursor
                onClicked: {
                    SidePanelConfig.openWithSubmenu("tray")
                }
            }
        }

        // CLUSTER DE ESTADO UNIFICADO (Notificaciones, Volumen, Bluetooth, Red)
        StatusCluster {
        }

        // Batería
        BatteryPill {
            visible: BatteryState.hasBattery
            anchors.verticalCenter: parent.verticalCenter
            height: Math.max(12, Math.round(BarStyleConfig.barHeight * (16.0 / 30.0)))
            width:  Math.max(20, Math.round(BarStyleConfig.barHeight * (26.0 / 30.0)))
            displayMode: "percentage"
            onClicked: SidePanelConfig.toggle()
        }

        // Reloj modular
        ClockWidget {
            modelData: modelData
        }

        // Píldora de privacidad
        Item {
            visible: PrivacyState.iconCount > 0 || width > 0
            width: PrivacyState.iconCount > 0 ? 7 : 0
            height: 1
            Behavior on width {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
            }
        }

        PrivacyPill {
        }
    }

    // Estado de grabación
    // Movido al singleton RecordingState (consume desde RecordingApplet también).

    // Lógica de privacidad
    // Movida al singleton PrivacyState (consumido por PrivacyApplet también).

    // Estado de batería
    // Movido al singleton BatteryState (consume desde múltiples applets).

    // Workspaces modular
    WorkspacesWidget {
        screenScopeData: screenScope.modelData
        mainBarRef: mainBar
        anchors.verticalCenterOffset: BarStyleConfig.effectiveBarStyle === "bar-curved"
            ? (mainBar._myPosition === "bottom" ? (mainBar.barCurveR / 2) : -(mainBar.barCurveR / 2))
            : (BarStyleConfig.effectiveBarStyle === "floating" ? (mainBar._myPosition === "bottom" ? -(BarStyleConfig.effectiveFloatingMargin / 2) : (BarStyleConfig.effectiveFloatingMargin / 2)) : 0)
    }
    }
}
}
Loader { id: barLoaderA; active: screenScope._aActive; sourceComponent: mainBarComponent }
Loader { id: barLoaderB; active: screenScope._bActive; sourceComponent: mainBarComponent }
}
}
}
