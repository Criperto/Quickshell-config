import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

// SlurpApplet.qml — Selector de área residente embebido en CripertoShell.
// Expone un SocketServer UNIX en $XDG_RUNTIME_DIR/qs-slurp.sock para abrir en
// pocos milisegundos sin arranque en frío de QML ni carga duplicada de singletons,
// instanciando las superficies layer-shell únicamente durante la selección.

Scope {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ("/run/user/" + (Quickshell.env("UID") || "1000"))
    readonly property string socketPath: runtimeDir + "/qs-slurp.sock"

    property bool active: false
    property var _activeSocket: null
    property var _requestCfg: ({})
    property bool _destroyed: false

    onActiveChanged: {
        if (root.active) {
            OverlayManager.acquireBlocker("slurp", OverlayManager.tierSystem, "", true);
        } else {
            OverlayManager.releaseBlocker("slurp");
        }
    }

    Component.onCompleted: {
        OverlayManager.register("slurp", function() {
            if (root.active) root._finishActive("CANCEL");
        }, OverlayManager.tierSystem);
    }

    function _resolveColor(raw, fallback) {
        if (typeof raw === "string" && raw.trim() !== "") {
            return Qt.color(raw.trim());
        }
        return fallback;
    }

    function _resolveOpacity(raw, fallback) {
        if (raw === undefined || raw === null || raw === "") return fallback;
        var v = Number(raw);
        return (!isNaN(v) && v >= 0 && v <= 1) ? v : fallback;
    }

    function _replyAndClose(sock, line) {
        if (!sock) return;
        if (sock.connected) {
            sock.write(line + "\n");
            sock.flush();
            sock.connected = false;
        }
    }

    function _finishActive(line) {
        var sock = root._activeSocket;
        root._activeSocket = null;
        root.active = false;
        root._requestCfg = ({});
        root._replyAndClose(sock, line);
    }

    IpcHandler {
        target: "slurp"

        function isActive(): bool {
            return root.active;
        }

        function cancel() {
            if (root.active) {
                root._finishActive("CANCEL");
            }
        }
    }

    SocketServer {
        id: server
        active: !root._destroyed
        path: root.socketPath

        handler: Socket {
            id: clientSock

            onConnectedChanged: {
                if (!connected && root._activeSocket === clientSock) {
                    root._activeSocket = null;
                    root.active = false;
                    root._requestCfg = ({});
                }
            }

            parser: SplitParser {
                onRead: msg => {
                    if (root._destroyed) return;
                    if (OverlayManager.isLocked || (root.active && root._activeSocket !== null)) {
                        root._replyAndClose(clientSock, "CANCEL");
                        return;
                    }
                    var cfg = {};
                    if (msg && msg.trim() !== "") {
                        try {
                            var parsed = JSON.parse(msg);
                            if (parsed && typeof parsed === "object") cfg = parsed;
                        } catch (e) {}
                    }
                    root._activeSocket = clientSock;
                    root._requestCfg = cfg;
                    root.active = true;
                }
            }
        }
    }

    Loader {
        id: overlayLoader
        active: root.active

        sourceComponent: SlurpOverlay {
            runtimeDir: root.runtimeDir
            imagePaths: (root._requestCfg && root._requestCfg.imagePaths) ? root._requestCfg.imagePaths : ({})
            bgColor: root._resolveColor(root._requestCfg ? root._requestCfg.bgColor : "", Theme.surface)
            bgOpacity: root._resolveOpacity(root._requestCfg ? root._requestCfg.bgOpacity : undefined, 0.6)
            borderColor: root._resolveColor(root._requestCfg ? root._requestCfg.borderColor : "", Theme.accent)
            bubbleColor: Theme.color0
            textColor: Theme.text
            fontFamily: Theme.fontFamily
            fontSize: Theme.fontSizeTitle
            showMagnifier: (root._requestCfg && root._requestCfg.showMagnifier !== undefined) ? Boolean(root._requestCfg.showMagnifier) : true
            animationsEnabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

            onSelectionFinished: res => root._finishActive("SELECTION:" + res)
            onCancelled: root._finishActive("CANCEL")
        }
    }

    Component.onDestruction: {
        root._destroyed = true;
        if (root._activeSocket) {
            root._finishActive("CANCEL");
        }
        OverlayManager.unregister("slurp");
    }
}
