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
import quickshell 1.0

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
        var scrs = Quickshell.screens
        if (!scrs || scrs.length === 0) return null
        if (scrs.length === 1) return scrs[0]
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            var found = scrs.find(s => s.name === Hyprland.focusedMonitor.name)
            if (found) return found
        }
        return scrs[0]
    }

    Timer {
        id: preloadTimer
        interval: 1500
        running: false
        repeat: false
        onTriggered: root.preloadActive = true
    }

    Timer {
        id: unloadTimer
        interval: 300000 // 5 minutes inactivity timeout to free up memory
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

        Variants {
            model: Quickshell.screens

            PanelWindow {
                id: overviewWindow
                property var modelData
                screen: modelData
                visible: root.keepActive

                readonly property var myMon: HyprlandEvents.getMonitor(overviewWindow.screen)
                readonly property real myMonScale: (myMon && myMon.scale > 0) ? myMon.scale : 1.0
                readonly property real myMonX: myMon?.x ?? 0
                readonly property real myMonY: myMon?.y ?? 0
                readonly property real myMonW: (myMon?.width ?? 1920) / myMonScale
                readonly property real myMonH: (myMon?.height ?? 1080) / myMonScale

                readonly property real cursorLocalX: OverviewState.dragGlobalX - myMonX
                readonly property real cursorLocalY: OverviewState.dragGlobalY - myMonY
                readonly property bool isPointerOnThisScreen: cursorLocalX >= -100 && cursorLocalX <= myMonW + 100 && cursorLocalY >= -100 && cursorLocalY <= myMonH + 100
                readonly property bool isInsideStage: cursorLocalX >= stage.x - 10 && cursorLocalX <= stage.x + stage.width + 10 && cursorLocalY >= stage.y - 10 && cursorLocalY <= stage.y + stage.height + 10
                readonly property bool isInsideOverview: isInsideStage || (OverviewState.draggingTargetWs !== -1 && OverviewState.draggingTargetMon === overviewWindow.screen?.name)

                WlrLayershell.namespace: OverviewState.effectiveBgOpacity < 0.50 ? "qsf-overview" : "qs-overview"
                WlrLayershell.layer: WlrLayer.Overlay
                // Exclusive en el monitor que tenga foco activo
                WlrLayershell.keyboardFocus: (OverviewState.exclusiveFocus && (Hyprland.focusedMonitor?.name === overviewWindow.screen?.name || Quickshell.screens.length <= 1))
                    ? WlrKeyboardFocus.Exclusive
                    : WlrKeyboardFocus.None

                anchors.top:    true
                anchors.bottom: true
                anchors.left:   true
                anchors.right:  true
                exclusiveZone: 0
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"

                // ── Drop target para soltar en el fondo / escritorio de este monitor ────
                DropArea {
                    anchors.fill: parent
                    keys: ["overview-window"]
                    z: -2
                    onEntered: (drag) => {
                        OverviewState.draggingTargetWs = -1
                        OverviewState.draggingTargetMon = overviewWindow.screen?.name ?? ""
                    }
                }

                // ── Click-out catcher (cierra al click fuera del stage) ────
                MouseArea {
                    anchors.fill: parent
                    z: -1
                    propagateComposedEvents: true
                    onClicked: {
                        if (searchBar.sharedContextMenu && searchBar.sharedContextMenu.visible) {
                            searchBar.sharedContextMenu.close()
                        } else {
                            OverviewState.close()
                        }
                    }
                }

            // ── Stage compacto anclado arriba ──────────────────────────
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

                readonly property real maxAvailHeight: parent.height - 100   // margen
                readonly property real desiredHeight: searchBar.height + grid.implicitHeight + 50
                readonly property real targetWidth:  Math.min(parent.width * 0.78, 1500)
                readonly property real targetHeight: Math.min(desiredHeight, maxAvailHeight)

                width:  targetWidth
                height: targetHeight

                // animOpen arranca en false al instanciar el LazyLoader, y muta
                // a OverviewState.visible en el siguiente tick → dispara Behavior
                // (sin esto, el stage nace con scale=1 y no anima la apertura).
                property bool animOpen: false
                Component.onCompleted: Qt.callLater(() => animOpen = OverviewState.visible)
                Connections {
                    target: OverviewState
                    function onVisibleChanged() { stage.animOpen = OverviewState.visible }
                }

                anchors.horizontalCenter: parent.horizontalCenter
                y: BarStyleConfig.barAtBottom
                    ? (animOpen
                        ? (parent.height - targetHeight - overviewWindow.margins.bottom - BarStyleConfig.barBottomOffset - 23)
                        : (parent.height - targetHeight - overviewWindow.margins.bottom - BarStyleConfig.barBottomOffset - 13))
                    : (animOpen
                        ? (overviewWindow.margins.top + BarStyleConfig.barTopOffset + 23)
                        : (overviewWindow.margins.top + BarStyleConfig.barTopOffset + 13))

                opacity: animOpen ? 1.0 : 0.0
                scale:   animOpen ? 1.0 : 0.0
                transformOrigin: BarStyleConfig.barAtBottom ? Item.Bottom : Item.Top

                Behavior on opacity {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale   {
                    enabled: Theme.animationsEnabled
                    SpringAnimation {
                        spring: 10.00
                        damping: 0.65
                        mass: 1.00
                        epsilon: 0.005
                    }
                }
                Behavior on y       {
                    enabled: Theme.animationsEnabled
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
                    anchors.margins: -16
                    radius: 16
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.1),
                                   OverviewState.effectiveBgOpacity)
                    border.color: Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.10)
                    border.width: 1
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 14

                    WindowSearch {
                        id: searchBar
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth:  420
                        Layout.preferredHeight: 42
                    }

                    // Flickable para scroll vertical si grid overflow
                    Flickable {
                        id: gridScroll
                        Layout.fillWidth:  true
                        Layout.fillHeight: true
                        contentWidth:  width
                        contentHeight: grid.implicitHeight
                        clip: true
                        flickableDirection: Flickable.VerticalFlick
                        boundsBehavior: Flickable.StopAtBounds

                        WorkspaceGrid {
                            id: grid
                            targetScreen: overviewWindow.screen
                            width: gridScroll.width
                            height: implicitHeight
                        }
        ScrollBar.vertical: ScrollBar {
                            visible: !Theme.hideScrollbars
                            policy: gridScroll.contentHeight > gridScroll.height
                                ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                            width: 8
                            contentItem: Rectangle {
                                radius: 4
                                color: Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.45)
                            }
                        }
                    }
                }

                // Absorbe clicks dentro del stage para que no cierre
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -16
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
                onActivated: OverviewState.close()
            }

            // Tooltip global — hijo directo del PanelWindow, encima del Flickable.
            // PanelWindow cubre la pantalla completa → coords globales = coords locales.
            Rectangle {
                id: globalTooltip
                visible: OverviewState.tooltipText !== "" && OverviewState.visible

                readonly property real _maxW: 400
                width:  Math.min(tipLabel.implicitWidth + 16, _maxW)
                height: tipLabel.implicitHeight + 16
                x: Math.max(0, Math.min(parent.width  - width,  OverviewState.tooltipX - width  / 2))
                y: Math.max(0, Math.min(parent.height - height, OverviewState.tooltipY - height - 12))
                radius: 8
                z: 1000
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                               Theme.surface.hsvValue + 0.12, 0.92)
                border.color: Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.15)
                border.width: 1

                Behavior on opacity {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on width   {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Text {
                    id: tipLabel
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                    width: Math.min(implicitWidth, globalTooltip._maxW - 16)
                    wrapMode: Text.WordWrap
                    text: OverviewState.tooltipText
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 12 }
                }
            }

            // ── Floating Drag Ghost con Morphing SpringAnimation ──
            Item {
                id: dragGhost
                visible: OverviewState.isDragging
                      && OverviewState.draggingSourceMon !== overviewWindow.screen?.name
                      && overviewWindow.isPointerOnThisScreen
                z: 99999
                x: overviewWindow.cursorLocalX - width / 2
                y: overviewWindow.cursorLocalY - height / 2

                width: overviewWindow.isInsideOverview ? 160 : 64
                height: overviewWindow.isInsideOverview ? 100 : 64

                Behavior on width {
                    enabled: Theme.animationsEnabled
                    SpringAnimation { spring: 4.5; damping: 0.36; mass: 0.8 }
                }
                Behavior on height {
                    enabled: Theme.animationsEnabled
                    SpringAnimation { spring: 4.5; damping: 0.36; mass: 0.8 }
                }

                Rectangle {
                    id: ghostCard
                    anchors.fill: parent
                    radius: overviewWindow.isInsideOverview ? 10 : 32
                    color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, overviewWindow.isInsideOverview ? 0.92 : 0.0)
                    border.color: Theme.accent
                    border.width: overviewWindow.isInsideOverview ? 2 : 0

                    Behavior on radius {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 150 }
                    }
                    Behavior on border.width {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 150 }
                    }

                    AppIcon {
                        id: ghostIcon
                        anchors.centerIn: parent
                        width: overviewWindow.isInsideOverview ? 44 : 64
                        height: width
                        appClass: OverviewState.draggingAppClass
                        scale: overviewWindow.isInsideOverview ? 1.0 : 1.15
                        opacity: 0.96

                        Behavior on width {
                            enabled: Theme.animationsEnabled
                            SpringAnimation { spring: 4.5; damping: 0.36; mass: 0.8 }
                        }
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                            SpringAnimation { spring: 4.5; damping: 0.36; mass: 0.8 }
                        }
                    }
                }
            }
        }
    }
}
}


