import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0

Scope {
    id: root

    GameOverlaySessionState {
        id: sessionState
    }

    property bool overlayVisible: false
    property bool isOpening: false
    property ShellScreen targetScreen: null
    property string targetScreenName: ""
    readonly property bool hasMultipleScreens: (Quickshell.screens ? Quickshell.screens.length : 0) > 1
    property bool targetHasFullscreen: false
    property string _mountedScreenName: ""
    property bool _recreatingForScreen: false

    function setLastMenu(name) {
        sessionState.setLastMenu(name);
    }

    // Control de ciclo de vida, apertura en frío (1 frame) y descarga por inactividad
    property bool keepActive: false
    property bool preloadActive: false

    Timer {
        id: unloadTimer
        interval: 90000 // 90s de inactividad para liberar memoria
        running: !root.overlayVisible && !root.isOpening && root.preloadActive
        repeat: false
        onTriggered: {
            root.preloadActive = false;
            root._mountedScreenName = "";
        }
    }

    Timer {
        id: lingerTimer
        interval: 320
        repeat: false
        onTriggered: root.keepActive = false
    }

    Timer {
        id: openTimer
        interval: 16 // 1 frame para completar el montaje inicial antes de mapear en Wayland
        repeat: false
        onTriggered: {
            if (root.isOpening) {
                root.isOpening = false;
                root.overlayVisible = true;
            }
        }
    }

    function requestOpen() {
        if (!OverlayManager.requestOpen("game_overlay")) return;
        lingerTimer.stop();
        var nextScreen = sessionState.resolveTargetScreen();
        if (!nextScreen) return;

        var nextName = nextScreen.name || "";
        sessionState.refreshLastMenu();
        root.targetHasFullscreen = sessionState.hasFullscreenOnScreen(nextName);

        // Si el overlay precargado pertenecía a otro monitor, recrear limpio en el nuevo output
        if (loader.active && root._mountedScreenName !== "" && root._mountedScreenName !== nextName) {
            root._recreatingForScreen = true;
            root.targetScreen = nextScreen;
            root.targetScreenName = nextName;
            root._mountedScreenName = nextName;
            root.isOpening = true;
            root.keepActive = true;
            root.preloadActive = true;
            Qt.callLater(function() {
                root._recreatingForScreen = false;
                if (root.isOpening)
                    openTimer.restart();
            });
            return;
        }

        root.targetScreen = nextScreen;
        root.targetScreenName = nextName;
        root._mountedScreenName = nextName;

        // Si ya está activo en memoria en la misma pantalla: apertura instantánea
        if (loader.active && loader.item && !root.isOpening) {
            root.keepActive = true;
            root.preloadActive = true;
            if (loader.item.activeMenu < 0 && sessionState.lastMenuName !== "") {
                loader.item.applyInitialMenu();
            }
            root.overlayVisible = true;
            return;
        }

        // Si estaba descargado/destruido: montar en 1 frame con el último submenú ya activo
        root.isOpening = true;
        root.keepActive = true;
        root.preloadActive = true;
        openTimer.restart();
    }

    function requestClose() {
        if (isOpening) {
            isOpening = false;
            openTimer.stop();
        }
        overlayVisible = false;
        OverlayManager.release("game_overlay");
    }

    function closeImmediate() {
        openTimer.stop();
        lingerTimer.stop();
        isOpening = false;
        overlayVisible = false;
        keepActive = false;
        OverlayManager.release("game_overlay");
    }

    function toggle() {
        if (overlayVisible || isOpening) {
            requestClose();
        } else {
            requestOpen();
        }
    }

    onOverlayVisibleChanged: {
        if (overlayVisible) {
            lingerTimer.stop();
            root.keepActive = true;
            root.preloadActive = true;
        } else {
            lingerTimer.restart();
        }
    }

    Component.onCompleted: {
        OverlayManager.register("game_overlay", function(immediate) {
            if (immediate) root.closeImmediate();
            else root.requestClose();
        }, OverlayManager.tierInteractive);
    }

    Component.onDestruction: {
        unloadTimer.stop();
        lingerTimer.stop();
        openTimer.stop();
        OverlayManager.unregister("game_overlay");
    }

    IpcHandler {
        target: "gameOverlay"
        function toggle() { root.toggle(); }
        function show()   { root.requestOpen(); }
        function hide()   { root.requestClose(); }
    }

    LazyLoader {
        id: loader
        active: (root.preloadActive || root.keepActive) && !root._recreatingForScreen && root.targetScreen !== null

        GameOverlay {
            screen:              root.targetScreen
            visible:             root.overlayVisible
            side:                sessionState.side
            sideFilePath:        sessionState.sideFilePath
            savedOrder:          sessionState.savedOrder
            targetScreenName:    root.targetScreenName
            hasMultipleScreens:  root.hasMultipleScreens
            targetHasFullscreen: root.targetHasFullscreen
            initialMenuName:     sessionState.lastMenuName
            onMenuSelected:      (menuFile) => root.setLastMenu(menuFile)
            onCloseRequested:    root.requestClose()
        }
    }
}
