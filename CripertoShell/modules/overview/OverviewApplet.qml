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
        function toggle() { OverviewState.toggle() }
        function open()   { OverviewState.open() }
        function close()  { OverviewState.close() }
    }

    IpcHandler {
        target: "tabcycle"
        function next()    { TabCycle.advance(true) }
        function prev()    { TabCycle.advance(false) }
        function release() { TabCycle.confirm() }
        function cancel()  { TabCycle.cancel() }
    }

    // keepActive = activo del loader, controlado solo desde el Connections
    // handler. Evita race: si LazyLoader.active dependiera directo de
    // OverviewState.visible, el binding se re-evalúa antes que el handler
    // ejecute lingerTimer.restart() → destruye el stage antes de animar.
    property bool keepActive: false
    property bool preloadActive: false
    property ShellScreen targetScreen: null

    Component.onCompleted: {
        targetScreen = resolveFocusedScreen()
    }

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen()
    }

    Timer {
        id: unloadTimer
        interval: 60000 // 60s inactivity timeout to release memory and GPU FBOs
        running: !OverviewState.visible && root.preloadActive
        repeat: false
        onTriggered: root.preloadActive = false
    }

    Timer {
        id: lingerTimer
        interval: 320
        repeat: false
        onTriggered: root.keepActive = false
    }

    Connections {
        target: OverviewState
        function onVisibleChanged() {
            if (OverviewState.visible) {
                root.targetScreen = root.resolveFocusedScreen()
                lingerTimer.stop()
                root.keepActive = true
                root.preloadActive = true
            } else {
                lingerTimer.restart()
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
                    if (searchBar.sharedContextMenu && searchBar.sharedContextMenu.visible) {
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

                readonly property int stagePadding: 12
                readonly property real horizontalEdgeMargin: Math.max(12, overviewWindow.effectiveGapsOut)
                readonly property real maxAvailContentHeight: Math.max(120, parent.height - overviewWindow.topEdgeGap - overviewWindow.bottomEdgeGap - (stagePadding * 2))
                readonly property real maxStageWidth: Math.floor(Math.max(Math.min(parent.width - (horizontalEdgeMargin * 2), 420 + (stagePadding * 2)), Math.min(parent.width * 0.78, 1500)))
                readonly property real maxContentWidth: Math.max(120, maxStageWidth - (stagePadding * 2))
                readonly property real searchBarWidth: Math.min(420, maxContentWidth)
                readonly property real desiredContentHeight: searchBar.height + mainLayout.spacing + grid.implicitHeight
                readonly property real targetContentWidth: Math.min(maxContentWidth, Math.max(searchBarWidth, grid.implicitWidth) + vbar.reservedSpace)
                readonly property real targetContentHeight: Math.min(desiredContentHeight, maxAvailContentHeight)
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
                Component.onCompleted: Qt.callLater(() => {
                    if (stage && stage.animOpen !== OverviewState.visible) {
                        stage.animOpen = OverviewState.visible
                    }
                })
                Connections {
                    target: OverviewState
                    function onVisibleChanged() {
                        if (stage.animOpen !== OverviewState.visible) {
                            stage.animOpen = OverviewState.visible
                        }
                    }
                }

                anchors.horizontalCenter: parent.horizontalCenter
                y: BarStyleConfig.barAtBottom
                    ? (animOpen
                        ? (parent.height - targetHeight - overviewWindow.bottomEdgeGap)
                        : (parent.height - targetHeight - overviewWindow.bottomEdgeGap + 10))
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
                            windowVisible: root.keepActive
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
                    if (searchBar.sharedContextMenu && searchBar.sharedContextMenu.visible) {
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
                visible: OverviewState.tooltipText !== "" && OverviewState.visible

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
