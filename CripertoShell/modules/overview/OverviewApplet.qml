// OverviewApplet.qml — Workspaces overview con previews live de ventanas
// y drag-drop para mover entre workspaces. Activación: SUPER+TAB (IPC) o
// hover sostenido sobre los workspace pills del MainPanel.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "."
import CripertoShell 1.0

Scope {
    id: root

    IpcHandler {
        target: "overview"
        function toggle() {
            if (SharePickerState.active) SharePickerState.cancel()
            else OverviewState.toggle()
        }
        function open() {
            if (SharePickerState.active) SharePickerState.cancel()
            else OverviewState.open()
        }
        function close() {
            if (SharePickerState.active) SharePickerState.cancel()
            else OverviewState.close()
        }
    }

    IpcHandler {
        target: "tabcycle"
        function next()    { if (!SharePickerState.active) TabCycle.advance(true) }
        function prev()    { if (!SharePickerState.active) TabCycle.advance(false) }
        function release() { if (!SharePickerState.active) TabCycle.confirm() }
        function cancel()  {
            if (SharePickerState.active) SharePickerState.cancel()
            else TabCycle.cancel()
        }
    }

    // keepActive = activo del loader, controlado solo desde los Connections
    // handlers. _displayShareMode mantiene visible la vista SharePicker durante
    // el fade-out de lingerTimer para no flashear el WorkspaceGrid al cerrar.
    property bool keepActive: false
    property bool preloadActive: false
    property bool _displayShareMode: false
    property ShellScreen targetScreen: null
    property string _activeMorphScreen: ""
    readonly property bool _anyModeActive: OverviewState.visible || SharePickerState.active

    Component.onCompleted: {
        targetScreen = resolveFocusedScreen()
    }

    Component.onDestruction: {
        closeHandoffTimer.stop()
        lingerTimer.stop()
        unloadTimer.stop()
        _clearOverviewMorphScreen()
    }

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen()
    }

    function _isMorphEligible(scr) {
        if (GamemodeService.gamemodeActive || !scr || !scr.name) return false
        var scrName = scr.name
        var geo = BarStyleConfig.centerIslandGeoForScreen(scrName)
        if (!geo || geo.valid !== true) return false
        var cfg = BarStyleConfig.effectiveConfigForScreen(scrName)
        var effStyle = (cfg && cfg.barStyle) ? cfg.barStyle : BarStyleConfig.effectiveBarStyle
        var effPos = (cfg && cfg.barPosition) ? cfg.barPosition : BarStyleConfig.barPosition
        var effAutoHide = (cfg && cfg.autoHide !== undefined) ? !!cfg.autoHide : BarStyleConfig.autoHide
        if (effPos !== "top" && effPos !== "bottom") return false
        if (effStyle !== "islands" && effStyle !== "dynamic-island") return false
        if (BarStyleConfig.forceHidden || effAutoHide || WallpaperConfig.selectorActive) return false
        if (!BarStyleConfig.isEnabledOnScreen(scrName, Quickshell.screens)) return false
        var mon = HyprlandEvents.getMonitor(scr)
        var hasFs = (mon && mon.activeWorkspace)
            ? !!mon.activeWorkspace.hasFullscreen
            : !!(Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen)
        return !hasFs
    }

    function _syncMorphScreenOnOpen(scr) {
        var scrName = (scr && scr.name) ? scr.name : ""
        if (_isMorphEligible(scr)) {
            root._activeMorphScreen = scrName
            BarStyleConfig.overviewMorphScreen = scrName
        } else {
            _clearOverviewMorphScreen()
        }
    }

    function _clearOverviewMorphScreen() {
        var scrName = root._activeMorphScreen || ((root.targetScreen && root.targetScreen.name) ? root.targetScreen.name : "")
        if (scrName && BarStyleConfig.overviewMorphScreen === scrName) {
            BarStyleConfig.overviewMorphScreen = ""
        }
        root._activeMorphScreen = ""
    }

    Timer {
        id: unloadTimer
        interval: 60000 // 60s inactivity timeout to release memory and GPU FBOs
        running: !root._anyModeActive && root.preloadActive
        repeat: false
        onTriggered: root.preloadActive = false
    }

    function _beginCloseSequence() {
        var useMorphHandoff = !GamemodeService.gamemodeActive
            && Theme.animationsEnabled
            && loader.item
            && loader.item.isIslandMorphActive
        if (useMorphHandoff) {
            closeHandoffTimer.restart()
            lingerTimer.interval = 365
        } else {
            closeHandoffTimer.stop()
            lingerTimer.interval = 320
        }
        lingerTimer.restart()
    }

    function _cancelCloseSequence() {
        closeHandoffTimer.stop()
        lingerTimer.stop()
        if (loader.item && loader.item.stageItem) {
            loader.item.stageItem._closingHandoff = false
        }
    }

    Timer {
        id: closeHandoffTimer
        interval: 145
        repeat: false
        onTriggered: {
            if (root._anyModeActive) return
            if (loader.item && loader.item.stageItem) {
                loader.item.stageItem._closingHandoff = true
            }
            root._clearOverviewMorphScreen()
        }
    }

    Timer {
        id: lingerTimer
        interval: 320
        repeat: false
        onTriggered: {
            closeHandoffTimer.stop()
            root.keepActive = false
            root._clearOverviewMorphScreen()
            if (!SharePickerState.active) {
                root._displayShareMode = false
            }
        }
    }

    Connections {
        target: OverviewState
        function onVisibleChanged() {
            if (OverviewState.visible) {
                if (SharePickerState.active) SharePickerState.cancel()
                var hadWindow = Boolean(loader.item)
                var wasVisible = root.keepActive
                root._displayShareMode = false
                var scr = root.resolveFocusedScreen()
                root.targetScreen = scr
                root._cancelCloseSequence()
                root._syncMorphScreenOnOpen(scr)
                root.keepActive = true
                root.preloadActive = true
                if (hadWindow && loader.item && loader.item.stageItem) {
                    if (!wasVisible) {
                        loader.item.stageItem.triggerMorphOpen()
                    } else {
                        loader.item.stageItem.resumeMorphOpen()
                    }
                }
            } else if (!SharePickerState.active && !root._displayShareMode) {
                root._beginCloseSequence()
            }
        }
    }

    Connections {
        target: SharePickerState
        function onActiveChanged() {
            if (SharePickerState.active) {
                var hadWindow = Boolean(loader.item)
                var wasVisible = root.keepActive
                var scr = root.resolveFocusedScreen()
                root.targetScreen = scr
                root._cancelCloseSequence()
                root._syncMorphScreenOnOpen(scr)
                root._displayShareMode = true
                root.keepActive = true
                root.preloadActive = true
                if (hadWindow && loader.item && loader.item.stageItem) {
                    if (!wasVisible) {
                        loader.item.stageItem.triggerMorphOpen()
                    } else {
                        loader.item.stageItem.resumeMorphOpen()
                    }
                }
            } else if (!OverviewState.visible) {
                if (SharePickerState.immediateHide) {
                    root._cancelCloseSequence()
                    root.keepActive = false
                    root._displayShareMode = false
                    root._clearOverviewMorphScreen()
                } else {
                    root._beginCloseSequence()
                }
            } else {
                root._displayShareMode = false
            }
        }
    }

    LazyLoader {
        id: loader
        active: root.preloadActive || root.keepActive

        PanelWindow {
            id: overviewWindow
            readonly property alias stageItem: stage
            visible: root.keepActive

            screen: root.targetScreen ?? root.resolveFocusedScreen()

            readonly property string _scrName: (overviewWindow.screen && overviewWindow.screen.name) ? overviewWindow.screen.name : ""
            readonly property var _effCfg: BarStyleConfig.effectiveConfigForScreen(_scrName)
            readonly property string _effStyle: GamemodeService.gamemodeActive
                ? "bar"
                : ((_effCfg && _effCfg.barStyle) ? _effCfg.barStyle : BarStyleConfig.effectiveBarStyle)
            readonly property string _effPos: (_effCfg && _effCfg.barPosition) ? _effCfg.barPosition : BarStyleConfig.barPosition
            readonly property bool _effIsHorizontal: _effPos === "top" || _effPos === "bottom"
            readonly property bool _effBarAtBottom: _effPos === "bottom"
            readonly property bool _effAutoHide: (_effCfg && _effCfg.autoHide !== undefined) ? !!_effCfg.autoHide : BarStyleConfig.autoHide
            readonly property int _effHeight: (_effCfg && _effCfg.barHeight) ? _effCfg.barHeight : BarStyleConfig.barHeight
            readonly property var centerGeo: BarStyleConfig.centerIslandGeoForScreen(_scrName)
            readonly property bool isIslandMorphActive: !GamemodeService.gamemodeActive
                && !overviewWindow.screenHasFullscreen
                && overviewWindow.barReservesSpace
                && _effIsHorizontal
                && (_effStyle === "islands" || _effStyle === "dynamic-island")
                && (centerGeo && centerGeo.valid === true)

                onIsIslandMorphActiveChanged: {
                    if (!isIslandMorphActive) {
                        closeHandoffTimer.stop()
                        stage._closingHandoff = false
                        root._clearOverviewMorphScreen()
                    } else if (root._anyModeActive && _scrName) {
                        root._activeMorphScreen = _scrName
                        BarStyleConfig.overviewMorphScreen = _scrName
                    }
                }

            property int _fsTick: 0
            Connections {
                target: HyprlandEvents
                function onFullscreenChanged() { overviewWindow._fsTick++ }
            }

            readonly property var targetMonitor: {
                var _t = HyprlandEvents.monitorsVersion + HyprlandEvents.workspacesVersion + overviewWindow._fsTick
                return overviewWindow.screen ? HyprlandEvents.getMonitor(overviewWindow.screen) : Hyprland.focusedMonitor
            }

            readonly property bool screenHasFullscreen: {
                var _t = HyprlandEvents.workspacesVersion + overviewWindow._fsTick
                if (targetMonitor && targetMonitor.activeWorkspace) {
                    return !!targetMonitor.activeWorkspace.hasFullscreen
                }
                return !!(Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen)
            }

            readonly property int effectiveGapsOut: GamemodeService.gamemodeActive
                ? 0
                : Math.max(0, HyprlandConfig.gapsOut)

            readonly property bool barReservesSpace: !screenHasFullscreen
                && !BarStyleConfig.forceHidden
                && !_effAutoHide
                && !WallpaperConfig.selectorActive
                && (_scrName === "" || BarStyleConfig.isEnabledOnScreen(_scrName, Quickshell.screens))

            readonly property int _effExclusionZone: {
                if (_effAutoHide) return 0
                if (_effStyle === "floating" || _effStyle === "islands" || _effStyle === "dynamic-island") {
                    var m = BarStyleConfig.effectiveFloatingMargin
                    var g = HyprlandConfig.gapsOut
                    var extraBottom = Math.round(m * 0.5) + 4
                    return Math.max(0, _effHeight + (m * 2) + extraBottom - g)
                }
                return _effHeight
            }

            readonly property int barEdgeGap: (barReservesSpace ? _effExclusionZone : 0) + effectiveGapsOut
            readonly property int oppositeEdgeGap: effectiveGapsOut

            readonly property int topEdgeGap: _effBarAtBottom ? oppositeEdgeGap : barEdgeGap
            readonly property int bottomEdgeGap: _effBarAtBottom ? barEdgeGap : oppositeEdgeGap


            WlrLayershell.namespace: overviewWindow.isIslandMorphActive
                ? ((overviewWindow.centerGeo && overviewWindow.centerGeo.bgColor && overviewWindow.centerGeo.bgColor.a < 0.50) ? "qsf-overview" : "qs-overview")
                : (OverviewState.effectiveBgOpacity < 0.50 ? "qsf-overview" : "qs-overview")
            WlrLayershell.layer: WlrLayer.Overlay
            // Exclusive: roba mouse y teclado al juego/ventana de abajo.
            // Cuando exclusiveFocus = false, suelta el foco temporalmente para que
            // Hyprland pueda darle foco a la ventana seleccionada con Shift+Click.
            WlrLayershell.keyboardFocus: OverviewState.exclusiveFocus ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            anchors.top:    true
            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            // Click-out catcher (cierra al click fuera del stage)
            MouseArea {
                anchors.fill: parent
                propagateComposedEvents: true
                onClicked: {
                    if (SharePickerState.active) {
                        SharePickerState.cancel()
                    } else if (searchBar.sharedContextMenu && searchBar.sharedContextMenu.visible) {
                        searchBar.sharedContextMenu.close()
                    } else {
                        OverviewState.close()
                    }
                }
            }

            // Stage compacto anclado arriba
            // Estilo end-4: franja superior con search + grid, no fullscreen.
            Item {
                id: stage

                // Fallback de Alt release si el bindrn de Hyprland no llega
                // (ej. compositor reload sin re-registrar el keyword).
                focus: true
                Keys.onReleased: function(event) {
                    if (TabCycle.active
                        && (event.key === Qt.Key_Alt
                            || event.key === Qt.Key_AltGr
                            || event.key === Qt.Key_Meta)) {
                        TabCycle.confirm()
                        event.accepted = true
                    }
                }

                readonly property bool shareMode: root._displayShareMode
                readonly property var centerGeo: overviewWindow.centerGeo
                readonly property bool isIslandMorphActive: overviewWindow.isIslandMorphActive
                readonly property int stagePadding: 12
                readonly property real _screenW: (parent && parent.width > 0)
                    ? parent.width
                    : ((overviewWindow.screen && overviewWindow.screen.width > 0) ? overviewWindow.screen.width : 1280)
                readonly property real _screenH: (parent && parent.height > 0)
                    ? parent.height
                    : ((overviewWindow.screen && overviewWindow.screen.height > 0) ? overviewWindow.screen.height : 720)
                readonly property real horizontalEdgeMargin: Math.max(12, overviewWindow.effectiveGapsOut)
                readonly property real maxAvailContentHeight: Math.max(120, _screenH - overviewWindow.topEdgeGap - overviewWindow.bottomEdgeGap - (stagePadding * 2))
                readonly property real maxStageWidth: Math.floor(Math.max(Math.min(_screenW - (horizontalEdgeMargin * 2), 420 + (stagePadding * 2)), Math.min(_screenW * 0.78, 1500)))
                readonly property real maxContentWidth: Math.max(120, maxStageWidth - (stagePadding * 2))
                readonly property real searchBarWidth: Math.min(420, maxContentWidth)
                readonly property real desiredContentHeight: (searchBar.height > 0 ? searchBar.height : searchBar.implicitHeight) + mainLayout.spacing + grid.implicitHeight
                readonly property real targetContentWidth: shareMode
                    ? Math.min(maxContentWidth, sharePickerLoader.item ? sharePickerLoader.item.implicitWidth : Math.min(maxContentWidth, 640))
                    : Math.min(maxContentWidth, Math.max(searchBarWidth, grid.implicitWidth) + vbar.reservedSpace)
                readonly property real targetContentHeight: shareMode
                    ? Math.min(maxAvailContentHeight, sharePickerLoader.item ? sharePickerLoader.item.implicitHeight : Math.min(maxAvailContentHeight, 360))
                    : Math.min(desiredContentHeight, maxAvailContentHeight)
                readonly property real targetWidth: Math.ceil(targetContentWidth + (stagePadding * 2))
                readonly property real targetHeight: Math.ceil(targetContentHeight + (stagePadding * 2))
                readonly property real normalTargetX: parent ? Math.round((parent.width - targetWidth) / 2) : 0
                readonly property real normalTargetY: parent
                    ? (overviewWindow._effBarAtBottom
                        ? (parent.height - targetHeight - overviewWindow.bottomEdgeGap)
                        : overviewWindow.topEdgeGap)
                    : 0

                function concentricRadius(outerR, inset, minWhenRounded, maxR) {
                    if (outerR <= 0) return 0
                    var raw = outerR - inset
                    var adapted = raw >= minWhenRounded
                        ? raw
                        : Math.min(Math.max(1, outerR - 2), Math.max(minWhenRounded, Math.round(outerR * 0.5)))
                    return Math.max(0, Math.min(maxR, Math.min(outerR, adapted)))
                }

                readonly property int normalOuterRadius: {
                    var base = Math.min(30, Math.max(0, HyprlandConfig.rounding))
                    var maxAllowed = Math.max(0, Math.floor(Math.min(targetWidth, targetHeight) / 2))
                    return Math.min(base, maxAllowed)
                }
                property real outerRadius: isIslandMorphActive
                    ? (animOpen ? normalOuterRadius : ((centerGeo && centerGeo.radius !== undefined) ? centerGeo.radius : normalOuterRadius))
                    : Math.min(normalOuterRadius, Math.max(0, Math.floor(Math.min(width, height) / 2)))
                readonly property int searchRadius: concentricRadius(Math.round(outerRadius), stagePadding, 6, Math.floor((searchBar.height > 0 ? searchBar.height : searchBar.implicitHeight) / 2))
                readonly property int tileRadius: concentricRadius(Math.round(outerRadius), stagePadding, 6, 16)

                x: isIslandMorphActive
                    ? (animOpen ? normalTargetX : ((centerGeo && centerGeo.x !== undefined) ? centerGeo.x : normalTargetX))
                    : (parent ? Math.round((parent.width - width) / 2) : 0)
                y: isIslandMorphActive
                    ? (animOpen ? normalTargetY : ((centerGeo && centerGeo.y !== undefined) ? centerGeo.y : normalTargetY))
                    : (overviewWindow._effBarAtBottom
                        ? (animOpen
                            ? ((parent ? parent.height : _screenH) - height - overviewWindow.bottomEdgeGap)
                            : ((parent ? parent.height : _screenH) - height - overviewWindow.bottomEdgeGap + 10))
                        : (animOpen
                            ? overviewWindow.topEdgeGap
                            : (overviewWindow.topEdgeGap - 10)))

                width: isIslandMorphActive
                    ? (animOpen ? targetWidth : Math.max(24, (centerGeo && centerGeo.width) ? centerGeo.width : 90))
                    : targetWidth
                height: isIslandMorphActive
                    ? (animOpen ? targetHeight : Math.max(20, (centerGeo && centerGeo.height) ? centerGeo.height : 24))
                    : targetHeight

                property bool animOpen: false
                property bool _closingHandoff: false
                property bool _morphAnimReady: false
                property bool _sizeAnimReady: false
                property bool _spFadeVisible: false
                property bool _destroyed: false

                function triggerMorphOpen() {
                    if (_destroyed) return
                    _closingHandoff = false
                    _morphAnimReady = false
                    animOpen = false
                    _sizeAnimReady = false
                    Qt.callLater(() => {
                        if (!stage || stage._destroyed || !root._anyModeActive) return
                        stage._morphAnimReady = true
                        stage.animOpen = true
                        stage._spFadeVisible = root._displayShareMode
                        Qt.callLater(() => {
                            if (stage && !stage._destroyed) stage._sizeAnimReady = true
                        })
                        if (SharePickerState.active && sharePickerLoader.item) {
                            sharePickerLoader.item.forceActiveFocus()
                        }
                    })
                }

                function resumeMorphOpen() {
                    if (_destroyed) return
                    _closingHandoff = false
                    _morphAnimReady = true
                    animOpen = true
                    _sizeAnimReady = true
                    _spFadeVisible = root._displayShareMode
                }

                Behavior on x {
                    enabled: stage.isIslandMorphActive && stage._morphAnimReady && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 11.0
                        damping: 0.72
                        mass: 1.0
                        epsilon: 0.5
                    }
                }
                Behavior on y {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        && (stage.isIslandMorphActive ? stage._morphAnimReady : true)
                    SpringAnimation {
                        spring: stage.isIslandMorphActive ? 11.0 : 10.0
                        damping: stage.isIslandMorphActive ? 0.72 : 0.65
                        mass: 1.0
                        epsilon: stage.isIslandMorphActive ? 0.5 : 1.0
                    }
                }
                Behavior on width {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        && (stage.isIslandMorphActive ? stage._morphAnimReady : (stage.animOpen && stage._sizeAnimReady))
                    SpringAnimation {
                        spring: stage.isIslandMorphActive ? 11.0 : 10.0
                        damping: stage.isIslandMorphActive ? 0.72 : 0.65
                        mass: 1.0
                        epsilon: stage.isIslandMorphActive ? 0.5 : 1.0
                    }
                }
                Behavior on height {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        && (stage.isIslandMorphActive ? stage._morphAnimReady : (stage.animOpen && stage._sizeAnimReady))
                    SpringAnimation {
                        spring: stage.isIslandMorphActive ? 11.0 : 10.0
                        damping: stage.isIslandMorphActive ? 0.72 : 0.65
                        mass: 1.0
                        epsilon: stage.isIslandMorphActive ? 0.5 : 1.0
                    }
                }
                Behavior on outerRadius {
                    enabled: stage.isIslandMorphActive && stage._morphAnimReady && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 11.0
                        damping: 0.72
                        mass: 1.0
                        epsilon: 0.5
                    }
                }

                Component.onCompleted: {
                    if (root._anyModeActive) {
                        triggerMorphOpen()
                    }
                }
                Component.onDestruction: {
                    _destroyed = true
                }
                Connections {
                    target: root
                    function on_AnyModeActiveChanged() {
                        if (!root._anyModeActive) {
                            stage.animOpen = false
                        }
                    }
                    function on_DisplayShareModeChanged() {
                        if (root._displayShareMode) {
                            if (stage.animOpen) {
                                // Transición desde Overview abierto → fade-in suave
                                stage._spFadeVisible = false
                                Qt.callLater(() => {
                                    if (stage && !stage._destroyed && root._displayShareMode) stage._spFadeVisible = true
                                })
                            } else {
                                stage._spFadeVisible = true
                            }
                        } else {
                            stage._spFadeVisible = false
                        }
                    }
                }
                Connections {
                    target: SharePickerState
                    function onActiveChanged() {
                        if (SharePickerState.active) {
                            Qt.callLater(() => {
                                if (stage && !stage._destroyed && sharePickerLoader.item) {
                                    sharePickerLoader.item.forceActiveFocus()
                                }
                            })
                        }
                    }
                }

                opacity: stage.isIslandMorphActive
                    ? ((root.keepActive && !stage._closingHandoff) ? 1.0 : 0.0)
                    : (animOpen ? 1.0 : 0.0)
                scale: stage.isIslandMorphActive
                    ? 1.0
                    : (animOpen ? 1.0 : 0.0)
                transformOrigin: overviewWindow._effBarAtBottom ? Item.Bottom : Item.Top

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation {
                        duration: stage.isIslandMorphActive ? 165 : 200
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    enabled: !stage.isIslandMorphActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.00
                        damping: 0.65
                        mass: 1.00
                        epsilon: 0.005
                    }
                }

                // Fondo translúcido del stage (no cubre toda la pantalla)
                Rectangle {
                    anchors.fill: parent
                    radius: Math.max(0, Math.min(Math.floor(Math.min(width, height) / 2), Math.round(stage.outerRadius)))
                    color: (stage.isIslandMorphActive && stage.centerGeo && stage.centerGeo.bgColor !== undefined)
                        ? stage.centerGeo.bgColor
                        : Theme.elevatedSurface(Theme.surface, 0.10, -0.06, OverviewState.effectiveBgOpacity)
                    border.color: (stage.isIslandMorphActive && stage.centerGeo && stage.centerGeo.borderColor !== undefined)
                        ? stage.centerGeo.borderColor
                        : Theme.borderDefault
                    border.width: (stage.isIslandMorphActive && stage.centerGeo && stage.centerGeo.borderWidth !== undefined)
                        ? stage.centerGeo.borderWidth
                        : 1
                }

                readonly property bool _morphContentVisible: !isIslandMorphActive
                    || (animOpen && height > Math.max(60, ((centerGeo && centerGeo.height) ? centerGeo.height : 24) * 1.6))

                Item {
                    id: stageContentClip
                    x: stage.stagePadding
                    y: stage.stagePadding
                    width: Math.max(0, parent.width - stage.stagePadding * 2)
                    height: Math.max(0, parent.height - stage.stagePadding * 2)
                    clip: stage.isIslandMorphActive

                    ColumnLayout {
                        id: mainLayout
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        width: stage.isIslandMorphActive ? stage.targetContentWidth : parent.width
                        height: stage.isIslandMorphActive ? stage.targetContentHeight : parent.height
                        spacing: 12
                        opacity: (!root._displayShareMode && stage._morphContentVisible) ? 1.0 : 0.0
                        visible: opacity > 0.01 || (stage.animOpen && !root._displayShareMode)
                        enabled: !root._displayShareMode && stage.animOpen

                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: stage.isIslandMorphActive ? 110 : 160; easing.type: Easing.OutCubic }
                        }

                        WindowSearch {
                            id: searchBar
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth:  stage.searchBarWidth
                            Layout.preferredHeight: 42
                            cornerRadius: stage.searchRadius
                        }

                        // Flickable para scroll vertical si grid overflow
                        Flickable {
                            id: gridScroll
                            Layout.fillWidth:  true
                            Layout.fillHeight: true
                            contentWidth:  Math.max(0, width - vbar.reservedSpace)
                            contentHeight: grid.implicitHeight
                            clip: true
                            flickableDirection: Flickable.VerticalFlick
                            boundsBehavior: Flickable.StopAtBounds

                            WorkspaceGrid {
                                id: grid
                                targetScreen: overviewWindow.screen
                                windowVisible: root.keepActive && !root._displayShareMode
                                tileRadius: stage.tileRadius
                                maxWidth: Math.max(80, stage.maxContentWidth - (vbar.thickness + vbar.gap))
                                x: Math.max(0, Math.round((gridScroll.width - vbar.reservedSpace - width) / 2))
                                width: Math.min(implicitWidth, Math.max(0, gridScroll.width - vbar.reservedSpace))
                                height: implicitHeight
                            }

                            ScrollBar.vertical: CustomScrollBar {
                                id: vbar
                                thickness: 6
                            }
                        }
                    }

                    Loader {
                        id: sharePickerLoader
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        width: stage.isIslandMorphActive ? stage.targetContentWidth : parent.width
                        height: stage.isIslandMorphActive ? stage.targetContentHeight : parent.height
                        clip: true
                        active: root._displayShareMode && root.keepActive
                        opacity: (root._displayShareMode && stage._spFadeVisible && stage._morphContentVisible) ? 1.0 : 0.0
                        visible: active && (opacity > 0.01 || (stage.animOpen && root._displayShareMode))
                        enabled: SharePickerState.active && stage.animOpen

                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: stage.isIslandMorphActive ? 110 : 160; easing.type: Easing.OutCubic }
                        }

                        sourceComponent: SharePickerView {
                            targetScreen: overviewWindow.screen
                            maxWidth: stage.maxContentWidth
                            maxHeight: stage.maxAvailContentHeight
                            tileRadius: stage.tileRadius
                            windowVisible: root.keepActive && root._displayShareMode
                        }
                    }
                }

                // Absorbe clicks dentro del stage para que no cierre
                MouseArea {
                    anchors.fill: parent
                    z: -1
                    onClicked: {
                        if (searchBar.sharedContextMenu && searchBar.sharedContextMenu.visible) {
                            searchBar.sharedContextMenu.close()
                        }
                    }
                    onPressed: (m) => {
                        m.accepted = true
                        if (searchBar.sharedContextMenu && searchBar.sharedContextMenu.visible) {
                            searchBar.sharedContextMenu.close()
                        }
                    }
                }
            }

            Shortcut {
                sequence: "Escape"
                onActivated: {
                    if (SharePickerState.active) {
                        SharePickerState.cancel()
                    } else if (searchBar.sharedContextMenu && searchBar.sharedContextMenu.visible) {
                        searchBar.sharedContextMenu.close()
                    } else {
                        OverviewState.close()
                    }
                }
            }

            // Tooltip global — hijo directo del PanelWindow, encima del Flickable.
            // PanelWindow cubre la pantalla completa → coords locales = coords del contentItem.
            Rectangle {
                id: globalTooltip
                visible: OverviewState.tooltipText !== "" && root._anyModeActive

                readonly property real _maxW: 400
                width:  Math.min(tipLabel.implicitWidth + 16, _maxW)
                height: tipLabel.implicitHeight + 16
                x: Math.max(0, Math.min(parent.width  - width,  OverviewState.tooltipX - width  / 2))
                y: Math.max(0, Math.min(parent.height - height, OverviewState.tooltipY - height - 12))
                radius: stage.outerRadius <= 0 ? 0 : Math.min(10, Math.max(4, Math.round(stage.outerRadius * 0.4)))
                z: 1000
                color: Theme.elevatedSurface(Theme.surface, 0.12, -0.08, 0.92)
                border.color: Theme.borderDefault
                border.width: 1

                Behavior on width {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Text {
                    id: tipLabel
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                    width: Math.min(implicitWidth, globalTooltip._maxW - 16)
                    wrapMode: Text.WordWrap
                    text: OverviewState.tooltipText
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
                }
            }
        }
    }
}
