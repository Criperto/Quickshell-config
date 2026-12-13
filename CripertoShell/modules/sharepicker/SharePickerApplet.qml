// SharePickerApplet.qml — Receptor residente vía socket UNIX para qs-share-picker.
// Expone $XDG_RUNTIME_DIR/qs-share-picker.sock y delega la UI en OverviewApplet.

import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Scope {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ("/run/user/" + (Quickshell.env("UID") || "1000"))
    readonly property string socketPath: runtimeDir + "/qs-share-picker.sock"

    property var _activeSocket: null
    property bool _destroyed: false

    function _replyAndClose(sock, line) {
        if (!sock) return
        if (sock.connected) {
            sock.write(line + "\n")
            sock.flush()
            sock.connected = false
        }
    }

    Connections {
        target: SharePickerState
        function onResponded(responseJson) {
            var sock = root._activeSocket
            root._activeSocket = null
            if (sock) {
                root._replyAndClose(sock, responseJson)
            }
        }
    }

    IpcHandler {
        target: "sharepicker"

        function isActive(): bool {
            return SharePickerState.active
        }

        function cancel() {
            if (SharePickerState.active) {
                SharePickerState.cancel()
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
                    root._activeSocket = null
                    if (SharePickerState.active) {
                        SharePickerState.cancel()
                    }
                }
            }

            parser: SplitParser {
                onRead: msg => {
                    if (root._destroyed) return
                    if (SharePickerState.active && root._activeSocket !== null) {
                        root._replyAndClose(clientSock, JSON.stringify({ status: "cancel" }))
                        return
                    }
                    var payload = {}
                    if (msg && msg.trim() !== "") {
                        try {
                            var parsed = JSON.parse(msg)
                            if (parsed && typeof parsed === "object") {
                                payload = parsed
                            }
                        } catch (e) {}
                    }
                    root._activeSocket = clientSock
                    OverviewState.refreshClients()
                    SharePickerState.openFromPayload(payload)
                }
            }
        }
    }

    Component.onDestruction: {
        root._destroyed = true
        if (root._activeSocket) {
            var sock = root._activeSocket
            root._activeSocket = null
            root._replyAndClose(sock, JSON.stringify({ status: "cancel" }))
        }
        if (SharePickerState.active) {
            SharePickerState.cancel()
        }
    }
}
