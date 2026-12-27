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
    property int _preparedSeq: -1
    property string _pendingOpenAction: ""

    readonly property bool isOpen: root._open

    function _prepareItem(item) {
        if (!item || root._preparedSeq === root._openSeq) return;
        root._preparedSeq = root._openSeq;

        var act = root._pendingOpenAction;
        root._pendingOpenAction = "";
        if (act !== "") {
            item.armAction(act);
        } else {
            item.cancelConfirmation();
        }
        item.refreshActiveScreen();

        var seq = root._openSeq;
        Qt.callLater(function() {
            if (root._open && root._openSeq === seq) {
                root._animOpen = true;
            }
        });
    }

    function open() {
        openAction("");
    }

    function openAction(actionId: string) {
        if (root.blocked || !OverlayManager.requestOpen("wlogout")) return;
        var act = (actionId || "").trim();

        if (root._open) {
            if (loader.item && act !== "") {
                if (!loader.item.pendingButton || loader.item.pendingButton.actionId !== act) {
                    loader.item.armAction(act);
                } else if (GeneralConfig.powerKeyDoublePressConfirm) {
                    loader.item.activateButton(loader.item.pendingButton);
                }
            }
            return;
        }

        unloadTimer.stop();
        lingerTimer.stop();

        root._openSeq += 1;
        root._pendingOpenAction = act;

        root._preloadActive = true;
        root._keepActive = true;
        root._open = true;

        if (loader.item) {
            root._prepareItem(loader.item);
        }
    }

    function close() {
        OverlayManager.release("wlogout");
        if (!root._open && !root._animOpen) return;

        root._openSeq += 1;
        root._pendingOpenAction = "";
        root._open = false;
        root._animOpen = false;

        lingerTimer.interval = (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 16;
        lingerTimer.restart();
    }

    function closeImmediate() {
        root._openSeq += 1;
        root._pendingOpenAction = "";
        lingerTimer.stop();
        root._keepActive = false;
        root._animOpen = false;
        root._open = false;
        OverlayManager.release("wlogout");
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
            root.closeImmediate();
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

    Component.onCompleted: {
        OverlayManager.register("wlogout", function(immediate) {
            if (immediate) root.closeImmediate();
            else root.close();
        }, OverlayManager.tierInteractive);
    }

    Component.onDestruction: {
        lingerTimer.stop();
        unloadTimer.stop();
        OverlayManager.unregister("wlogout");
    }

    IpcHandler {
        target: "wlogout"

        function open(): string {
            if (root.blocked) return "blocked";
            root.open();
            return "ok";
        }

        function openAction(actionId: string): string {
            if (root.blocked) return "blocked";
            root.openAction(actionId);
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
            if (item && root._open) {
                root._prepareItem(item);
            }
        }

        WLogout {
            open: root._animOpen
            windowVisible: root._keepActive
            onCloseRequested: root.close()
            onCloseImmediateRequested: root.closeImmediate()
        }
    }
}
