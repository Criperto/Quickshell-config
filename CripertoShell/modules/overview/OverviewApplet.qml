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
    readonly property bool _anyModeActive: OverviewState.visible || SharePickerState.active

    Component.onCompleted: {
        targetScreen = resolveFocusedScreen()
    }

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen()
    }

    Timer {
        id: unloadTimer
        interval: 60000 // 60s inactivity timeout to release memory and GPU FBOs
        running: !root._anyModeActive && root.preloadActive
        repeat: false
        onTriggered: root.preloadActive = false
    }

    Timer {
        id: lingerTimer
        interval: 320
        repeat: false
        onTriggered: {
            root.keepActive = false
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
                root._displayShareMode = false
                root.targetScreen = root.resolveFocusedScreen()
                lingerTimer.stop()
                root.keepActive = true
                root.preloadActive = true
            } else if (!SharePickerState.active && !root._displayShareMode) {
                lingerTimer.restart()
            }
        }
    }

    Connections {
        target: SharePickerState
        function onActiveChanged() {
            if (SharePickerState.active) {
                root.targetScreen = root.resolveFocusedScreen()
                lingerTimer.stop()
                root._displayShareMode = true
                root.keepActive = true
                root.preloadActive = true
            } else if (!OverviewState.visible) {
                if (SharePickerState.immediateHide) {
                    lingerTimer.stop()
                    root.keepActive = false
                    root._displayShareMode = false
                } else {
                    lingerTimer.restart()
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
            visible: root.keepActive

            screen: root.targetScreen ?? root.resolveFocusedScreen()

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
                && !BarStyleConfig.autoHide
                && !WallpaperConfig.selectorActive

            readonly property int barEdgeGap: (barReservesSpace ? BarStyleConfig.effectiveExclusionZone : 0) + effectiveGapsOut
            readonly property int oppositeEdgeGap: effectiveGapsOut

            readonly property int topEdgeGap: BarStyleConfig.barAtBottom ? oppositeEdgeGap : barEdgeGap
            readonly property int bottomEdgeGap: BarStyleConfig.barAtBottom ? barEdgeGap : oppositeEdgeGap


            WlrLayershell.namespace: OverviewState.effectiveBgOpacity < 0.50 ? "qsf-overview" : "qs-overview"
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
                readonly property real desiredContentHeight: searchBar.height + mainLayout.spacing + grid.implicitHeight
                readonly property real targetContentWidth: shareMode
                    ? Math.min(maxContentWidth, sharePickerLoader.item ? sharePickerLoader.item.implicitWidth : Math.min(maxContentWidth, 640))
                    : Math.min(maxContentWidth, Math.max(searchBarWidth, grid.implicitWidth) + vbar.reservedSpace)
                readonly property real targetContentHeight: shareMode
                    ? Math.min(maxAvailContentHeight, sharePickerLoader.item ? sharePickerLoader.item.implicitHeight : Math.min(maxAvailContentHeight, 360))
                    : Math.min(desiredContentHeight, maxAvailContentHeight)
                readonly property real targetWidth: Math.ceil(targetContentWidth + (stagePadding * 2))
                readonly property real targetHeight: Math.ceil(targetContentHeight + (stagePadding * 2))

                function concentricRadius(outerR, inset, minWhenRounded, maxR) {
                    if (outerR <= 0) return 0
                    var raw = outerR - inset
                    var adapted = raw >= minWhenRounded
                        ? raw
                        : Math.min(Math.max(1, outerR - 2), Math.max(minWhenRounded, Math.round(outerR * 0.5)))
                    return Math.max(0, Math.min(maxR, Math.min(outerR, adapted)))
                }

                readonly property int outerRadius: {
                    var base = Math.min(30, Math.max(0, HyprlandConfig.rounding))
                    var maxAllowed = Math.max(0, Math.floor(Math.min(width, height) / 2))
                    return Math.min(base, maxAllowed)
                }
                readonly property int searchRadius: concentricRadius(outerRadius, stagePadding, 6, Math.floor(searchBar.height / 2))
                readonly property int tileRadius: concentricRadius(outerRadius, stagePadding, 6, 16)

                width:  targetWidth
                height: targetHeight

                // animOpen arranca en false al instanciar el LazyLoader, y muta
                // a OverviewState.visible en el siguiente tick → dispara Behavior
                // (sin esto, el stage nace con scale=1 y no anima la apertura).
                property bool animOpen: false
                property bool _sizeAnimReady: false
                property bool _spFadeVisible: false

                Behavior on width {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && stage.animOpen && stage._sizeAnimReady
                    SpringAnimation {
                        spring: 10.00
                        damping: 0.65
                        mass: 1.00
                        epsilon: 1.00
                    }
                }
                Behavior on height {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && stage.animOpen && stage._sizeAnimReady
                    SpringAnimation {
                        spring: 10.00
                        damping: 0.65
                        mass: 1.00
                        epsilon: 1.00
                    }
                }

                Component.onCompleted: Qt.callLater(() => {
                    if (stage) {
                        if (stage.animOpen !== root._anyModeActive) {
                            stage.animOpen = root._anyModeActive
                        }
                        stage._spFadeVisible = root._displayShareMode
                        Qt.callLater(() => { if (stage) stage._sizeAnimReady = true })
                    }
                    if (SharePickerState.active && sharePickerLoader.item) {
                        sharePickerLoader.item.forceActiveFocus()
                    }
                })
                Connections {
                    target: root
                    function on_AnyModeActiveChanged() {
                        if (stage.animOpen !== root._anyModeActive) {
                            stage.animOpen = root._anyModeActive
                        }
                    }
                    function on_DisplayShareModeChanged() {
                        if (root._displayShareMode) {
                            if (stage.animOpen) {
                                // Transición desde Overview abierto → fade-in suave
                                stage._spFadeVisible = false
                                Qt.callLater(() => {
                                    if (stage && root._displayShareMode) stage._spFadeVisible = true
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
                                if (sharePickerLoader.item) {
                                    sharePickerLoader.item.forceActiveFocus()
                                }
                            })
                        }
                    }
                }

                anchors.horizontalCenter: parent.horizontalCenter
                y: BarStyleConfig.barAtBottom
                    ? (animOpen
                        ? (parent.height - height - overviewWindow.bottomEdgeGap)
                        : (parent.height - height - overviewWindow.bottomEdgeGap + 10))
                    : (animOpen
                        ? overviewWindow.topEdgeGap
                        : (overviewWindow.topEdgeGap - 10))

                opacity: animOpen ? 1.0 : 0.0
                scale:   animOpen ? 1.0 : 0.0
                transformOrigin: BarStyleConfig.barAtBottom ? Item.Bottom : Item.Top

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.00
                        damping: 0.65
                        mass: 1.00
                        epsilon: 0.005
                    }
                }
                Behavior on y {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.00
                        damping: 0.65
                        mass: 1.00
                        epsilon: 1.00
                    }
                }

                // Fondo translúcido del stage (no cubre toda la pantalla)
                Rectangle {
                    anchors.fill: parent
                    radius: stage.outerRadius
                    color: Theme.elevatedSurface(Theme.surface, 0.10, -0.06, OverviewState.effectiveBgOpacity)
                    border.color: Theme.borderDefault
                    border.width: 1
                }

                ColumnLayout {
                    id: mainLayout
                    anchors.fill: parent
                    anchors.margins: stage.stagePadding
                    spacing: 12
                    opacity: root._displayShareMode ? 0.0 : 1.0
                    visible: opacity > 0.01
                    enabled: !root._displayShareMode

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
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
                    anchors.fill: parent
                    anchors.margins: stage.stagePadding
                    clip: true
                    active: root._displayShareMode && root.keepActive
                    opacity: (root._displayShareMode && stage._spFadeVisible) ? 1.0 : 0.0
                    visible: active && opacity > 0.01
                    enabled: SharePickerState.active

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }

                    sourceComponent: SharePickerView {
                        targetScreen: overviewWindow.screen
                        maxWidth: stage.maxContentWidth
                        maxHeight: stage.maxAvailContentHeight
                        tileRadius: stage.tileRadius
                        windowVisible: root.keepActive && root._displayShareMode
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

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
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
