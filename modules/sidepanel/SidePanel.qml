// ─────────────────────────────────────────────────────────────────────────────
// SidePanel.qml — Componente embebido del nuevo Side Panel
// ─────────────────────────────────────────────────────────────────────────────

import "."
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import quickshell 1.0

Scope {
    id: root

    property ShellScreen targetScreen: null

    Component.onCompleted: {
        targetScreen = resolveFocusedScreen();
    }

    function resolveFocusedScreen(): ShellScreen {
        var scrs = Quickshell.screens;
        if (!scrs || scrs.length === 0) return null;
        if (scrs.length === 1) return scrs[0];
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            var found = scrs.find(s => s.name === Hyprland.focusedMonitor.name);
            if (found) return found;
        }
        return scrs[0];
    }

    property bool active: false
    property bool _windowVisible: false
    property bool _panelOpen: false
    property bool hasFullscreenWindow: false
    property string _fsStdout: ""
    readonly property bool trayMenuOpen: _panelOpen && sidePanelContent !== null && sidePanelContent.trayMenuOpen
    readonly property bool barVisible: !hasFullscreenWindow
    readonly property int sideMarginGap: SidePanelConfig.effectiveMargin

    readonly property int barTopGap: {
        if (!barVisible) return 0
        if (BarStyleConfig.barPosition !== "top") return 0
        if (BarStyleConfig.barStyle === "floating") {
            return BarStyleConfig.effectiveExclusionZone + (BarStyleConfig.autoHide ? 0 : HyprlandConfig.gapsOut)
        } else {
            return Math.max(0, BarStyleConfig.effectiveExclusionZone - 1)
        }
    }

    readonly property int barBottomGap: {
        if (!barVisible) return 0
        if (BarStyleConfig.barPosition !== "bottom") return 0
        if (BarStyleConfig.barStyle === "floating") {
            return BarStyleConfig.effectiveExclusionZone + (BarStyleConfig.autoHide ? 0 : HyprlandConfig.gapsOut)
        } else {
            return Math.max(0, BarStyleConfig.effectiveExclusionZone - 1)
        }
    }

    readonly property int topMarginVal: (barVisible && BarStyleConfig.barPosition === "top")
        ? barTopGap
        : sideMarginGap

    readonly property int bottomMarginVal: (barVisible && BarStyleConfig.barPosition === "bottom")
        ? barBottomGap
        : sideMarginGap

    property ShellScreen pendingTargetScreen: null
    property string pendingSubmenu: ""

    function isDifferentMonitor(focused: ShellScreen): bool {
        if (!focused || !targetScreen) return false;
        if (Quickshell.screens && Quickshell.screens.length <= 1) return false;
        return focused.name !== targetScreen.name;
    }

    Timer {
        id: migrateTimer
        interval: SidePanelConfig.animDuration + 30
        repeat: false
        onTriggered: {
            root._windowVisible = false;
            root.targetScreen = root.pendingTargetScreen;
            root.pendingTargetScreen = null;
            root.queryFullscreen();
            if (sidePanelContent && typeof sidePanelContent.resetSubmenus === "function")
                sidePanelContent.resetSubmenus();
            root.active = true;
            root._windowVisible = true;
            openTimer.restart();

            if (root.pendingSubmenu && root.pendingSubmenu !== "") {
                var sub = root.pendingSubmenu;
                root.pendingSubmenu = "";
                Qt.callLater(function() {
                    if (sidePanelContent && typeof sidePanelContent.openSubmenuByName === "function")
                        sidePanelContent.openSubmenuByName(sub);
                });
            }
            NotificationStore.markAllRead();
        }
    }

    function migrateToMonitor(screen: ShellScreen, submenu) {
        if (!screen) return;
        pendingTargetScreen = screen;
        pendingSubmenu = (submenu !== undefined) ? submenu : "";
        closeTimer.stop();
        openTimer.stop();

        if (_panelOpen) {
            _panelOpen = false;
            migrateTimer.restart();
        } else {
            targetScreen = screen;
            pendingTargetScreen = null;
            open();
            if (pendingSubmenu && pendingSubmenu !== "") {
                var sub = pendingSubmenu;
                pendingSubmenu = "";
                Qt.callLater(function() {
                    if (sidePanelContent && typeof sidePanelContent.openSubmenuByName === "function")
                        sidePanelContent.openSubmenuByName(sub);
                });
            }
        }
    }

    function open() {
        closeTimer.stop();
        migrateTimer.stop();
        pendingTargetScreen = null;
        queryFullscreen();
        var focused = resolveFocusedScreen();
        if (targetScreen !== focused) {
            targetScreen = focused;
        }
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
        migrateTimer.stop();
        pendingTargetScreen = null;
        pendingSubmenu = "";
        if (!_panelOpen && !active)
            return ;

        _panelOpen = false;
        closeTimer.restart();
    }

    // Toggle para MainPanel.qml: si hay submenú abierto, vuelve primero al menú original; si está en otro monitor, migra.
    function toggle() {
        var focused = resolveFocusedScreen();
        if (_panelOpen || openTimer.running || migrateTimer.running) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused, "");
                return;
            }
            if (sidePanelContent && sidePanelContent.anySubmenuOpen) {
                sidePanelContent.closeAllMorphMenus();
                return ;
            }
            if (sidePanelContent && sidePanelContent.activePage !== 0) {
                sidePanelContent.activePage = 0;
                return ;
            }
            close();
        } else {
            open();
        }
    }

    // Toggle directo para atajos de teclado (Win+Q): abre/cierra directamente sin importar qué submenú esté abierto; si está en otro monitor, migra.
    function toggleDirect() {
        var focused = resolveFocusedScreen();
        if (_panelOpen || openTimer.running || migrateTimer.running) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused, "");
                return;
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
        var focused = resolveFocusedScreen();
        if (isDifferentMonitor(focused)) {
            if (_panelOpen || migrateTimer.running) {
                migrateToMonitor(focused, clean);
                return;
            }
            targetScreen = focused;
        }

        var isCalendar = (clean === "calendar" || clean === "calendario" || clean === "clock" || clean === "reloj");
        if (isCalendar && (_panelOpen || openTimer.running) && sidePanelContent && sidePanelContent.activePage === 1) {
            close();
            return ;
        }

        // Si el mismo submenú ya está abierto en el mismo monitor, actuar como toggle cerrando el panel
        if ((_panelOpen || openTimer.running) && sidePanelContent) {
            var menuOpenProp = "";
            if (clean === "wifi" || clean === "network" || clean === "red") menuOpenProp = "wifiMenuOpen";
            else if (clean === "bluetooth" || clean === "bt") menuOpenProp = "btMenuOpen";
            else if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "vol" || clean === "mixer") menuOpenProp = "volMenuOpen";
            else if (clean === "privacy" || clean === "privacidad") menuOpenProp = "privacyMenuOpen";
            else if (clean === "recording" || clean === "grabacion" || clean === "rec") menuOpenProp = "recordingMenuOpen";
            else if (clean === "tray" || clean === "systemtray" || clean === "bandeja") menuOpenProp = "trayMenuOpen";

            if (menuOpenProp && sidePanelContent[menuOpenProp]) {
                close();
                return ;
            }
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
        id: fsDebounceTimer
        interval: 20
        repeat: false
        onTriggered: root.queryFullscreen()
    }

    function queryFullscreen() {
        if (!root.active && !root._windowVisible) return;
        if (fsQueryProcess.running) return;
        _fsStdout = "";
        fsQueryProcess.running = true;
    }

    Connections {
        target: HyprlandEvents
        enabled: root.active || root._windowVisible
        function onFullscreenChanged() { fsDebounceTimer.restart(); }
        function onWorkspaceChanged()   { fsDebounceTimer.restart(); }
        function onFocusedMonChanged()  {
            fsDebounceTimer.restart();
            if (root._panelOpen && !migrateTimer.running) {
                var focused = root.resolveFocusedScreen();
                if (root.isDifferentMonitor(focused)) {
                    root.migrateToMonitor(focused, "");
                }
            }
        }
    }

    Connections {
        target: Hyprland.toplevels
        enabled: root.active || root._windowVisible
        function onValuesChanged() { fsDebounceTimer.restart(); }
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

        interval: SidePanelConfig.animDuration + 50
        repeat: false
        onTriggered: {
            if (!root._panelOpen && !migrateTimer.running) {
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

        screen: root.targetScreen ?? root.resolveFocusedScreen()
        visible: root._windowVisible
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.active ? (root.hasFullscreenWindow ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand) : WlrKeyboardFocus.None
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
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 3.8
                    damping: 0.35
                    epsilon: 0.25
                }

            }

            Behavior on anchors.bottomMargin {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 3.8
                    damping: 0.35
                    epsilon: 0.25
                }

            }

        }

        // Tarjeta lateral animada (Izquierda o Derecha según SidePanelConfig)
        Item {
            id: panelCard

            readonly property bool isLeftPosition: SidePanelConfig.position === "izquierda"
            width: SidePanelConfig.panelWidth
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: root.topMarginVal
            anchors.bottomMargin: root.bottomMarginVal

            readonly property real targetWidth: (root.targetScreen && root.targetScreen.width > 0)
                ? root.targetScreen.width
                : (panelWin.width > 0 ? panelWin.width : (panelWin.screen && panelWin.screen.width > 0 ? panelWin.screen.width : 1920))
            readonly property real openX: isLeftPosition 
                ? (root.sideMarginGap > 0 ? root.sideMarginGap : -1) 
                : (targetWidth - width - (root.sideMarginGap > 0 ? root.sideMarginGap : -1))
            readonly property real closedX: isLeftPosition ? -(width + root.sideMarginGap) : (targetWidth + root.sideMarginGap)

            x: root._panelOpen ? openX : closedX

            Behavior on x {
                enabled: Theme.animationsEnabled && root._windowVisible && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: SidePanelConfig.lateralSpring
                    damping: SidePanelConfig.lateralDamping
                    mass: SidePanelConfig.lateralMass
                    epsilon: 0.5
                }
            }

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
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 3.8
                    damping: 0.35
                    epsilon: 0.25
                }

            }

            Behavior on anchors.bottomMargin {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 3.8
                    damping: 0.35
                    epsilon: 0.25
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
