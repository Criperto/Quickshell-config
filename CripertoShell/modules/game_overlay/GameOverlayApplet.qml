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
    property bool isWarmingUp: false
    property string targetScreenName: ""

    function setLastMenu(name) {
        sessionState.setLastMenu(name);
    }

    // Control de ciclo de vida, warmup y apertura
    property bool keepActive: false
    property bool preloadActive: false

    Timer {
        id: unloadTimer
        interval: 90000 // 90s de inactividad para liberar memoria
        running: !root.overlayVisible && !root.isWarmingUp && root.preloadActive
        repeat: false
        onTriggered: root.preloadActive = false
    }

    Timer {
        id: lingerTimer
        interval: 320
        repeat: false
        onTriggered: root.keepActive = false
    }

    Timer {
        id: warmupTimer
        interval: 850 // Precarga de ~850ms para escaneo y montaje antes de mostrarse
        repeat: false
        onTriggered: {
            if (root.isWarmingUp) {
                root.isWarmingUp = false;
                root.overlayVisible = true;
            }
        }
    }

    function requestOpen() {
        lingerTimer.stop();
        targetScreenName = sessionState.resolveTargetScreenName();
        sessionState.refreshLastMenu();

        // Si ya está activo en memoria (< 5 min de inactividad): apertura instantánea
        if (loader.active && !isWarmingUp) {
            root.keepActive = true;
            root.preloadActive = true;
            root.overlayVisible = true;
            return;
        }

        // Si estaba descargado/destruido: calentamiento suave para renderizar con el menú abierto
        root.isWarmingUp = true;
        root.keepActive = true;
        root.preloadActive = true;
        warmupTimer.restart();
    }

    function requestClose() {
        if (isWarmingUp) {
            isWarmingUp = false;
            warmupTimer.stop();
        }
        overlayVisible = false;
    }

    function toggle() {
        if (overlayVisible || isWarmingUp) {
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

    IpcHandler {
        target: "gameOverlay"
        function toggle() { root.toggle(); }
        function show()   { root.requestOpen(); }
        function hide()   { root.requestClose(); }
    }

    LazyLoader {
        id: loader
        active: root.preloadActive || root.keepActive

        Variants {
            model: Quickshell.screens
            GameOverlay {
                property var modelData
                screen:           modelData
                visible:          root.overlayVisible
                side:             sessionState.side
                sideFilePath:     sessionState.sideFilePath
                savedOrder:       sessionState.savedOrder
                targetScreenName: root.targetScreenName
                initialMenuName:  sessionState.lastMenuName
                onMenuSelected:   (menuFile) => root.setLastMenu(menuFile)
                onCloseRequested: root.requestClose()
            }
        }
    }
}
