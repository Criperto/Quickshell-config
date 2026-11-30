import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import "."

// WLogoutApplet.qml — Menú de sesión residente embebido en CripertoShell.
// Carga bajo demanda mediante LazyLoader (0 superficies layer-shell en arranque)
// con caché temporal en RAM (60s tras cerrar) para re-aperturas instantáneas.
Scope {
    id: root

    property bool blocked: false

    property bool _open: false
    property bool _animOpen: false
    property bool _keepActive: false
    property bool _preloadActive: false
    property int _openSeq: 0

    readonly property bool isOpen: root._open

    function open() {
        if (root.blocked || root._open) return;

        unloadTimer.stop();
        lingerTimer.stop();

        root._openSeq += 1;
        var seq = root._openSeq;

        root._preloadActive = true;
        root._keepActive = true;
        root._open = true;

        if (loader.item) {
            loader.item.cancelConfirmation();
            loader.item.refreshActiveScreen();
            Qt.callLater(function() {
                if (root._open && root._openSeq === seq) {
                    root._animOpen = true;
                }
            });
        }
    }

    function close() {
        if (!root._open && !root._animOpen) return;

        if (loader.item) {
            loader.item.cancelConfirmation();
        }
        root._openSeq += 1;
        root._open = false;
        root._animOpen = false;

        lingerTimer.interval = (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 16;
        lingerTimer.restart();
    }

    function toggle() {
        if (root._open) {
            close();
        } else {
            open();
        }
    }

    onBlockedChanged: {
        if (root.blocked && (root._open || root._animOpen)) {
            root._openSeq += 1;
            root._open = false;
            root._animOpen = false;
            lingerTimer.stop();
            root._keepActive = false;
        }
    }

    Timer {
        id: lingerTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (!root._open) {
                root._keepActive = false;
            }
        }
    }

    Timer {
        id: unloadTimer
        interval: 60000 // Libera árbol QML y superficies tras 60s de inactividad
        running: !root._open && !root._keepActive && root._preloadActive
        repeat: false
        onTriggered: {
            if (!root._open && !root._keepActive) {
                root._preloadActive = false;
            }
        }
    }

    Component.onDestruction: {
        lingerTimer.stop();
        unloadTimer.stop();
    }

    IpcHandler {
        target: "wlogout"

        function open(): string {
            if (root.blocked) return "blocked";
            root.open();
            return "ok";
        }

        function close(): string {
            root.close();
            return "ok";
        }

        function toggle(): string {
            if (root.blocked && !root._open) return "blocked";
            root.toggle();
            return root._open ? "opened" : "closed";
        }

        function isOpen(): bool {
            return root.isOpen;
        }
    }

    LazyLoader {
        id: loader
        active: root._keepActive || root._preloadActive

        onItemChanged: {
            if (item) {
                item.refreshActiveScreen();
                var seq = root._openSeq;
                Qt.callLater(function() {
                    if (root._open && root._openSeq === seq) {
                        root._animOpen = true;
                    }
                });
            }
        }

        WLogout {
            open: root._animOpen
            windowVisible: root._keepActive
            onCloseRequested: root.close()
        }
    }
}
