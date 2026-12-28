// Barra de estado multi-borde, multi-estilo y modular por monitor

import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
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

    readonly property bool _anyAutoHide: {
        if (BarStyleConfig.autoHide) return true
        var ovs = BarStyleConfig.monitorOverrides
        if (ovs && typeof ovs === "object") {
            var keys = Object.keys(ovs)
            for (var i = 0; i < keys.length; i++) {
                if (ovs[keys[i]] && ovs[keys[i]].autoHide === true) return true
            }
        }
        return false
    }

    Connections {
        target: HyprlandEvents
        enabled: root._anyAutoHide && !GamemodeService.gamemodeActive
        function onWindowChanged() {
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
        }
    }

    // Poll periódico único (multi-monitor) para detectar movimientos de flotantes solo en modo autohide.
    Timer {
        interval: 1000
        repeat: true
        running: root._anyAutoHide && root._hasAnyFloatingWindow && !GamemodeService.gamemodeActive
        onTriggered: {
            if (Hyprland.refreshToplevels) Hyprland.refreshToplevels()
        }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: screenScope
            required property ShellScreen modelData

            readonly property string _screenName: (modelData && modelData.name) ? modelData.name : ""
            readonly property bool _screenEnabled: BarStyleConfig.isEnabledOnScreen(_screenName, Quickshell.screens)
            readonly property var _screenCfg: BarStyleConfig.effectiveConfigForScreen(_screenName)
            readonly property var _screenLayout: BarStyleConfig.effectiveLayoutForScreen(_screenName)
            readonly property string _effStyle: GamemodeService.gamemodeActive ? "bar" : (_screenCfg.barStyle || BarStyleConfig.effectiveBarStyle)
            readonly property string _effPos: _screenCfg.barPosition || BarStyleConfig.barPosition
            readonly property int _effHeight: _screenCfg.barHeight || BarStyleConfig.barHeight
            readonly property real _effOpacity: GamemodeService.gamemodeActive ? 1.0 : ((_screenCfg.bgOpacity !== undefined) ? _screenCfg.bgOpacity : BarStyleConfig.effectiveBgOpacity)
            readonly property bool _effAutoHide: (_screenCfg.autoHide !== undefined) ? !!_screenCfg.autoHide : BarStyleConfig.autoHide

            readonly property bool _isEditHostScreen: {
                if (!_screenEnabled) return false
                var focused = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : ""
                if (focused !== "" && BarStyleConfig.isEnabledOnScreen(focused, Quickshell.screens)) {
                    return _screenName === focused
                }
                var screens = Quickshell.screens || []
                for (var i = 0; i < screens.length; i++) {
                    if (screens[i] && BarStyleConfig.isEnabledOnScreen(screens[i].name, screens)) {
                        return _screenName === screens[i].name
                    }
                }
                return false
            }

            property bool _hovered: false
            readonly property bool _barShown: !WallpaperConfig.selectorActive && !BarStyleConfig.forceHidden && !_hasFullscreenWindow && (!_effAutoHide || _hovered || BarStyleConfig.editMode || MediaPlayerState.isExpanded || !_anyOverlap)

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
            property bool _ready: false
            property string _settledPos: ""
            property bool _hadPositionChange: false
            property bool _aActive: true
            property bool _bActive: false
            property string _activeSlot: "a"

            function _triggerPositionTransition(nextPos) {
                if (!_ready || !_screenEnabled) return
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
                    var outLoader = (outgoingSlot === "a") ? barLoaderA : barLoaderB
                    if (outLoader.item && !outLoader.item._exiting) {
                        outLoader.item.startExitAnimation()
                    } else {
                        if (outgoingSlot === "a") screenScope._aActive = false
                        else screenScope._bActive = false
                    }
                })
            }

            on_EffPosChanged: _triggerPositionTransition(screenScope._effPos)

            on_ScreenEnabledChanged: {
                if (!_screenEnabled) {
                    autoHideTimer.stop()
                    _hovered = false
                    _aActive = false
                    _bActive = false
                    if (_screenName) {
                        BarStyleConfig.setScreenBarVisibility(_screenName, false)
                        BarStyleConfig.setCenterIslandGeo(_screenName, { valid: false })
                    }
                } else {
                    _settledPos = screenScope._effPos
                    _activeSlot = "a"
                    _aActive = true
                    _bActive = false
                    if (_screenName) {
                        BarStyleConfig.setScreenBarVisibility(_screenName, _isBarVisibleToUser)
                    }
                }
            }

            Timer {
                id: autoHideTimer
                interval: 500
                repeat: false
                onTriggered: screenScope._hovered = false
            }

            // Overlap Controller Modular
            BarOverlapController {
                id: overlapController
                screen: screenScope.modelData
            }

            readonly property bool _hasFullscreenWindow: overlapController.hasFullscreenWindow
            readonly property bool _anyOverlap: overlapController.anyOverlap
            readonly property bool _isBarVisibleToUser: screenScope._screenEnabled && screenScope._barShown && !screenScope._hasFullscreenWindow

            on_IsBarVisibleToUserChanged: {
                if (screenScope._screenName) {
                    BarStyleConfig.setScreenBarVisibility(screenScope._screenName, _isBarVisibleToUser)
                }
            }

            Component.onCompleted: {
                _settledPos = screenScope._effPos
                _ready = true
                if (!_screenEnabled) {
                    _aActive = false
                    _bActive = false
                }
                if (screenScope._screenName) {
                    BarStyleConfig.setScreenBarVisibility(screenScope._screenName, _isBarVisibleToUser)
                }
            }

            Component.onDestruction: {
                if (screenScope._screenName) {
                    BarStyleConfig.setScreenBarVisibility(screenScope._screenName, false)
                    BarStyleConfig.setCenterIslandGeo(screenScope._screenName, { valid: false })
                }
            }

            LazyLoader {
                id: hoverSensorLoader
                active: screenScope._screenEnabled && !screenScope._hasFullscreenWindow && screenScope._effAutoHide && !WallpaperConfig.selectorActive && !BarStyleConfig.forceHidden && !screenScope._barShown

                PanelWindow {
                    screen: screenScope.modelData
                    visible: true
                    anchors.top:    screenScope._effPos !== "bottom"
                    anchors.bottom: screenScope._effPos !== "top"
                    anchors.left:   screenScope._effPos !== "right"
                    anchors.right:  screenScope._effPos !== "left"
                    implicitWidth:  (screenScope._effPos === "left" || screenScope._effPos === "right")
                        ? 2
                        : ((screenScope.modelData && screenScope.modelData.width) ? screenScope.modelData.width : 1920)
                    implicitHeight: (screenScope._effPos === "top" || screenScope._effPos === "bottom")
                        ? 2
                        : ((screenScope.modelData && screenScope.modelData.height) ? screenScope.modelData.height : 1080)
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
            readonly property bool _shouldShowPrivacyDot: screenScope._screenEnabled && BarStyleConfig.privacyDot && PrivacyState.iconCount > 0 && (!screenScope._barShown || screenScope._hasFullscreenWindow)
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
                active: screenScope._screenEnabled && screenScope._privacyActive
                PrivacyDotWindow {
                    screenScopeData: screenScope.modelData
                    barShown: screenScope._barShown
                    hasFullscreenWindow: screenScope._hasFullscreenWindow
                    closing: PrivacyState.iconCount === 0
                }
            }

            // Live Desktop Edit Bar (flotante discreta en el monitor con foco)
            LazyLoader {
                id: editBarLoader
                active: BarStyleConfig.editMode && screenScope._isEditHostScreen

                PanelWindow {
                    id: editBarWin
                    readonly property bool _hasLayoutOverride: !!(screenScope._screenName
                        && BarStyleConfig.monitorOverrides
                        && BarStyleConfig.monitorOverrides[screenScope._screenName]
                        && BarStyleConfig.monitorOverrides[screenScope._screenName].barLayout)
                    readonly property int _dockGap: (DockConfig.dockStyle === "attached" || DockConfig.dockStyle === "panel") ? 0 : DockConfig.effectiveEdgeGap
                    readonly property bool _anchorTop: screenScope._effPos === "bottom"
                    readonly property bool _dockOccupyingSameEdge: !_anchorTop
                        && DockConfig.enabled
                        && !DockConfig.forceHidden
                        && !DockConfig.autoHide
                        && DockConfig.position === "bottom"
                    readonly property int _bottomMarginVal: _dockOccupyingSameEdge
                        ? (_dockGap + DockConfig.iconSize + 24 + Math.max(8, HyprlandConfig.gapsOut))
                        : _dockGap
                    screen: screenScope.modelData
                    visible: true
                    exclusionMode: ExclusionMode.Ignore
                    WlrLayershell.layer: WlrLayer.Overlay
                    WlrLayershell.namespace: "bar_edit_toolbar"
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    anchors.bottom: !_anchorTop
                    anchors.top: _anchorTop
                    anchors.left: DockConfig.alignment === "start"
                    anchors.right: DockConfig.alignment === "end"
                    WlrLayershell.margins.bottom: !_anchorTop ? _bottomMarginVal : 0
                    WlrLayershell.margins.top: _anchorTop ? Math.max(HyprlandConfig.gapsOut, _dockGap) : 0
                    WlrLayershell.margins.left: DockConfig.alignment === "start" ? _dockGap : 0
                    WlrLayershell.margins.right: DockConfig.alignment === "end" ? _dockGap : 0
                    color: "transparent"
                    implicitWidth: editBarCard.implicitWidth
                    implicitHeight: editBarCard.implicitHeight
                    mask: Region { item: editBarCard }

                    Rectangle {
                        id: editBarCard
                        anchors.centerIn: parent
                        implicitWidth: editRow.implicitWidth + 24
                        implicitHeight: editRow.implicitHeight + 16
                        radius: DockConfig.dockStyle === "panel" ? 0 : DockConfig.radius
                        color: Qt.hsva(
                            Theme.surface.hsvHue,
                            Math.min(1, Theme.surface.hsvSaturation * 1.05),
                            Math.min(1, Theme.surface.hsvValue + 0.1),
                            GamemodeService.gamemodeActive ? 1.0 : DockConfig.bgOpacity
                        )
                        border.width: DockConfig.borderEnabled ? DockConfig.borderWidth : 1
                        border.color: DockConfig.borderEnabled ? Theme.accent : Theme.tint(Theme.text, 0.14)

                        Row {
                            id: editRow
                            anchors.centerIn: parent
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: editBarWin._hasLayoutOverride
                                    ? (I18n.t("bar.edit.toolbar_title", "Edición de barra") + " · " + screenScope._screenName)
                                    : I18n.t("bar.edit.toolbar_title", "Edición de barra")
                                font.family: Theme.fontFamilyDisplay
                                font.pixelSize: Theme.fontSizeBodySecondary
                                font.weight: Font.Medium
                                color: editBarWin._hasLayoutOverride ? Theme.accent : Theme.muted
                            }

                            QsButton {
                                size: "sm"
                                variant: "danger"
                                visible: BarStyleConfig.selectedEditWidgetId !== ""
                                enabled: !editBarWin._hasLayoutOverride
                                text: I18n.t("bar.edit.remove", "Quitar")
                                onClicked: {
                                    if (editBarWin._hasLayoutOverride) return
                                    var selId = BarStyleConfig.selectedEditWidgetId
                                    if (!selId) return
                                    var layout = BarStyleConfig.effectiveLayoutForScreen(screenScope._screenName)
                                    if (!layout) return
                                    var zones = ["left", "center", "right"]
                                    for (var z = 0; z < zones.length; z++) {
                                        var arr = layout[zones[z]]
                                        if (!Array.isArray(arr)) continue
                                        for (var i = 0; i < arr.length; i++) {
                                            if (arr[i] && arr[i].id === selId) {
                                                BarStyleConfig.removeWidget(zones[z], i)
                                                return
                                            }
                                        }
                                    }
                                }
                            }

                            QsButton {
                                size: "sm"
                                variant: "secondary"
                                text: I18n.t("bar.edit.add_widget", "+ Widget")
                                onClicked: ConfigAppState.select("bar")
                            }

                            QsButton {
                                size: "sm"
                                variant: "ghost"
                                text: I18n.t("bar.edit.reset", "Restaurar")
                                onClicked: BarStyleConfig.resetLayout()
                            }

                            QsButton {
                                size: "sm"
                                variant: "primary"
                                text: I18n.t("bar.edit.done", "Listo")
                                onClicked: BarStyleConfig.editMode = false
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
                    visible: screenScope._screenEnabled && (mainBar._everShownNormal || !screenScope._hasFullscreenWindow) && (mainBar._entered || mainBar._exiting)

                    // Snapshot de posición al instanciar — nunca cambia. Permite que vieja y nueva
                    // barra coexistan ancladas a bordes opuestos durante la transición.
                    property string _myPosition: "top"
                    property bool   _exiting:    false
                    property bool   _destroyed:  false
                    property bool   _geoReportQueued: false
                    // Evita remapeos/slide en cambios de WS fullscreen -> normal con autoHide=false,
                    // pero mantiene la surface desmapeada si se recargó ya dentro de fullscreen (fix OSD).
                    property bool   _everShownNormal: false

                    // Referencias y estado de drag-and-drop en modo edición
                    readonly property int _effHeight: screenScope._effHeight
                    readonly property Item barContentAreaRef: barContentArea
                    readonly property Item leftZoneBoxRef: leftZoneBox
                    readonly property Item centerZoneBoxRef: centerZoneBox
                    readonly property Item rightZoneBoxRef: rightZoneBox
                    readonly property Item leftGridRef: leftGrid
                    readonly property Item centerGridRef: centerGrid
                    readonly property Item rightGridRef: rightGrid

                    property string _dragSourceZone: ""
                    property int    _dragSourceIndex: -1
                    property string _dragWidgetId: ""
                    property string _dragHoverZone: ""
                    property int    _dragHoverIndex: -1
                    property real   _dragInsertCoord: -1

                    function beginDrag(zoneName, zoneIndex, widgetId) {
                        _dragSourceZone = zoneName || ""
                        _dragSourceIndex = (zoneIndex !== undefined && zoneIndex !== null) ? zoneIndex : -1
                        _dragWidgetId = widgetId || ""
                    }

                    function endDrag() {
                        _dragSourceZone = ""
                        _dragSourceIndex = -1
                        _dragWidgetId = ""
                        _dragHoverZone = ""
                        _dragHoverIndex = -1
                        _dragInsertCoord = -1
                    }

                    function _zoneStart(box) {
                        return mainBar.isHorizontal ? box.x : box.y
                    }

                    function _zoneEnd(box) {
                        return mainBar.isHorizontal ? (box.x + box.width) : (box.y + box.height)
                    }

                    function resolveDropTarget(cx, cy) {
                        var coord = mainBar.isHorizontal ? cx : cy
                        var lEnd   = _zoneEnd(leftZoneBox)
                        var cStart = _zoneStart(centerZoneBox)
                        var cEnd   = _zoneEnd(centerZoneBox)
                        var rStart = _zoneStart(rightZoneBox)

                        var targetZone = "center"
                        if (coord >= cStart && coord <= cEnd) {
                            targetZone = "center"
                        } else if (coord <= lEnd) {
                            targetZone = "left"
                        } else if (coord >= rStart) {
                            targetZone = "right"
                        } else if (coord < cStart) {
                            var midLC = (lEnd + cStart) / 2.0
                            targetZone = (coord < midLC) ? "left" : "center"
                        } else {
                            var midCR = (cEnd + rStart) / 2.0
                            targetZone = (coord <= midCR) ? "center" : "right"
                        }

                        var targetGrid = (targetZone === "left") ? leftGrid : ((targetZone === "right") ? rightGrid : centerGrid)
                        var targetBox  = (targetZone === "left") ? leftZoneBox : ((targetZone === "right") ? rightZoneBox : centerZoneBox)

                        var slots = []
                        var ch = targetGrid.children || []
                        for (var i = 0; i < ch.length; i++) {
                            var c = ch[i]
                            if (!c || !("_isSlotShown" in c) || !c._isSlotShown) continue
                            if (targetZone === _dragSourceZone && _dragWidgetId !== "" && c.widgetId === _dragWidgetId) continue
                            slots.push(c)
                        }
                        slots.sort(function(a, b) { return a.zoneIndex - b.zoneIndex })

                        var targetIndex = 0
                        for (var j = 0; j < slots.length; j++) {
                            var s = slots[j]
                            var contentCx = (!s.isVertical ? s._effectiveLeadGap : 0) + (s._contentW / 2.0)
                            var contentCy = (s.isVertical ? s._effectiveLeadGap : 0) + (s._contentH / 2.0)
                            var centerPt = s.mapToItem(barContentArea, contentCx, contentCy)
                            var mid = mainBar.isHorizontal ? centerPt.x : centerPt.y
                            if (coord >= mid) {
                                targetIndex++
                            } else {
                                break
                            }
                        }

                        var insertCoord = -1
                        if (slots.length === 0) {
                            insertCoord = (_zoneStart(targetBox) + _zoneEnd(targetBox)) / 2.0
                        } else if (targetIndex === 0) {
                            var firstSlot = slots[0]
                            var fOffX = !firstSlot.isVertical ? firstSlot._effectiveLeadGap : 0
                            var fOffY = firstSlot.isVertical ? firstSlot._effectiveLeadGap : 0
                            var fPt = firstSlot.mapToItem(barContentArea, fOffX, fOffY)
                            insertCoord = (mainBar.isHorizontal ? fPt.x : fPt.y) - 2
                        } else if (targetIndex >= slots.length) {
                            var lastSlot = slots[slots.length - 1]
                            var lEndX = (!lastSlot.isVertical ? lastSlot._effectiveLeadGap : 0) + lastSlot._contentW
                            var lEndY = (lastSlot.isVertical ? lastSlot._effectiveLeadGap : 0) + lastSlot._contentH
                            var lPt = lastSlot.mapToItem(barContentArea, lEndX, lEndY)
                            insertCoord = (mainBar.isHorizontal ? lPt.x : lPt.y) + 2
                        } else {
                            var prevSlot = slots[targetIndex - 1]
                            var nextSlot = slots[targetIndex]
                            var pEndX = (!prevSlot.isVertical ? prevSlot._effectiveLeadGap : 0) + prevSlot._contentW
                            var pEndY = (prevSlot.isVertical ? prevSlot._effectiveLeadGap : 0) + prevSlot._contentH
                            var pPt = prevSlot.mapToItem(barContentArea, pEndX, pEndY)
                            var nOffX = !nextSlot.isVertical ? nextSlot._effectiveLeadGap : 0
                            var nOffY = nextSlot.isVertical ? nextSlot._effectiveLeadGap : 0
                            var nPt = nextSlot.mapToItem(barContentArea, nOffX, nOffY)
                            insertCoord = ((mainBar.isHorizontal ? pPt.x : pPt.y) + (mainBar.isHorizontal ? nPt.x : nPt.y)) / 2.0
                        }

                        return { zone: targetZone, index: targetIndex, insertCoord: insertCoord }
                    }

                    function updateDragTarget(cx, cy) {
                        var res = resolveDropTarget(cx, cy)
                        if (_dragHoverZone !== res.zone) _dragHoverZone = res.zone
                        if (_dragHoverIndex !== res.index) _dragHoverIndex = res.index
                        if (_dragInsertCoord !== res.insertCoord) _dragInsertCoord = res.insertCoord
                    }

                    function _scheduleCenterGeoReport() {
                        if (_destroyed || _geoReportQueued) return
                        _geoReportQueued = true
                        Qt.callLater(mainBar._flushCenterGeoReport)
                    }

                    function _flushCenterGeoReport() {
                        _geoReportQueued = false
                        if (_destroyed || !screenScope || !screenScope._screenName) return
                        if (mainBar._exiting && screenScope._aActive && screenScope._bActive) return
                        var valid = mainBar._entered
                            && !mainBar._exiting
                            && mainBar.isHorizontal
                            && screenScope._isBarVisibleToUser
                            && !BarStyleConfig.editMode
                            && (centerZoneBox._isIslands || centerZoneBox._isDynIsland)
                            && centerZoneBox._hasContent
                            && centerZoneBox.width > 0
                            && centerZoneBox.height > 0
                        if (!valid) {
                            BarStyleConfig.setCenterIslandGeo(screenScope._screenName, { valid: false })
                            return
                        }
                        var pos = centerZoneBox.mapToItem(null, 0, 0)
                        var scrH = (screenScope.modelData && screenScope.modelData.height > 0) ? screenScope.modelData.height : 1080
                        var sx = Math.round(pos.x)
                        var sy = Math.round(mainBar._myPosition === "bottom" ? (scrH - mainBar.height + pos.y) : pos.y)
                        var bgCol = mainBar.computedIslandBgColor
                        var bWidth = BarStyleConfig.borderEnabled ? BarStyleConfig.borderWidth : 0
                        var bCol = BarStyleConfig.borderEnabled ? mainBar._borderColor1 : "transparent"
                        if (centerZoneBox._autoDynamicIsland) {
                            var darkSurface = Theme.elevatedSurface(Theme.surface, 0.04, -0.10, 1.0)
                            bgCol = Theme.tint(darkSurface, Math.max(0.78, BarStyleConfig.effectiveIslandOpacity))
                        }
                        BarStyleConfig.setCenterIslandGeo(screenScope._screenName, {
                            valid: true,
                            x: sx,
                            y: sy,
                            width: Math.round(centerZoneBox.width),
                            height: Math.round(centerZoneBox.height),
                            radius: Math.round(centerZoneBox.radius),
                            bgColor: bgCol,
                            borderWidth: bWidth,
                            borderColor: bCol
                        })
                    }

                    onHeightChanged: mainBar._scheduleCenterGeoReport()
                    on_EnteredChanged: mainBar._scheduleCenterGeoReport()
                    on_ExitingChanged: {
                        Qt.callLater(mainBar._applyExclusiveZone)
                        mainBar._scheduleCenterGeoReport()
                    }
                    onComputedIslandBgColorChanged: mainBar._scheduleCenterGeoReport()
                    on_BorderColor1Changed: mainBar._scheduleCenterGeoReport()

                    readonly property bool isHorizontal: _myPosition === "top" || _myPosition === "bottom"

                    anchors.top:    _myPosition === "top"    || !isHorizontal
                    anchors.bottom: _myPosition === "bottom" || !isHorizontal
                    anchors.left:   _myPosition === "left"   || isHorizontal
                    anchors.right:  _myPosition === "right"  || isHorizontal

                    readonly property bool _isFloatingStyle: screenScope._effStyle === "floating"
                        || screenScope._effStyle === "islands"
                        || screenScope._effStyle === "dynamic-island"

                    readonly property bool _isSplitInputMask: screenScope._effStyle === "islands"
                        || screenScope._effStyle === "dynamic-island"

                    readonly property int calculatedExclusiveZone: {
                        if (!screenScope._screenEnabled || _exiting) return 0
                        if (WallpaperConfig.selectorActive || BarStyleConfig.forceHidden) return 0
                        if (!mainBar._everShownNormal && screenScope._hasFullscreenWindow) return 0
                        return BarStyleConfig.exclusionZoneFor(screenScope._effStyle, screenScope._effHeight, screenScope._effAutoHide)
                    }

                    readonly property int barCurveR: Math.min(60, Math.max(0, HyprlandConfig.rounding + Math.max(0, HyprlandConfig.gapsOut)))

                    readonly property int _visualBarThickness: screenScope._effStyle === "bar-curved"
                        ? (screenScope._effHeight + barCurveR)
                        : (_isFloatingStyle ? (screenScope._effHeight + BarStyleConfig.effectiveFloatingMargin) : screenScope._effHeight)

                    readonly property int _surfaceExtent: _isFloatingStyle
                        ? (screenScope._effHeight + BarStyleConfig.effectiveFloatingMargin + 8)
                        : _visualBarThickness

                    implicitWidth: isHorizontal
                        ? ((modelData && modelData.width) ? modelData.width : 1920)
                        : _surfaceExtent
                    implicitHeight: isHorizontal
                        ? _surfaceExtent
                        : ((modelData && modelData.height) ? modelData.height : 1080)

                    readonly property real _offscreenTarget: -(_visualBarThickness + (_isFloatingStyle ? (BarStyleConfig.effectiveFloatingMargin * 2 + 12) : 12))

                    WlrLayershell.namespace: "status_bar"
                    WlrLayershell.margins.top:    0
                    WlrLayershell.margins.bottom: 0
                    WlrLayershell.margins.left:   0
                    WlrLayershell.margins.right:  0
                    color: "transparent"

                    readonly property bool _barInputVisible: screenScope._screenEnabled
                        && !screenScope._hasFullscreenWindow
                        && screenScope._barShown
                        && !mainBar._exiting
                        && !WallpaperConfig.selectorActive
                        && !WallpaperConfig.selectorExiting
                        && !BarStyleConfig.forceHidden

                    mask: Region {
                        item: ((!mainBar._isSplitInputMask || BarStyleConfig.editMode) && mainBar._barInputVisible) ? barInputRegion : null
                        Region { item: (mainBar._isSplitInputMask && !BarStyleConfig.editMode && mainBar._barInputVisible && leftZoneBox._hasContent) ? leftZoneBox : null }
                        Region { item: (mainBar._isSplitInputMask && !BarStyleConfig.editMode && mainBar._barInputVisible && centerZoneBox._hasContent) ? centerZoneBox : null }
                        Region { item: (mainBar._isSplitInputMask && !BarStyleConfig.editMode && mainBar._barInputVisible && rightZoneBox._hasContent) ? rightZoneBox : null }
                    }

                    Item {
                        id: barInputRegion
                        x: barRenderContainer ? (barRenderContainer.x + barRenderContainer.renderOffsetX) : 0
                        y: barRenderContainer ? (barRenderContainer.y + barRenderContainer.renderOffsetY) : 0
                        width: mainBar._barInputVisible
                            ? (mainBar.isHorizontal ? mainBar.width : (barRenderContainer ? barRenderContainer.width : mainBar.width))
                            : 0
                        height: mainBar._barInputVisible
                            ? (mainBar.isHorizontal ? (barRenderContainer ? barRenderContainer.height : mainBar.height) : mainBar.height)
                            : 0
                    }

                    property real _slideMargin: (WallpaperConfig.selectorActive || WallpaperConfig.selectorExiting || BarStyleConfig.forceHidden || (screenScope._effAutoHide && !screenScope._barShown)) ? _offscreenTarget : 0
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
                    property real _hiddenFactor: 1.0
                    readonly property real _posOffset: _offscreenTarget * _hiddenFactor
                    property bool _entered: false

                    function triggerEntry() {
                        if (_entered || _exiting) return
                        _entered = true
                        _myPosition = screenScope._effPos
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

                    onCalculatedExclusiveZoneChanged: Qt.callLater(mainBar._applyExclusiveZone)
                    onVisibleChanged: {
                        if (visible) Qt.callLater(mainBar._applyExclusiveZone)
                    }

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
                        function onEffectiveIslandRadiusChanged()   { Qt.callLater(mainBar._applyExclusiveZone); mainBar._scheduleCenterGeoReport() }
                        function onEffectiveIslandSpacingChanged()  { Qt.callLater(mainBar._applyExclusiveZone) }
                        function onBarStyleChanged()                { Qt.callLater(mainBar._applyExclusiveZone) }
                        function onEffectiveBarStyleChanged()       { Qt.callLater(mainBar._applyExclusiveZone) }
                        function onEditModeChanged()                { mainBar._scheduleCenterGeoReport() }
                        function onBorderEnabledChanged()           { mainBar._scheduleCenterGeoReport() }
                        function onBorderWidthChanged()             { mainBar._scheduleCenterGeoReport() }
                        function onEffectiveIslandOpacityChanged()  { mainBar._scheduleCenterGeoReport() }
                    }

                    Connections {
                        target: screenScope
                        function on_IsBarVisibleToUserChanged() { mainBar._scheduleCenterGeoReport() }
                        function on_EffStyleChanged()           { mainBar._scheduleCenterGeoReport() }
                        function on_HasFullscreenWindowChanged() {
                            if (!screenScope._hasFullscreenWindow && !mainBar._everShownNormal) {
                                mainBar._everShownNormal = true
                            }
                        }
                    }

                    Connections {
                        target: HyprlandConfig
                        function onGapsOutChanged() { Qt.callLater(mainBar._applyExclusiveZone) }
                    }

                    Component.onCompleted: {
                        _myPosition = screenScope._effPos
                        _everShownNormal = !screenScope._hasFullscreenWindow
                        _applyExclusiveZone()
                        if (screenScope._hadPositionChange) {
                            triggerEntry()
                        } else if (BarStyleConfig.loaded) {
                            entrySettleTimer.restart()
                        } else {
                            entryFallbackTimer.start()
                        }
                        mainBar._scheduleCenterGeoReport()
                    }

                    Component.onDestruction: {
                        mainBar._destroyed = true
                        entrySettleTimer.stop()
                        entryFallbackTimer.stop()
                        if (!mainBar._exiting && screenScope && screenScope._screenName) {
                            BarStyleConfig.setCenterIslandGeo(screenScope._screenName, { valid: false })
                        }
                    }

                    readonly property string barEffectiveStyle: screenScope._effStyle
                    readonly property int _barContentThickness: isHorizontal ? barContentArea.height : barContentArea.width
                    readonly property int barSideMargin: mainBar._isFloatingStyle
                        ? ((screenScope._effStyle === "floating")
                            ? (BarStyleConfig.barSidePadding + Math.max(0, BarStyleConfig.effectiveFloatingRadius - 10))
                            : BarStyleConfig.barSidePadding)
                        : BarStyleConfig.barSidePadding
                    readonly property int islandSidePadding: BarStyleConfig.barSidePadding + Math.max(0, BarStyleConfig.effectiveIslandRadius - 10)

                    readonly property color _elevatedBg: Theme.elevatedSurface(Theme.surface, 0.10, -0.06, 1.0)
                    property color computedBgColor: Theme.tint(_elevatedBg, screenScope._effOpacity)
                    property color computedIslandBgColor: Theme.tint(_elevatedBg, BarStyleConfig.effectiveIslandOpacity)

                    readonly property bool _barBorderIsGradient: BarStyleConfig.borderEnabled
                        && BarStyleConfig.borderGradientEnabled
                        && BarStyleConfig.borderColorMode !== "ambient"

                    readonly property bool _showSpecular: BarStyleConfig.borderEnabled
                        && BarStyleConfig.borderColorMode === "ambient"
                        && BarStyleConfig.specularHighlight

                    function _resolveBorderColor(customColor, accentColor) {
                        if (!BarStyleConfig.borderEnabled) return "transparent"
                        var mode = BarStyleConfig.borderColorMode || "ambient"
                        if (mode === "custom") return customColor
                        if (mode === "accent") {
                            var a = Theme.isDark ? 0.55 : 0.65
                            return Qt.rgba(accentColor.r, accentColor.g, accentColor.b, a)
                        }
                        var baseH = Math.max(0, Theme.accent.hsvHue)
                        var baseS = Math.max(0.08, Math.min(0.35, Theme.accent.hsvSaturation))
                        var baseV = Theme.isDark ? 0.85 : 0.92
                        var baseA = Theme.isDark ? 0.22 : 0.35
                        return Qt.hsva(baseH, baseS, baseV, baseA)
                    }

                    readonly property color _borderColor1: _resolveBorderColor(BarStyleConfig.customBorderColor, Theme.accent)
                    readonly property color _borderColor2: _resolveBorderColor(BarStyleConfig.customBorderColor2, Theme.color2)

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
                        id: barMediaRef
                        visible: false

                        property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)
                        readonly property bool hasCover: player !== null && (player.trackArtUrl || "") !== ""
                    }

                    Component {
                        id: capsuleBorderDecorComponent

                        Item {
                            id: decorRoot
                            anchors.fill: parent
                            property real targetRadius: 0
                            property bool isHorizontal: true
                            property bool isGradient: false
                            property bool showSpecular: false
                            property color borderColor1: "transparent"
                            property color borderColor2: "transparent"
                            property int borderWidth: 1
                            property int gradientAngle: 90

                            readonly property real _gradAngleRad: ((gradientAngle !== undefined ? gradientAngle : 90) % 360) * Math.PI / 180.0
                            readonly property real _gradUx: Math.cos(_gradAngleRad)
                            readonly property real _gradUy: Math.sin(_gradAngleRad)

                            Shape {
                                anchors.fill: parent
                                visible: decorRoot.isGradient && decorRoot.width > 0 && decorRoot.height > 0

                                ShapePath {
                                    strokeWidth: 0
                                    strokeColor: "transparent"
                                    fillRule: ShapePath.OddEvenFill
                                    fillGradient: LinearGradient {
                                        x1: (decorRoot.width / 2.0) - decorRoot._gradUx * (decorRoot.width / 2.0)
                                        y1: (decorRoot.height / 2.0) - decorRoot._gradUy * (decorRoot.height / 2.0)
                                        x2: (decorRoot.width / 2.0) + decorRoot._gradUx * (decorRoot.width / 2.0)
                                        y2: (decorRoot.height / 2.0) + decorRoot._gradUy * (decorRoot.height / 2.0)
                                        GradientStop { position: 0.0; color: decorRoot.borderColor1 }
                                        GradientStop { position: 1.0; color: decorRoot.borderColor2 }
                                    }
                                    PathRectangle {
                                        x: 0; y: 0
                                        width: decorRoot.width
                                        height: decorRoot.height
                                        radius: decorRoot.targetRadius
                                    }
                                    PathRectangle {
                                        x: decorRoot.borderWidth
                                        y: decorRoot.borderWidth
                                        width: Math.max(0, decorRoot.width - 2 * decorRoot.borderWidth)
                                        height: Math.max(0, decorRoot.height - 2 * decorRoot.borderWidth)
                                        radius: Math.max(0, decorRoot.targetRadius - decorRoot.borderWidth)
                                    }
                                }
                            }

                            Rectangle {
                                id: specularLine
                                visible: decorRoot.showSpecular
                                    && (decorRoot.isHorizontal ? (decorRoot.width > 0) : (decorRoot.height > 0))
                                z: 2

                                anchors.top: parent.top
                                anchors.bottom: decorRoot.isHorizontal ? undefined : parent.bottom
                                anchors.left: parent.left
                                anchors.right: decorRoot.isHorizontal ? parent.right : undefined

                                anchors.leftMargin: decorRoot.isHorizontal ? (decorRoot.targetRadius > 0 ? Math.max(12, decorRoot.targetRadius) : 0) : 0
                                anchors.rightMargin: decorRoot.isHorizontal ? (decorRoot.targetRadius > 0 ? Math.max(12, decorRoot.targetRadius) : 0) : 0
                                anchors.topMargin: !decorRoot.isHorizontal ? (decorRoot.targetRadius > 0 ? Math.max(12, decorRoot.targetRadius) : 0) : 0
                                anchors.bottomMargin: !decorRoot.isHorizontal ? (decorRoot.targetRadius > 0 ? Math.max(12, decorRoot.targetRadius) : 0) : 0

                                height: decorRoot.isHorizontal ? 1 : undefined
                                width: !decorRoot.isHorizontal ? 1 : undefined

                                readonly property color _highlightColor: Qt.rgba(1.0, 1.0, 1.0, Theme.isDark ? 0.34 : 0.52)

                                gradient: Gradient {
                                    orientation: decorRoot.isHorizontal ? Gradient.Horizontal : Gradient.Vertical
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 0.12; color: specularLine._highlightColor }
                                    GradientStop { position: 0.88; color: specularLine._highlightColor }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                            }
                        }
                    }

                    // Contenedor de renderizado visual con transform gpu
                    Item {
                        id: barRenderContainer
                        x: mainBar.isHorizontal
                            ? 0
                            : (mainBar._myPosition === "right" ? (mainBar.width - mainBar._visualBarThickness) : 0)
                        y: mainBar.isHorizontal
                            ? (mainBar._myPosition === "bottom" ? (mainBar.height - mainBar._visualBarThickness) : 0)
                            : 0
                        width: mainBar.isHorizontal ? mainBar.width : mainBar._visualBarThickness
                        height: mainBar.isHorizontal ? mainBar._visualBarThickness : mainBar.height

                        readonly property real _combinedSlide: mainBar._slideMargin + mainBar._posOffset
                        readonly property real renderOffsetX: mainBar.isHorizontal
                            ? 0
                            : (mainBar._myPosition === "left" ? _combinedSlide : -_combinedSlide)
                        readonly property real renderOffsetY: mainBar.isHorizontal
                            ? (mainBar._myPosition === "top" ? _combinedSlide : -_combinedSlide)
                            : 0

                        onRenderOffsetXChanged: mainBar._scheduleCenterGeoReport()
                        onRenderOffsetYChanged: mainBar._scheduleCenterGeoReport()

                        transform: Translate {
                            x: barRenderContainer.renderOffsetX
                            y: barRenderContainer.renderOffsetY
                        }

                        // 1. ESTILO "bar" (rectángulo completo + borde opcional)
                        Rectangle {
                            id: standardBarBg
                            anchors.fill: parent
                            opacity: screenScope._effStyle === "bar" ? 1.0 : 0.0
                            visible: opacity > 0.005
                            color: mainBar.computedBgColor
                            border.width: BarStyleConfig.borderEnabled ? BarStyleConfig.borderWidth : 0
                            border.color: mainBar._borderColor1
                            z: -2
                            Behavior on opacity {
                                enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                            }
                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 200; easing.type: Easing.InOutQuad }
                            }
                        }

                        // 2. ESTILO "bar-curved" (CurvedBarBackground)
                        CurvedBarBackground {
                            id: curvedBgCanvas
                            anchors.fill: parent
                            opacity: screenScope._effStyle === "bar-curved" ? 1.0 : 0.0
                            visible: opacity > 0.005
                            z: -2
                            bgColor: mainBar.computedBgColor
                            curveR: mainBar.barCurveR
                            barHeight: mainBar._effHeight
                            barPosition: mainBar._myPosition
                            Behavior on opacity {
                                enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                            }
                        }

                        // Área útil de contenido de la barra (mismo tamaño para floating, islands y dynamic-island)
                        Item {
                            id: barContentArea
                            readonly property int _fm: BarStyleConfig.effectiveFloatingMargin
                            x: {
                                if (screenScope._effStyle === "bar-curved" && mainBar._myPosition === "right")
                                    return mainBar.barCurveR
                                if (mainBar._isFloatingStyle) {
                                    if (mainBar.isHorizontal) return _fm * 1.5
                                    return mainBar._myPosition === "right" ? 0 : _fm
                                }
                                return 0
                            }
                            y: {
                                if (screenScope._effStyle === "bar-curved" && mainBar._myPosition === "bottom")
                                    return mainBar.barCurveR
                                if (mainBar._isFloatingStyle) {
                                    if (!mainBar.isHorizontal) return _fm * 1.5
                                    return mainBar._myPosition === "bottom" ? 0 : _fm
                                }
                                return 0
                            }
                            width: {
                                if (mainBar.isHorizontal) {
                                    return Math.max(0, barRenderContainer.width - (mainBar._isFloatingStyle ? _fm * 3 : 0))
                                }
                                return screenScope._effHeight
                            }
                            height: {
                                if (!mainBar.isHorizontal) {
                                    return Math.max(0, barRenderContainer.height - (mainBar._isFloatingStyle ? _fm * 3 : 0))
                                }
                                return screenScope._effHeight
                            }

                            Behavior on x {
                                enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                            }
                            Behavior on y {
                                enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                            }
                            onXChanged: mainBar._scheduleCenterGeoReport()
                            onYChanged: mainBar._scheduleCenterGeoReport()

                            // 3. ESTILO "floating" (tarjeta flotante + borde sólido/gradiente + specularHighlight)
                            Rectangle {
                                id: floatingBgRect
                                opacity: screenScope._effStyle === "floating" ? 1.0 : 0.0
                                visible: opacity > 0.005
                                anchors.fill: parent
                                radius: BarStyleConfig.effectiveFloatingRadius
                                color: mainBar.computedBgColor
                                border.width: (BarStyleConfig.borderEnabled && !mainBar._barBorderIsGradient) ? BarStyleConfig.borderWidth : 0
                                border.color: mainBar._borderColor1
                                z: -1

                                Behavior on opacity {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                }

                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 200; easing.type: Easing.InOutQuad }
                                }

                                Behavior on radius {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                }

                                Loader {
                                    anchors.fill: parent
                                    active: floatingBgRect.visible && (mainBar._barBorderIsGradient || mainBar._showSpecular)
                                    sourceComponent: capsuleBorderDecorComponent
                                    onLoaded: {
                                        if (!item) return
                                        item.targetRadius = Qt.binding(() => floatingBgRect.radius)
                                        item.isHorizontal = Qt.binding(() => mainBar.isHorizontal)
                                        item.isGradient = Qt.binding(() => mainBar._barBorderIsGradient)
                                        item.showSpecular = Qt.binding(() => mainBar._showSpecular)
                                        item.borderColor1 = Qt.binding(() => mainBar._borderColor1)
                                        item.borderColor2 = Qt.binding(() => mainBar._borderColor2)
                                        item.borderWidth = Qt.binding(() => BarStyleConfig.borderWidth)
                                        item.gradientAngle = Qt.binding(() => BarStyleConfig.borderGradientAngle)
                                    }
                                }
                            }

                            // 4 & 5. ZONAS DINÁMICAS (left, center, right) con cápsulas para "islands" y "dynamic-island"
                            Rectangle {
                                id: leftZoneBox
                                readonly property bool _isIslands: screenScope._effStyle === "islands"
                                readonly property bool _isDynIsland: screenScope._effStyle === "dynamic-island"
                                readonly property bool _hasContent: leftGrid.implicitWidth > 0 && leftGrid.implicitHeight > 0
                                readonly property int _pad: (_isIslands || _isDynIsland) ? mainBar.islandSidePadding : 0
                                readonly property bool _showCapsule: (_isIslands || _isDynIsland) && (_hasContent || BarStyleConfig.editMode)
                                readonly property bool _isDragTarget: BarStyleConfig.editMode && mainBar._dragHoverZone === "left"
                                readonly property int _rawW: _hasContent ? (leftGrid.implicitWidth + _pad * 2) : (BarStyleConfig.editMode ? 24 : 0)
                                readonly property int _rawH: _hasContent ? (leftGrid.implicitHeight + _pad * 2) : (BarStyleConfig.editMode ? 24 : 0)
                                readonly property int _maxSideH: barContentArea.width > 0
                                    ? Math.max(24, Math.floor((barContentArea.width - centerZoneBox.width) / 2) - BarStyleConfig.effectiveIslandSpacing)
                                    : _rawW
                                readonly property int _maxSideV: barContentArea.height > 0
                                    ? Math.max(24, Math.floor((barContentArea.height - centerZoneBox.height) / 2) - BarStyleConfig.effectiveIslandSpacing)
                                    : _rawH

                                // Nunca ocultar la zona completa en modos continuos ni antes del layout inicial (evita deadlock de Grid)
                                visible: true
                                z: (BarStyleConfig.editMode && mainBar._dragSourceZone === "left") ? 20 : 0
                                clip: (_isIslands || _isDynIsland) && !BarStyleConfig.editMode

                                anchors.left: mainBar.isHorizontal ? parent.left : undefined
                                anchors.leftMargin: mainBar.isHorizontal ? ((_isIslands || _isDynIsland) ? 0 : mainBar.barSideMargin) : 0
                                anchors.verticalCenter: mainBar.isHorizontal ? parent.verticalCenter : undefined

                                anchors.top: !mainBar.isHorizontal ? parent.top : undefined
                                anchors.topMargin: !mainBar.isHorizontal ? ((_isIslands || _isDynIsland) ? 0 : mainBar.barSideMargin) : 0
                                anchors.horizontalCenter: !mainBar.isHorizontal ? parent.horizontalCenter : undefined

                                width: mainBar.isHorizontal
                                    ? ((_isIslands || _isDynIsland) ? Math.min(_rawW, _maxSideH) : _rawW)
                                    : barContentArea.width
                                height: mainBar.isHorizontal
                                    ? barContentArea.height
                                    : ((_isIslands || _isDynIsland) ? Math.min(_rawH, _maxSideV) : _rawH)

                                radius: (_isIslands || _isDynIsland)
                                    ? Math.min(Math.min(width, height) / 2, BarStyleConfig.effectiveIslandRadius)
                                    : 0

                                color: !_showCapsule
                                    ? "transparent"
                                    : mainBar.computedIslandBgColor

                                border.width: ((_isIslands || _isDynIsland) && _showCapsule && BarStyleConfig.borderEnabled && !mainBar._barBorderIsGradient) ? BarStyleConfig.borderWidth : 0
                                border.color: mainBar._borderColor1

                                Behavior on width {
                                    enabled: mainBar._entered && mainBar._isFloatingStyle && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
                                }
                                Behavior on height {
                                    enabled: mainBar._entered && mainBar._isFloatingStyle && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
                                }
                                Behavior on anchors.leftMargin {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                }
                                Behavior on anchors.topMargin {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                }
                                Behavior on radius {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
                                }

                                Loader {
                                    anchors.fill: parent
                                    active: leftZoneBox._showCapsule && (mainBar._barBorderIsGradient || mainBar._showSpecular)
                                    sourceComponent: capsuleBorderDecorComponent
                                    onLoaded: {
                                        if (!item) return
                                        item.targetRadius = Qt.binding(() => leftZoneBox.radius)
                                        item.isHorizontal = Qt.binding(() => mainBar.isHorizontal)
                                        item.isGradient = Qt.binding(() => mainBar._barBorderIsGradient)
                                        item.showSpecular = Qt.binding(() => mainBar._showSpecular)
                                        item.borderColor1 = Qt.binding(() => mainBar._borderColor1)
                                        item.borderColor2 = Qt.binding(() => mainBar._borderColor2)
                                        item.borderWidth = Qt.binding(() => BarStyleConfig.borderWidth)
                                        item.gradientAngle = Qt.binding(() => BarStyleConfig.borderGradientAngle)
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    z: 80
                                    visible: BarStyleConfig.editMode && (leftZoneBox._isDragTarget || !leftZoneBox._hasContent)
                                    radius: leftZoneBox.radius > 0 ? leftZoneBox.radius : 6
                                    color: leftZoneBox._isDragTarget
                                        ? Theme.tint(Theme.accent, 0.08)
                                        : (!leftZoneBox._showCapsule ? Theme.tint(Theme.text, 0.04) : "transparent")
                                    border.width: leftZoneBox._isDragTarget ? 2 : 1
                                    border.color: leftZoneBox._isDragTarget
                                        ? Theme.tint(Theme.accent, 0.85)
                                        : Theme.tint(Theme.text, 0.18)
                                }

                                Grid {
                                    id: leftGrid
                                    anchors.left: mainBar.isHorizontal ? parent.left : undefined
                                    anchors.leftMargin: mainBar.isHorizontal ? leftZoneBox._pad : 0
                                    anchors.verticalCenter: mainBar.isHorizontal ? parent.verticalCenter : undefined
                                    anchors.top: !mainBar.isHorizontal ? parent.top : undefined
                                    anchors.topMargin: !mainBar.isHorizontal ? leftZoneBox._pad : 0
                                    anchors.horizontalCenter: !mainBar.isHorizontal ? parent.horizontalCenter : undefined
                                    columns: mainBar.isHorizontal ? Math.max(1, leftRep.count) : 1
                                    rows: mainBar.isHorizontal ? 1 : Math.max(1, leftRep.count)
                                    spacing: 0
                                    flow: mainBar.isHorizontal ? Grid.LeftToRight : Grid.TopToBottom
                                    verticalItemAlignment: Grid.AlignVCenter
                                    horizontalItemAlignment: Grid.AlignHCenter

                                    Repeater {
                                        id: leftRep
                                        model: screenScope._screenLayout ? (screenScope._screenLayout.left || []) : []
                                        delegate: BarWidgetSlot {
                                            required property var modelData
                                            required property int index
                                            widgetId: modelData.id || ""
                                            widgetType: modelData.type || ""
                                            zoneName: "left"
                                            zoneIndex: index
                                            isVertical: !mainBar.isHorizontal
                                            screenScopeData: screenScope.modelData
                                            mainBarRef: mainBar
                                            mediaRef: barMediaRef
                                            barVisibleToUser: screenScope._isBarVisibleToUser
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                id: centerZoneBox
                                readonly property bool _isIslands: screenScope._effStyle === "islands"
                                readonly property bool _isDynIsland: screenScope._effStyle === "dynamic-island"
                                readonly property bool _autoDynamicIsland: _isDynIsland && !BarStyleConfig.editMode
                                readonly property bool _usesDynIslandCard: _autoDynamicIsland
                                readonly property bool _hasContent: _autoDynamicIsland
                                    ? (autoDynIslandLoader.item && autoDynIslandLoader.item.width > 0 && autoDynIslandLoader.item.height > 0)
                                    : (centerGrid.implicitWidth > 0 && centerGrid.implicitHeight > 0)
                                readonly property int _pad: ((_isIslands || _isDynIsland) && !_usesDynIslandCard) ? mainBar.islandSidePadding : 0
                                readonly property bool _showCapsule: (_isIslands || _isDynIsland) && !_usesDynIslandCard && (_hasContent || BarStyleConfig.editMode)
                                readonly property bool _isDragTarget: BarStyleConfig.editMode && mainBar._dragHoverZone === "center"

                                visible: true
                                z: (BarStyleConfig.editMode && mainBar._dragSourceZone === "center") ? 20 : 0
                                clip: (_isIslands || _isDynIsland) && !BarStyleConfig.editMode
                                opacity: BarStyleConfig.overviewMorphScreen === screenScope._screenName ? 0.0 : 1.0
                                anchors.centerIn: parent

                                width: mainBar.isHorizontal
                                    ? (_autoDynamicIsland
                                        ? (autoDynIslandLoader.item ? autoDynIslandLoader.item.width : 90)
                                        : (_hasContent ? (centerGrid.implicitWidth + _pad * 2) : (BarStyleConfig.editMode ? 24 : 0)))
                                    : barContentArea.width
                                height: mainBar.isHorizontal
                                    ? barContentArea.height
                                    : (_autoDynamicIsland
                                        ? (autoDynIslandLoader.item ? autoDynIslandLoader.item.height : 90)
                                        : (_hasContent ? (centerGrid.implicitHeight + _pad * 2) : (BarStyleConfig.editMode ? 24 : 0)))

                                radius: (_isIslands || _isDynIsland)
                                    ? Math.min(Math.min(width, height) / 2, BarStyleConfig.effectiveIslandRadius)
                                    : 0

                                color: !_showCapsule
                                    ? "transparent"
                                    : mainBar.computedIslandBgColor

                                border.width: ((_isIslands || _isDynIsland) && _showCapsule && BarStyleConfig.borderEnabled && !mainBar._barBorderIsGradient) ? BarStyleConfig.borderWidth : 0
                                border.color: mainBar._borderColor1

                                onXChanged: mainBar._scheduleCenterGeoReport()
                                onYChanged: mainBar._scheduleCenterGeoReport()
                                onWidthChanged: mainBar._scheduleCenterGeoReport()
                                onHeightChanged: mainBar._scheduleCenterGeoReport()
                                onRadiusChanged: mainBar._scheduleCenterGeoReport()
                                on_HasContentChanged: mainBar._scheduleCenterGeoReport()
                                on_IsIslandsChanged: mainBar._scheduleCenterGeoReport()
                                on_IsDynIslandChanged: mainBar._scheduleCenterGeoReport()
                                on_AutoDynamicIslandChanged: mainBar._scheduleCenterGeoReport()

                                Behavior on opacity {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: BarStyleConfig.overviewMorphScreen === screenScope._screenName ? 85 : 110; easing.type: Easing.OutCubic }
                                }
                                Behavior on width {
                                    enabled: mainBar._entered && mainBar._isFloatingStyle && !centerZoneBox._autoDynamicIsland && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
                                }
                                Behavior on height {
                                    enabled: mainBar._entered && mainBar._isFloatingStyle && !centerZoneBox._autoDynamicIsland && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
                                }
                                Behavior on radius {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
                                }

                                Loader {
                                    anchors.fill: parent
                                    active: centerZoneBox._showCapsule && (mainBar._barBorderIsGradient || mainBar._showSpecular)
                                    sourceComponent: capsuleBorderDecorComponent
                                    onLoaded: {
                                        if (!item) return
                                        item.targetRadius = Qt.binding(() => centerZoneBox.radius)
                                        item.isHorizontal = Qt.binding(() => mainBar.isHorizontal)
                                        item.isGradient = Qt.binding(() => mainBar._barBorderIsGradient)
                                        item.showSpecular = Qt.binding(() => mainBar._showSpecular)
                                        item.borderColor1 = Qt.binding(() => mainBar._borderColor1)
                                        item.borderColor2 = Qt.binding(() => mainBar._borderColor2)
                                        item.borderWidth = Qt.binding(() => BarStyleConfig.borderWidth)
                                        item.gradientAngle = Qt.binding(() => BarStyleConfig.borderGradientAngle)
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    z: 80
                                    visible: BarStyleConfig.editMode && (centerZoneBox._isDragTarget || !centerZoneBox._hasContent)
                                    radius: centerZoneBox.radius > 0 ? centerZoneBox.radius : 6
                                    color: centerZoneBox._isDragTarget
                                        ? Theme.tint(Theme.accent, 0.08)
                                        : (!centerZoneBox._showCapsule ? Theme.tint(Theme.text, 0.04) : "transparent")
                                    border.width: centerZoneBox._isDragTarget ? 2 : 1
                                    border.color: centerZoneBox._isDragTarget
                                        ? Theme.tint(Theme.accent, 0.85)
                                        : Theme.tint(Theme.text, 0.18)
                                }

                                Item {
                                    id: centerContentHost
                                    anchors.fill: parent
                                    opacity: BarStyleConfig.overviewMorphScreen === screenScope._screenName ? 0.0 : 1.0

                                    Behavior on opacity {
                                        enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        NumberAnimation { duration: BarStyleConfig.overviewMorphScreen === screenScope._screenName ? 80 : 210; easing.type: Easing.OutCubic }
                                    }

                                    Loader {
                                        id: autoDynIslandLoader
                                        anchors.centerIn: parent
                                        opacity: centerZoneBox._autoDynamicIsland ? 1.0 : 0.0
                                        active: centerZoneBox._autoDynamicIsland || opacity > 0.005
                                        visible: opacity > 0.005
                                        source: Qt.resolvedUrl("widgets/DynamicIslandWidget.qml")
                                        onItemChanged: mainBar._scheduleCenterGeoReport()
                                        onLoaded: {
                                            if (!item) return
                                            item.inBar = true
                                            item.useBarStyleParams = true
                                            item.hostCapsuleHeight = Qt.binding(() => mainBar.isHorizontal ? barContentArea.height : barContentArea.width)
                                            item.isVertical = Qt.binding(() => !mainBar.isHorizontal)
                                            item.screenScopeData = Qt.binding(() => screenScope.modelData)
                                            item.mainBarRef = mainBar
                                            item.mediaRef = barMediaRef
                                            item.barVisibleToUser = Qt.binding(() => screenScope._isBarVisibleToUser)
                                            mainBar._scheduleCenterGeoReport()
                                        }
                                        Behavior on opacity {
                                            enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                        }
                                    }

                                    Connections {
                                        target: autoDynIslandLoader.item
                                        enabled: autoDynIslandLoader.item !== null
                                        ignoreUnknownSignals: true
                                        function onWidthChanged()  { mainBar._scheduleCenterGeoReport() }
                                        function onHeightChanged() { mainBar._scheduleCenterGeoReport() }
                                        function onXChanged()      { mainBar._scheduleCenterGeoReport() }
                                        function onYChanged()      { mainBar._scheduleCenterGeoReport() }
                                    }

                                    Grid {
                                        id: centerGrid
                                        anchors.centerIn: parent
                                        opacity: centerZoneBox._autoDynamicIsland ? 0.0 : 1.0
                                        visible: opacity > 0.005
                                        columns: mainBar.isHorizontal ? Math.max(1, centerRep.count) : 1
                                        rows: mainBar.isHorizontal ? 1 : Math.max(1, centerRep.count)
                                        spacing: 0
                                        flow: mainBar.isHorizontal ? Grid.LeftToRight : Grid.TopToBottom
                                        verticalItemAlignment: Grid.AlignVCenter
                                        horizontalItemAlignment: Grid.AlignHCenter

                                        Behavior on opacity {
                                            enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                        }

                                        Repeater {
                                            id: centerRep
                                            model: screenScope._screenLayout ? (screenScope._screenLayout.center || []) : []
                                            delegate: BarWidgetSlot {
                                                required property var modelData
                                                required property int index
                                                widgetId: modelData.id || ""
                                                widgetType: modelData.type || ""
                                                zoneName: "center"
                                                zoneIndex: index
                                                isVertical: !mainBar.isHorizontal
                                                screenScopeData: screenScope.modelData
                                                mainBarRef: mainBar
                                                mediaRef: barMediaRef
                                                barVisibleToUser: screenScope._isBarVisibleToUser
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                id: rightZoneBox
                                readonly property bool _isIslands: screenScope._effStyle === "islands"
                                readonly property bool _isDynIsland: screenScope._effStyle === "dynamic-island"
                                readonly property bool _hasContent: rightGrid.implicitWidth > 0 && rightGrid.implicitHeight > 0
                                readonly property int _pad: (_isIslands || _isDynIsland) ? mainBar.islandSidePadding : 0
                                readonly property bool _showCapsule: (_isIslands || _isDynIsland) && (_hasContent || BarStyleConfig.editMode)
                                readonly property bool _isDragTarget: BarStyleConfig.editMode && mainBar._dragHoverZone === "right"
                                readonly property int _rawW: _hasContent ? (rightGrid.implicitWidth + _pad * 2) : (BarStyleConfig.editMode ? 24 : 0)
                                readonly property int _rawH: _hasContent ? (rightGrid.implicitHeight + _pad * 2) : (BarStyleConfig.editMode ? 24 : 0)
                                readonly property int _maxSideH: barContentArea.width > 0
                                    ? Math.max(24, Math.floor((barContentArea.width - centerZoneBox.width) / 2) - BarStyleConfig.effectiveIslandSpacing)
                                    : _rawW
                                readonly property int _maxSideV: barContentArea.height > 0
                                    ? Math.max(24, Math.floor((barContentArea.height - centerZoneBox.height) / 2) - BarStyleConfig.effectiveIslandSpacing)
                                    : _rawH

                                visible: true
                                z: (BarStyleConfig.editMode && mainBar._dragSourceZone === "right") ? 20 : 0
                                clip: (_isIslands || _isDynIsland) && !BarStyleConfig.editMode

                                anchors.right: mainBar.isHorizontal ? parent.right : undefined
                                anchors.rightMargin: mainBar.isHorizontal ? ((_isIslands || _isDynIsland) ? 0 : mainBar.barSideMargin) : 0
                                anchors.verticalCenter: mainBar.isHorizontal ? parent.verticalCenter : undefined

                                anchors.bottom: !mainBar.isHorizontal ? parent.bottom : undefined
                                anchors.bottomMargin: !mainBar.isHorizontal ? ((_isIslands || _isDynIsland) ? 0 : mainBar.barSideMargin) : 0
                                anchors.horizontalCenter: !mainBar.isHorizontal ? parent.horizontalCenter : undefined

                                width: mainBar.isHorizontal
                                    ? ((_isIslands || _isDynIsland) ? Math.min(_rawW, _maxSideH) : _rawW)
                                    : barContentArea.width
                                height: mainBar.isHorizontal
                                    ? barContentArea.height
                                    : ((_isIslands || _isDynIsland) ? Math.min(_rawH, _maxSideV) : _rawH)

                                radius: (_isIslands || _isDynIsland)
                                    ? Math.min(Math.min(width, height) / 2, BarStyleConfig.effectiveIslandRadius)
                                    : 0

                                color: !_showCapsule
                                    ? "transparent"
                                    : mainBar.computedIslandBgColor

                                border.width: ((_isIslands || _isDynIsland) && _showCapsule && BarStyleConfig.borderEnabled && !mainBar._barBorderIsGradient) ? BarStyleConfig.borderWidth : 0
                                border.color: mainBar._borderColor1

                                Behavior on width {
                                    enabled: mainBar._entered && mainBar._isFloatingStyle && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
                                }
                                Behavior on height {
                                    enabled: mainBar._entered && mainBar._isFloatingStyle && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
                                }
                                Behavior on anchors.rightMargin {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                }
                                Behavior on anchors.bottomMargin {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                }
                                Behavior on radius {
                                    enabled: mainBar._entered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
                                }

                                Loader {
                                    anchors.fill: parent
                                    active: rightZoneBox._showCapsule && (mainBar._barBorderIsGradient || mainBar._showSpecular)
                                    sourceComponent: capsuleBorderDecorComponent
                                    onLoaded: {
                                        if (!item) return
                                        item.targetRadius = Qt.binding(() => rightZoneBox.radius)
                                        item.isHorizontal = Qt.binding(() => mainBar.isHorizontal)
                                        item.isGradient = Qt.binding(() => mainBar._barBorderIsGradient)
                                        item.showSpecular = Qt.binding(() => mainBar._showSpecular)
                                        item.borderColor1 = Qt.binding(() => mainBar._borderColor1)
                                        item.borderColor2 = Qt.binding(() => mainBar._borderColor2)
                                        item.borderWidth = Qt.binding(() => BarStyleConfig.borderWidth)
                                        item.gradientAngle = Qt.binding(() => BarStyleConfig.borderGradientAngle)
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    z: 80
                                    visible: BarStyleConfig.editMode && (rightZoneBox._isDragTarget || !rightZoneBox._hasContent)
                                    radius: rightZoneBox.radius > 0 ? rightZoneBox.radius : 6
                                    color: rightZoneBox._isDragTarget
                                        ? Theme.tint(Theme.accent, 0.08)
                                        : (!rightZoneBox._showCapsule ? Theme.tint(Theme.text, 0.04) : "transparent")
                                    border.width: rightZoneBox._isDragTarget ? 2 : 1
                                    border.color: rightZoneBox._isDragTarget
                                        ? Theme.tint(Theme.accent, 0.85)
                                        : Theme.tint(Theme.text, 0.18)
                                }

                                Grid {
                                    id: rightGrid
                                    anchors.right: mainBar.isHorizontal ? parent.right : undefined
                                    anchors.rightMargin: mainBar.isHorizontal ? rightZoneBox._pad : 0
                                    anchors.verticalCenter: mainBar.isHorizontal ? parent.verticalCenter : undefined
                                    anchors.bottom: !mainBar.isHorizontal ? parent.bottom : undefined
                                    anchors.bottomMargin: !mainBar.isHorizontal ? rightZoneBox._pad : 0
                                    anchors.horizontalCenter: !mainBar.isHorizontal ? parent.horizontalCenter : undefined
                                    columns: mainBar.isHorizontal ? Math.max(1, rightRep.count) : 1
                                    rows: mainBar.isHorizontal ? 1 : Math.max(1, rightRep.count)
                                    spacing: 0
                                    flow: mainBar.isHorizontal ? Grid.LeftToRight : Grid.TopToBottom
                                    verticalItemAlignment: Grid.AlignVCenter
                                    horizontalItemAlignment: Grid.AlignHCenter

                                    Repeater {
                                        id: rightRep
                                        model: screenScope._screenLayout ? (screenScope._screenLayout.right || []) : []
                                        delegate: BarWidgetSlot {
                                            required property var modelData
                                            required property int index
                                            widgetId: modelData.id || ""
                                            widgetType: modelData.type || ""
                                            zoneName: "right"
                                            zoneIndex: index
                                            isVertical: !mainBar.isHorizontal
                                            screenScopeData: screenScope.modelData
                                            mainBarRef: mainBar
                                            mediaRef: barMediaRef
                                            barVisibleToUser: screenScope._isBarVisibleToUser
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                id: dropInsertLine
                                z: 200
                                visible: BarStyleConfig.editMode && mainBar._dragHoverZone !== "" && mainBar._dragInsertCoord >= 0
                                radius: 1
                                color: Theme.accent
                                x: mainBar.isHorizontal ? Math.round(mainBar._dragInsertCoord - 1) : 2
                                y: mainBar.isHorizontal ? 2 : Math.round(mainBar._dragInsertCoord - 1)
                                width: mainBar.isHorizontal ? 2 : Math.max(8, barContentArea.width - 4)
                                height: mainBar.isHorizontal ? Math.max(8, barContentArea.height - 4) : 2
                            }
                        }
                    }
                }
            }

            Loader { id: barLoaderA; active: screenScope._screenEnabled && screenScope._aActive; sourceComponent: mainBarComponent }
            Loader { id: barLoaderB; active: screenScope._screenEnabled && screenScope._bActive; sourceComponent: mainBarComponent }
        }
    }
}
