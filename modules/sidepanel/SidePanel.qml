// ─────────────────────────────────────────────────────────────────────────────
// SidePanel.qml — Componente embebido del nuevo Side Panel
// ─────────────────────────────────────────────────────────────────────────────

import "."
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import quickshell 1.0

Scope {
    id: root

    property bool active: false
    property bool _windowVisible: false
    property bool _panelOpen: false
    property bool hasFullscreenWindow: false
    property string _fsStdout: ""
    readonly property bool trayMenuOpen: _panelOpen && sidePanelContent !== null && sidePanelContent.trayMenuOpen
    readonly property bool barVisible: !hasFullscreenWindow
    readonly property int topMarginVal: (barVisible && BarStyleConfig.barPosition === "top") ? (BarStyleConfig.barHeight - 1) : 0
    readonly property int bottomMarginVal: (barVisible && BarStyleConfig.barPosition === "bottom") ? (BarStyleConfig.barHeight - 1) : 0

    function open() {
        closeTimer.stop();
        fsQueryProcess.running = false;
        fsQueryProcess.running = true;
        if (_panelOpen && active)
            return ;

        if (!_panelOpen) {
            if (sidePanelContent && typeof sidePanelContent.resetSubmenus === "function")
                sidePanelContent.resetSubmenus();

        }
        active = true;
        _windowVisible = true;
        openTimer.restart();
        NotificationStore.markAllRead();
    }

    function close() {
        openTimer.stop();
        if (!_panelOpen && !active)
            return ;

        _panelOpen = false;
        closeTimer.restart();
    }

    function toggle() {
        if (_panelOpen || openTimer.running) {
            if (sidePanelContent && (sidePanelContent.activePage !== 0 || sidePanelContent.anySubmenuOpen)) {
                sidePanelContent.resetSubmenus();
                sidePanelContent.activePage = 0;
                open();
                return ;
            }
            close();
        } else {
            open();
        }
    }

    function openWithSubmenu(name) {
        if (!name || name === "") {
            toggle();
            return ;
        }
        var clean = name.toString().toLowerCase().trim();
        var isCalendar = (clean === "calendar" || clean === "calendario" || clean === "clock" || clean === "reloj");
        if (isCalendar && (_panelOpen || openTimer.running) && sidePanelContent && sidePanelContent.activePage === 1) {
            close();
            return ;
        }
        open();
        Qt.callLater(function() {
            if (sidePanelContent && typeof sidePanelContent.openSubmenuByName === "function")
                sidePanelContent.openSubmenuByName(clean);

        });
    }

    Process {
        id: fsQueryProcess

        command: ["hyprctl", "activeworkspace", "-j"]
        running: false
        Component.onDestruction: running = false
        onExited: {
            try {
                var json = JSON.parse(root._fsStdout);
                root.hasFullscreenWindow = !!json.hasfullscreen;
            } catch (e) {
            }
            root._fsStdout = "";
        }

        stdout: SplitParser {
            onRead: function(line) {
                root._fsStdout += line;
            }
        }

    }

    Timer {
        id: openTimer

        interval: 16
        repeat: false
        onTriggered: {
            if (root.active)
                root._panelOpen = true;

        }
    }

    Timer {
        id: closeTimer

        interval: 350
        repeat: false
        onTriggered: {
            if (!root._panelOpen) {
                root.active = false;
                root._windowVisible = false;
                if (sidePanelContent && typeof sidePanelContent.resetSubmenus === "function")
                    sidePanelContent.resetSubmenus();

            }
        }
    }

    // PanelWindow layer-shell con slide lateral derecho
    PanelWindow {
        id: panelWin

        visible: root._windowVisible
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        WlrLayershell.namespace: BarStyleConfig.effectiveAppletOpacity < 0.5 ? "qsf-sidepanel" : "qs-sidepanel"
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // Backdrop: click fuera cierra el panel
        MouseArea {
            id: backdropMouseArea

            anchors.fill: parent
            anchors.topMargin: root.topMarginVal
            anchors.bottomMargin: root.bottomMarginVal
            onClicked: root.close()

            Behavior on anchors.topMargin {
                enabled: Theme.animationsEnabled

                NumberAnimation {
                    duration: 250
                    easing.type: Easing.OutCubic
                }

            }

            Behavior on anchors.bottomMargin {
                enabled: Theme.animationsEnabled

                NumberAnimation {
                    duration: 250
                    easing.type: Easing.OutCubic
                }

            }

        }

        // Tarjeta lateral animada (Izquierda o Derecha según SidePanelConfig)
        Item {
            id: panelCard

            readonly property bool isLeftPosition: SidePanelConfig.position === "izquierda"
            readonly property real minWidth: 320
            readonly property real maxWidth: 520
            readonly property real desiredWidth: Math.round(panelWin.width * 0.25)

            width: Math.min(maxWidth, Math.max(minWidth, desiredWidth))
            anchors.left: isLeftPosition ? parent.left : undefined
            anchors.right: !isLeftPosition ? parent.right : undefined
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: root.topMarginVal
            anchors.bottomMargin: root.bottomMarginVal
            
            // Offset de entrada/salida deslizante (Izquierda vs Derecha)
            anchors.leftMargin: isLeftPosition ? (root._panelOpen ? -1 : -width) : 0
            anchors.rightMargin: !isLeftPosition ? (root._panelOpen ? -1 : -width) : 0

            // Clics dentro no se propagan al backdrop
            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: {
                }
            }

            SidePanelContent {
                id: sidePanelContent

                anchors.fill: parent
                onCloseRequested: root.close()
            }

            Behavior on anchors.topMargin {
                enabled: Theme.animationsEnabled

                NumberAnimation {
                    duration: 250
                    easing.type: Easing.OutCubic
                }

            }

            Behavior on anchors.bottomMargin {
                enabled: Theme.animationsEnabled

                NumberAnimation {
                    duration: 250
                    easing.type: Easing.OutCubic
                }

            }

            Behavior on anchors.leftMargin {
                enabled: Theme.animationsEnabled && panelCard.isLeftPosition

                NumberAnimation {
                    duration: 300
                    easing.type: Easing.OutCubic
                }

            }

            Behavior on anchors.rightMargin {
                enabled: Theme.animationsEnabled && !panelCard.isLeftPosition

                NumberAnimation {
                    duration: 300
                    easing.type: Easing.OutCubic
                }

            }

        }

        // Input mask: limita los eventos de mouse al backdrop y panelCard.
        // La zona del MainPanel queda fuera de la máscara para permitir interacción libre (workspaces, etc.)
        mask: Region {
            item: backdropMouseArea
        }

    }

}
