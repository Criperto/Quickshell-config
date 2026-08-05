// ─────────────────────────────────────────────────────────────────────────────
// SidePanel.qml — Componente embebido del nuevo Side Panel
// ─────────────────────────────────────────────────────────────────────────────

import "."
import ".."
import "../.."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    property bool active: false
    property bool _windowVisible: false
    property bool _panelOpen: false

    function open() {
        closeTimer.stop()
        if (_panelOpen && active) return

        if (!_panelOpen) {
            if (sidePanelContent && typeof sidePanelContent.resetSubmenus === "function") {
                sidePanelContent.resetSubmenus()
            }
        }

        active = true
        _windowVisible = true
        openTimer.restart()

        NotificationStore.markAllRead()
    }

    function close() {
        openTimer.stop()
        if (!_panelOpen && !active) return

        _panelOpen = false
        closeTimer.restart()
    }

    function toggle() {
        if (_panelOpen || openTimer.running) {
            close()
        } else {
            open()
        }
    }

    function openWithSubmenu(name) {
        if (!name || name === "") {
            open()
            return
        }
        open()
        Qt.callLater(function() {
            if (sidePanelContent && typeof sidePanelContent.openSubmenuByName === "function") {
                sidePanelContent.openSubmenuByName(name)
            }
        })
    }

    Timer {
        id: openTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (root.active) {
                root._panelOpen = true
            }
        }
    }

    Timer {
        id: closeTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (!root._panelOpen) {
                root.active = false
                root._windowVisible = false
                if (sidePanelContent && typeof sidePanelContent.resetSubmenus === "function") {
                    sidePanelContent.resetSubmenus()
                }
            }
        }
    }

    // PanelWindow layer-shell con slide lateral derecho
    PanelWindow {
        id: panelWin
        visible: root._windowVisible

        WlrLayershell.layer:         WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        WlrLayershell.namespace:     BarStyleConfig.effectiveAppletOpacity < 0.50 ? "qsf-sidepanel" : "qs-sidepanel"
        exclusionMode:               ExclusionMode.Ignore

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"

        // Backdrop: click fuera cierra el panel (no cubre el MainPanel)
        MouseArea {
            anchors.fill: parent
            anchors.topMargin: BarStyleConfig.barPosition === "top" ? BarStyleConfig.barHeight : 0
            anchors.bottomMargin: BarStyleConfig.barPosition === "bottom" ? BarStyleConfig.barHeight : 0
            onClicked: root.close()
        }

        // Tarjeta lateral derecha animada.
        Item {
            id: panelCard
            readonly property real minWidth: 320
            readonly property real maxWidth: 520
            readonly property real desiredWidth: Math.round(panelWin.width * 0.25)
            width: Math.min(maxWidth, Math.max(minWidth, desiredWidth))
            anchors.right: parent.right

            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: (BarStyleConfig.barPosition === "top" ? BarStyleConfig.barHeight : 0) - 1
            anchors.bottomMargin: (BarStyleConfig.barPosition === "bottom" ? BarStyleConfig.barHeight : 0) - 1

            // Offset de entrada/salida deslizante
            anchors.rightMargin: root._panelOpen ? -1 : -width

            Behavior on anchors.rightMargin {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
            }

            // Clics dentro no se propagan al backdrop
            MouseArea { anchors.fill: parent; z: -1; onClicked: {} }

            SidePanelContent {
                id: sidePanelContent
                anchors.fill: parent
                onCloseRequested: root.close()
            }
        }
    }
}
