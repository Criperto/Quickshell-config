// TabCycle.qml — singleton background del ciclado Alt+Tab.
//
// Responsabilidades:
//  • Cachear lista de ventanas ordenadas (xy / yx / mru, ver OverviewState).
//  • Despachar focus INMEDIATO en cada Tab — sin abrir overview.
//  • Provee el state visible (active, address) que WindowThumb usa para
//    pintar el highlight, y que OverviewApplet usa para gate del search.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0

Singleton {
    id: root

    // ── Estado runtime ───────────────────────────────────────────────────
    property bool active: false
    property string address: ""
    property var list: []
    property int index: -1

    // Config delegada a OverviewState (un solo archivo de overview.conf).
    readonly property string cycleOrder: OverviewState.tabCycleOrder
    readonly property bool restoreCursor: OverviewState.tabCycleRestoreCursor
    readonly property bool cycleReverse: OverviewState.tabCycleReverse

    // Detecta cambio externo de ventana/workspace durante ciclo activo → reset.
    readonly property string watchedToplevelAddr: HyprlandEvents.activeWindowAddress
    onWatchedToplevelAddrChanged: {
        if (!root.active) return
        if (watchedToplevelAddr !== "" && watchedToplevelAddr !== root.address) root._reset()
    }

    // ── Ordenamiento ─────────────────────────────────────────────────────
    function buildList() {
        var arr = []
        var clients = OverviewState.clientsByAddr || {}
        for (var addr in clients) {
            var c = clients[addr]
            if (!c || !c.workspace || c.workspace.id < 0) continue
            if (!c.at || !c.size) continue
            arr.push({
                address: addr,
                ws: c.workspace.id,
                x: c.at[0] | 0,
                y: c.at[1] | 0,
                fh: (typeof c.focusHistoryID === "number") ? c.focusHistoryID : Number.MAX_SAFE_INTEGER
            })
        }
        var order = root.cycleOrder
        arr.sort(function(a, b) {
            if (order === "mru") return a.fh - b.fh
            if (a.ws !== b.ws) return a.ws - b.ws
            if (order === "yx") {
                if (a.y !== b.y) return a.y - b.y
                return a.x - b.x
            }
            if (a.x !== b.x) return a.x - b.x
            return a.y - b.y
        })
        return arr
    }

    function advance(forward) {
        // Refresh async en cada Tab — la data llega para el próximo advance.
        clientsRefresh.running = false
        clientsRefresh.running = true

        if (!root.active) {
            root.list = buildList()
            if (root.list.length === 0) return
            var focusedAddr = HyprlandEvents.activeWindowAddress || ""
            if (!focusedAddr) {
                var clients = OverviewState.clientsByAddr || {}
                for (var a in clients) {
                    if (clients[a] && clients[a].focusHistoryID === 0) {
                        focusedAddr = a
                        break
                    }
                }
            }
            if (focusedAddr && !focusedAddr.startsWith("0x")) focusedAddr = "0x" + focusedAddr
            var start = -1
            for (var i = 0; i < root.list.length; i++) {
                if (root.list[i].address === focusedAddr) { start = i; break }
            }
            if (start === -1 && root.cycleOrder === "mru" && root.list.length > 0) {
                start = 0
            }
            root.index = start
            root.active = true
        } else {
            // Rebuild preservando la ventana actualmente seleccionada.
            var prevAddr = root.address
            root.list = buildList()
            if (root.list.length === 0) { _reset(); return }
            var newIdx = -1
            for (var j = 0; j < root.list.length; j++) {
                if (root.list[j].address === prevAddr) { newIdx = j; break }
            }
            root.index = newIdx
        }

        var n = root.list.length
        if (n === 0) return
        var fwd = root.cycleReverse ? !forward : forward
        root.index = ((root.index + (fwd ? 1 : -1)) % n + n) % n
        root.address = root.list[root.index].address

        _dispatchFocus(root.address)
    }

    function _dispatchFocus(addr) {
        if (!addr) return
        if (root.restoreCursor) {
            Quickshell.execDetached([
                "bash", "-c",
                "pos=$(hyprctl cursorpos); " +
                "cx=$(echo \"$pos\" | cut -d, -f1 | tr -d ' '); " +
                "cy=$(echo \"$pos\" | cut -d, -f2 | tr -d ' '); " +
                "hyprctl dispatch \"hl.dsp.focus({window=\\\"address:" + addr + "\\\"})\"; " +
                "hyprctl dispatch \"hl.dsp.cursor.move({x=$cx,y=$cy})\""
            ])
        } else {
            Hyprland.dispatch('hl.dsp.focus({window="address:' + addr + '"})')
        }
    }

    function confirm() {
        if (!root.active) return
        _reset()
    }

    function cancel() {
        if (!root.active) return
        _reset()
    }

    function _reset() {
        root.active = false
        root.address = ""
        root.list = []
        root.index = -1
    }

    Connections {
        target: OverviewState
        function onClientsByAddrChanged() {
            if (!root.active) return
            var prevAddr = root.address
            root.list = buildList()
            if (root.list.length === 0) { root._reset(); return }
            var newIdx = -1
            for (var j = 0; j < root.list.length; j++) {
                if (root.list[j].address === prevAddr) { newIdx = j; break }
            }
            root.index = newIdx
        }
    }

    // Polling mientras el ciclo está activo para detectar ventanas nuevas/cerradas.
    Timer {
        interval: 500
        repeat: true
        running: root.active
        onTriggered: {
            clientsRefresh.running = false
            clientsRefresh.running = true
        }
    }

    Process {
        id: clientsRefresh
        command: ["hyprctl", "clients", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text || text.trim() === "") return
                try {
                    var arr = JSON.parse(text)
                    var map = ({})
                    for (var i = 0; i < arr.length; i++) {
                        var c = arr[i]
                        var a = c.address
                        if (a && !a.startsWith("0x")) a = "0x" + a
                        map[a] = c
                        if (c.focusHistoryID === 0 && (!HyprlandEvents.activeWindowAddress || HyprlandEvents.activeWindowAddress === "")) {
                            HyprlandEvents.activeWindowAddress = a
                        }
                    }
                    OverviewState.clientsByAddr = map
                } catch (e) {
                    console.warn("[TabCycle] hyprctl parse error:", e)
                }
            }
        }
    }

    Component.onCompleted: clientsRefresh.running = true
}
