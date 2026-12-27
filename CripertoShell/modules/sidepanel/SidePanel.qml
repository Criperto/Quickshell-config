// SidePanel.qml — Componente embebido del nuevo Side Panel

import "."
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Bluetooth
import Quickshell.Services.SystemTray
import CripertoShell 1.0

Scope {
    id: root

    property ShellScreen targetScreen: null

    Component.onCompleted: {
        targetScreen = resolveFocusedScreen();
        OverlayManager.register("sidepanel", function(immediate) {
            if (immediate) root.closeImmediate();
            else root.close();
        }, OverlayManager.tierInteractive);
    }

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen();
    }

    function estimateMenuChildrenHeight(childrenModel): int {
        var vals = (childrenModel && childrenModel.values) ? childrenModel.values : []
        if (vals.length === 0) return 0
        var h = 0
        for (var i = 0; i < vals.length; i++) {
            var c = vals[i]
            h += (c && c.isSeparator) ? 9 : 36
        }
        return h + Math.max(0, vals.length - 1) * 4 + 4
    }

    // Pre-calienta los QsMenuOpener del tray solo mientras el panel esté abierto/activo
    Instantiator {
        id: trayPrewarmInstantiator
        active: root.active || root._windowVisible || root._panelOpen
        model: active ? SystemTray.items : null
        delegate: QtObject {
            id: prewarmEntry
            required property var modelData
            readonly property QsMenuOpener opener: QsMenuOpener {
                id: prewarmMenuOpener
                menu: prewarmEntry.modelData ? prewarmEntry.modelData.menu : null
            }
            readonly property int estimatedRawHeight: root.estimateMenuChildrenHeight(prewarmMenuOpener.children)
        }
    }

    function estimatedTrayMenuHeight(appOrModel): int {
        if (!appOrModel) return 0
        if (appOrModel.values !== undefined && !("menu" in appOrModel)) {
            return root.estimateMenuChildrenHeight(appOrModel)
        }
        for (var i = 0; i < trayPrewarmInstantiator.count; i++) {
            var obj = trayPrewarmInstantiator.objectAt(i)
            if (obj && obj.modelData === appOrModel) {
                return obj.estimatedRawHeight
            }
        }
        return 0
    }

    property bool active: false
    property bool _windowVisible: false

    Connections {
        target: SidePanelConfig
        function onRequestOpenWithSubmenu(name, param) {
            root.openWithSubmenu(name, param);
        }
        function onRequestToggle() {
            root.toggle();
        }
    }
    property bool _panelOpen: false
    property bool _lingerLoaded: false

    Binding {
        target: CustomQuickButtonService
        property: "panelActive"
        value: root._windowVisible || root._panelOpen
    }

    Binding {
        target: SidePanelConfig
        property: "runtimePanelOpen"
        value: root._windowVisible && root._panelOpen
    }

    Binding {
        target: SidePanelConfig
        property: "runtimeTrayMenuOpen"
        value: root.trayMenuOpen
    }

    Binding {
        target: SidePanelConfig
        property: "runtimePanelScreen"
        value: (panelWinLoader.item && panelWinLoader.item.screen && panelWinLoader.item.screen.name) ? panelWinLoader.item.screen.name : ""
    }

    Binding {
        target: SidePanelConfig
        property: "runtimeNotifsObscured"
        value: Boolean(root._windowVisible && root._panelOpen && root.sidePanelContent && root.sidePanelContent.notifsObscuredByPanel)
    }

    Timer {
        id: lingerUnloadTimer
        interval: 8000
        repeat: false
        onTriggered: root._lingerLoaded = false
    }

    on_WindowVisibleChanged: {
        if (_windowVisible) {
            lingerUnloadTimer.stop()
            _lingerLoaded = true
        } else {
            lingerUnloadTimer.restart()
        }
    }

    readonly property var sidePanelContent: panelWinLoader.item ? panelWinLoader.item.sidePanelContent : null
    readonly property ShellScreen effectiveScreen: root.targetScreen ?? root.resolveFocusedScreen()
    readonly property string _scrName: (effectiveScreen && effectiveScreen.name) ? effectiveScreen.name : ""
    readonly property var _scrCfg: BarStyleConfig.effectiveConfigForScreen(_scrName)
    readonly property string _effStyle: GamemodeService.gamemodeActive
        ? "bar"
        : ((_scrCfg && _scrCfg.barStyle) ? _scrCfg.barStyle : BarStyleConfig.effectiveBarStyle)
    readonly property string _effPos: (_scrCfg && _scrCfg.barPosition) ? _scrCfg.barPosition : BarStyleConfig.barPosition
    readonly property int _effHeight: (_scrCfg && _scrCfg.barHeight) ? _scrCfg.barHeight : BarStyleConfig.barHeight
    readonly property bool _effAutoHide: (_scrCfg && _scrCfg.autoHide !== undefined) ? !!_scrCfg.autoHide : BarStyleConfig.autoHide
    readonly property bool _isFloatingBar: _effStyle === "floating" || _effStyle === "islands" || _effStyle === "dynamic-island"

    property int _fsTick: 0
    Connections {
        target: HyprlandEvents
        function onFullscreenChanged() { root._fsTick++; }
    }

    readonly property bool hasFullscreenWindow: {
        var _t = HyprlandEvents.monitorsVersion + HyprlandEvents.workspacesVersion + root._fsTick;
        var mon = root.effectiveScreen ? HyprlandEvents.getMonitor(root.effectiveScreen) : Hyprland.focusedMonitor;
        if (mon && mon.activeWorkspace) {
            return !!mon.activeWorkspace.hasFullscreen;
        }
        return (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) ? true : false;
    }

    readonly property bool trayMenuOpen: _panelOpen && sidePanelContent !== null && sidePanelContent.trayMenuOpen
    readonly property bool barVisible: !GamemodeService.gamemodeActive
        && !hasFullscreenWindow
        && !BarStyleConfig.forceHidden
        && !_effAutoHide
        && !WallpaperConfig.selectorActive
        && (_scrName === "" || BarStyleConfig.isEnabledOnScreen(_scrName, Quickshell.screens))

    readonly property int _barExclusion: {
        if (!barVisible) return 0;
        if (_isFloatingBar) {
            return _effHeight + BarStyleConfig.effectiveFloatingMargin;
        }
        return _effHeight;
    }

    readonly property int sideMarginGap: GamemodeService.gamemodeActive ? 0 : SidePanelConfig.effectiveMargin
    readonly property int _edgeClearance: root._barExclusion + (SidePanelConfig.effectiveStyleMode === "floating" ? root.sideMarginGap : 0)

    readonly property int topMarginVal: GamemodeService.gamemodeActive
        ? 0
        : ((barVisible && _effPos === "top") ? _edgeClearance : sideMarginGap)

    readonly property int bottomMarginVal: GamemodeService.gamemodeActive
        ? 0
        : ((barVisible && _effPos === "bottom") ? _edgeClearance : sideMarginGap)

    readonly property int leftMarginVal: GamemodeService.gamemodeActive
        ? 0
        : ((barVisible && _effPos === "left") ? _edgeClearance : sideMarginGap)

    readonly property int rightMarginVal: GamemodeService.gamemodeActive
        ? 0
        : ((barVisible && _effPos === "right") ? _edgeClearance : sideMarginGap)

    property ShellScreen pendingTargetScreen: null
    property string pendingSubmenu: ""
    property string pendingSubmenuArg: ""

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
            if (sidePanelContent && typeof sidePanelContent.resetSubmenus === "function")
                sidePanelContent.resetSubmenus();
            root.active = true;
            root._windowVisible = true;
            openTimer.restart();

            if (root.pendingSubmenu && root.pendingSubmenu !== "") {
                var sub = root.pendingSubmenu;
                var subArg = root.pendingSubmenuArg;
                root.pendingSubmenu = "";
                root.pendingSubmenuArg = "";
                Qt.callLater(function() {
                    if (sidePanelContent && typeof sidePanelContent.openSubmenuByName === "function")
                        sidePanelContent.openSubmenuByName(sub, subArg);
                });
            }
            NotificationStore.markAllRead();
        }
    }

    function migrateToMonitor(screen: ShellScreen, submenu, submenuArg) {
        if (!screen) return;
        pendingTargetScreen = screen;
        pendingSubmenu = (submenu !== undefined) ? submenu : "";
        pendingSubmenuArg = (submenuArg !== undefined && submenuArg !== null) ? submenuArg.toString() : "";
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
                var subArg = pendingSubmenuArg;
                pendingSubmenu = "";
                pendingSubmenuArg = "";
                Qt.callLater(function() {
                    if (sidePanelContent && typeof sidePanelContent.openSubmenuByName === "function")
                        sidePanelContent.openSubmenuByName(sub, subArg);
                });
            }
        }
    }

    function open() {
        if (!OverlayManager.requestOpen("sidepanel"))
            return ;
        closeTimer.stop();
        migrateTimer.stop();
        pendingTargetScreen = null;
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
        pendingSubmenuArg = "";
        OverlayManager.release("sidepanel");
        if (!_panelOpen && !active)
            return ;

        _panelOpen = false;
        closeTimer.restart();
    }

    function closeImmediate() {
        openTimer.stop();
        closeTimer.stop();
        migrateTimer.stop();
        pendingTargetScreen = null;
        pendingSubmenu = "";
        pendingSubmenuArg = "";
        _panelOpen = false;
        active = false;
        _windowVisible = false;
        if (sidePanelContent && typeof sidePanelContent.resetSubmenus === "function")
            sidePanelContent.resetSubmenus();
        OverlayManager.release("sidepanel");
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

    function openWithSubmenu(name, param) {
        if (!name || name === "") {
            toggle();
            return ;
        }
        var clean = name.toString().toLowerCase().trim();
        var arg = (param !== undefined && param !== null) ? param.toString().trim() : "";
        if ((clean === "wifi" || clean === "network" || clean === "red") && !WifiState.wifiAvailable) return;
        if ((clean === "bluetooth" || clean === "bt") && !(BluetoothState.available || Bluetooth.defaultAdapter !== null)) return;
        var isWallpapers = (clean === "wallpapers" || clean === "wallpaper" || clean === "fondos" || clean === "wallpaper_searcher" || clean === "wallhaven" || clean === "booru");
        var isTray = (clean === "tray" || clean === "systemtray" || clean === "bandeja");
        var focused = resolveFocusedScreen();
        if (isDifferentMonitor(focused)) {
            if (_panelOpen || migrateTimer.running) {
                migrateToMonitor(focused, clean, arg);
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
            if (isWallpapers && sidePanelContent.wallpaperMenuOpen) {
                if (arg !== "" && BooruService.currentProvider !== arg) {
                    sidePanelContent.openWallpaperMenu(arg);
                    return ;
                }
                close();
                return ;
            }
            if (isTray && sidePanelContent.trayMenuOpen) {
                if (arg === "__grid__") {
                    if (sidePanelContent.hasActiveTrayApp) {
                        sidePanelContent.openTrayMenu("");
                        return ;
                    }
                    close();
                    return ;
                }
                if (arg !== "" && typeof sidePanelContent.isTrayAppActive === "function" && !sidePanelContent.isTrayAppActive(arg)) {
                    sidePanelContent.openTrayMenu(arg);
                    return ;
                }
                close();
                return ;
            }
            var menuOpenProp = "";
            if (clean === "wifi" || clean === "network" || clean === "red") menuOpenProp = "wifiMenuOpen";
            else if (clean === "bluetooth" || clean === "bt") menuOpenProp = "btMenuOpen";
            else if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "vol" || clean === "mixer") menuOpenProp = "volMenuOpen";
            else if (clean === "privacy" || clean === "privacidad") menuOpenProp = "privacyMenuOpen";
            else if (clean === "recording" || clean === "grabacion" || clean === "rec") menuOpenProp = "recordingMenuOpen";
            else if (clean === "tray" || clean === "systemtray" || clean === "bandeja") menuOpenProp = "trayMenuOpen";
            else if (clean === "powerprofile" || clean === "energia" || clean === "power") menuOpenProp = "powerprofileMenuOpen";

            if (menuOpenProp && sidePanelContent[menuOpenProp]) {
                close();
                return ;
            }
        }

        open();
        Qt.callLater(function() {
            if (sidePanelContent && typeof sidePanelContent.openSubmenuByName === "function")
                sidePanelContent.openSubmenuByName(clean, arg);
        });
    }

    Connections {
        target: HyprlandEvents
        enabled: root.active || root._windowVisible
        function onFocusedMonChanged() {
            if (root._panelOpen && !migrateTimer.running) {
                var focused = root.resolveFocusedScreen();
                if (root.isDifferentMonitor(focused)) {
                    root.migrateToMonitor(focused, "");
                }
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

    Component.onDestruction: {
        openTimer.stop();
        closeTimer.stop();
        migrateTimer.stop();
        lingerUnloadTimer.stop();
        OverlayManager.unregister("sidepanel");
    }

    // PanelWindow layer-shell con slide lateral derecho
    LazyLoader {
        id: panelWinLoader
        active: root._windowVisible || root._lingerLoaded

        PanelWindow {
            id: panelWin
            readonly property alias sidePanelContent: panelCard.sidePanelContent

            screen: root.effectiveScreen
        visible: root._windowVisible
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.active
            ? ((root.hasFullscreenWindow || (root.sidePanelContent && root.sidePanelContent.wallpaperMenuOpen))
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.OnDemand)
            : WlrKeyboardFocus.None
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
            anchors.leftMargin: Math.max(0, root.leftMarginVal)
            anchors.rightMargin: Math.max(0, root.rightMarginVal)
            onClicked: {
                if (!(panelCard.sidePanelContent && panelCard.sidePanelContent.dragControllerRef && panelCard.sidePanelContent.dragControllerRef.active))
                    root.close()
            }

            Behavior on anchors.topMargin {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 10.0
                    damping: 0.65
                    mass: 1.00
                    epsilon: 0.25
                }

            }

            Behavior on anchors.bottomMargin {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 10.0
                    damping: 0.65
                    mass: 1.00
                    epsilon: 0.25
                }

            }

            Behavior on anchors.leftMargin {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 10.0
                    damping: 0.65
                    mass: 1.00
                    epsilon: 0.25
                }

            }

            Behavior on anchors.rightMargin {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 10.0
                    damping: 0.65
                    mass: 1.00
                    epsilon: 0.25
                }

            }

        }

        // Tarjeta lateral animada (Izquierda o Derecha según SidePanelConfig)
        Item {
            id: panelCard

            readonly property bool isLeftPosition: SidePanelConfig.position === "izquierda"
            width: Math.min(SidePanelConfig.panelWidth, Math.max(260, targetWidth - Math.max(0, root.leftMarginVal) - Math.max(0, root.rightMarginVal)))
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: root.topMarginVal
            anchors.bottomMargin: root.bottomMarginVal

            readonly property real targetWidth: (root.effectiveScreen && root.effectiveScreen.width > 0)
                ? root.effectiveScreen.width
                : (panelWin.width > 0 ? panelWin.width : (panelWin.screen && panelWin.screen.width > 0 ? panelWin.screen.width : 1920))
            readonly property real openX: isLeftPosition
                ? Math.max(0, root.leftMarginVal)
                : (targetWidth - width - Math.max(0, root.rightMarginVal))
            readonly property real closedX: isLeftPosition ? -(width + Math.max(0, root.leftMarginVal)) : (targetWidth + Math.max(0, root.rightMarginVal))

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

            Loader {
                id: contentLoader
                anchors.fill: parent
                active: root.active || root._windowVisible || root._lingerLoaded
                asynchronous: false
                sourceComponent: Component {
                    SidePanelContent {
                        useExternalDragGhost: true
                        trayMenuHeightEstimator: root.estimatedTrayMenuHeight
                        onCloseRequested: root.close()
                    }
                }
            }

            readonly property var sidePanelContent: contentLoader.item

            Behavior on anchors.topMargin {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 10.0
                    damping: 0.65
                    mass: 1.00
                    epsilon: 0.25
                }

            }

            Behavior on anchors.bottomMargin {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                SpringAnimation {
                    spring: 10.0
                    damping: 0.65
                    mass: 1.00
                    epsilon: 0.25
                }

            }

        }

        // Capa gráfica superior fuera del recorte de panelCard en la superficie Wayland Overlay
        Loader {
            id: externalDragGhostLoader
            anchors.fill: parent
            z: 100
            active: Boolean(root._windowVisible
                && panelCard.sidePanelContent
                && panelCard.sidePanelContent.dragControllerRef
                && panelCard.sidePanelContent.dragControllerRef.active)
            sourceComponent: Component {
                QuickSettingDragGhost {
                    anchors.fill: parent
                    dragController: panelCard.sidePanelContent.dragControllerRef
                    catalog: panelCard.sidePanelContent.catalogRef
                    panelRoot: panelCard.sidePanelContent
                    originOffsetX: panelCard.x
                    originOffsetY: panelCard.y
                    hostBoundsWidth: panelCard.width
                    hostBoundsHeight: panelCard.height
                    clampVisualOverhang: true
                }
            }
        }

        // Input mask: limita los eventos de mouse al backdrop y panelCard,
        // excluyendo el área activa del OSD solo cuando el OSD ya se desplazó fuera de panelCard.
        mask: Region {
            item: backdropMouseArea
            Region {
                readonly property bool osdOverlapsCard: panelCard.width > 0
                    && SidePanelConfig.runtimeOsdX < (panelCard.x + panelCard.width)
                    && (SidePanelConfig.runtimeOsdX + SidePanelConfig.runtimeOsdW) > panelCard.x
                    && SidePanelConfig.runtimeOsdY < (panelCard.y + panelCard.height)
                    && (SidePanelConfig.runtimeOsdY + SidePanelConfig.runtimeOsdH) > panelCard.y
                readonly property bool hasOsdMask: SidePanelConfig.runtimePanelOpen
                    && SidePanelConfig.runtimeOsdW > 0
                    && SidePanelConfig.runtimeOsdH > 0
                    && panelWin.screen !== null
                    && SidePanelConfig.runtimePanelScreen === panelWin.screen.name
                    && !osdOverlapsCard
                intersection: Intersection.Subtract
                x: hasOsdMask ? SidePanelConfig.runtimeOsdX : 0
                y: hasOsdMask ? SidePanelConfig.runtimeOsdY : 0
                width: hasOsdMask ? SidePanelConfig.runtimeOsdW : 0
                height: hasOsdMask ? SidePanelConfig.runtimeOsdH : 0
            }
            Region {
                item: panelCard
            }
        }

        }
    }

}
