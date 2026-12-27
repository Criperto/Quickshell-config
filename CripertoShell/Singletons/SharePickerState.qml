// SharePickerState.qml — Singleton de estado del selector de compartición de pantalla (XDPH).
// Alimenta la vista embebida en OverviewApplet y el fallback standalone.

pragma Singleton
import QtQuick
import Quickshell
import CripertoShell 1.0

Singleton {
    id: root

    property bool active: false
    property bool immediateHide: false
    property bool allowToken: false
    property bool rememberChoice: false
    property string activeTab: "screens"
    property string searchQuery: ""

    property var outputs: []
    property var windows: []
    property var workspaces: []

    signal responded(string responseJson)

    Component.onCompleted: {
        OverlayManager.register("sharepicker", function() {
            if (root.active) root.cancel()
        }, OverlayManager.tierSystem)
    }

    function _normalizeAddr(addr) {
        if (!addr) return ""
        var s = String(addr).trim().toLowerCase()
        if (s === "") return ""
        return s.indexOf("0x") === 0 ? s : ("0x" + s)
    }

    function openFromPayload(payload) {
        if (OverlayManager.isLocked) {
            root.responded(JSON.stringify({ status: "cancel" }))
            return
        }
        var p = (payload && typeof payload === "object") ? payload : ({})
        var rawOutputs = Array.isArray(p.outputs) ? p.outputs : []
        var rawWindows = Array.isArray(p.windows) ? p.windows : []
        var rawWorkspaces = Array.isArray(p.workspaces) ? p.workspaces : []

        var normWindows = []
        for (var i = 0; i < rawWindows.length; i++) {
            var w = rawWindows[i]
            if (!w || !w.handle) continue
            var cls = (w["class"] !== undefined) ? String(w["class"]) : ""
            var ttl = (w.title !== undefined) ? String(w.title) : ""
            normWindows.push({
                handle: String(w.handle),
                windowClass: cls,
                title: ttl,
                address: root._normalizeAddr(w.address),
                searchHay: OverviewState.windowSearchText(cls, ttl)
            })
        }

        root.immediateHide = false
        root.allowToken = Boolean(p.allowToken)
        // Emitir r/ siempre para que sesiones transitorias (persist_mode=1 en Chromium/Discord)
        // reciban su restore_token de sesión y no reabran el picker en el segundo flujo.
        root.rememberChoice = true
        root.outputs = rawOutputs
        root.windows = normWindows
        root.workspaces = rawWorkspaces
        root.searchQuery = ""

        if (rawOutputs.length > 0) {
            root.activeTab = "screens"
        } else if (normWindows.length > 0) {
            root.activeTab = "windows"
        } else if (rawWorkspaces.length > 0) {
            root.activeTab = "workspaces"
        } else {
            root.activeTab = "region"
        }

        // Activar primero SharePickerState para que OverviewApplet._anyModeActive
        // permanezca true sin parpadeo si Overview ya estaba abierto.
        OverlayManager.acquireBlocker("sharepicker", OverlayManager.tierSystem, "overview")
        root.active = true
        if (OverviewState.visible) {
            OverviewState.close()
        }
    }

    function selectItem(kind, id) {
        if (!root.active) return
        root.immediateHide = false
        var res = JSON.stringify({
            status: "select",
            kind: String(kind || ""),
            id: String(id || ""),
            remember: Boolean(root.rememberChoice)
        })
        root.active = false
        OverlayManager.releaseBlocker("sharepicker")
        root.responded(res)
    }

    function selectRegion() {
        if (!root.active) return
        root.immediateHide = true
        var res = JSON.stringify({
            status: "region",
            remember: Boolean(root.rememberChoice)
        })
        root.active = false
        OverlayManager.releaseBlocker("sharepicker")
        root.responded(res)
    }

    function cancel() {
        if (!root.active) return
        root.immediateHide = false
        var res = JSON.stringify({ status: "cancel" })
        root.active = false
        OverlayManager.releaseBlocker("sharepicker")
        root.responded(res)
    }
}
