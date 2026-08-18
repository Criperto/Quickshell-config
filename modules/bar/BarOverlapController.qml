import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import quickshell 1.0
Item {
    id: controller

    required property ShellScreen screen

    readonly property var monitor: {
        var mons = Hyprland.monitors?.values ?? []
        var sName = screen?.name ?? ""
        if (!sName) return null
        for (var i = 0; i < mons.length; i++) {
            if (mons[i].name === sName) return mons[i]
        }
        return null
    }

    readonly property int activeWsId: monitor?.activeWorkspace?.id ?? -1

    readonly property rect barRect: {
        var monX = monitor?.x ?? 0
        var monY = monitor?.y ?? 0
        var barH = BarStyleConfig.barHeight
        var sW = screen?.width ?? 1920
        var sH = screen?.height ?? 1080
        if (BarStyleConfig.barPosition === "bottom")
            return Qt.rect(monX, monY + sH - barH, sW, barH)
        return Qt.rect(monX, monY, sW, barH)
    }

    property var currentWsToplevels: []
    property bool hasFullscreenWindow: false
    property bool anyOverlap: false

    // ── Detección de fullscreen vía query directo ────────────────────────
    // lastIpcObject no se actualiza cuando cambia el estado de fullscreen
    // (solo refleja el snapshot del momento en que se creó el toplevel).
    // Usamos hyprctl activeworkspace -j que reporta hasfullscreen en tiempo real.

    property string _fsStdout: ""

    Process {
        id: fsQueryProcess
        command: ["hyprctl", "activeworkspace", "-j"]
        running: false
        stdout: SplitParser {
            onRead: function(line) {
                controller._fsStdout += line
            }
        }
        onExited: {
            try {
                var json = JSON.parse(controller._fsStdout)
                if (json.id === controller.activeWsId) {
                    controller.hasFullscreenWindow = !!json.hasfullscreen
                }
            } catch(e) {}
            controller._fsStdout = ""
        }
    }

    Timer {
        id: fsDebounceTimer
        interval: 40
        repeat: false
        onTriggered: controller.queryFullscreen()
    }

    function queryFullscreen() {
        if (fsQueryProcess.running) return
        _fsStdout = ""
        fsQueryProcess.running = true
    }

    // ── Timers ──────────────────────────────────────────────────────────
    Timer {
        id: updateTimer
        interval: 35
        repeat: false
        onTriggered: controller.recalculate()
    }

    // ── Conexiones reactivas ────────────────────────────────────────────
    Connections {
        target: Hyprland.toplevels
        function onValuesChanged() { updateTimer.restart() }
    }

    Connections {
        target: HyprlandEvents
        function onFullscreenChanged() {
            // Query directo: el evento fullscreen>> indica que algo cambió,
            // consultamos a Hyprland el estado real del workspace activo.
            fsDebounceTimer.restart()
        }
    }

    onActiveWsIdChanged: {
        updateTimer.restart()
        fsDebounceTimer.restart()
    }

    function recalculate() {
        var activeWs = activeWsId
        var out = []
        var tls = Hyprland.toplevels?.values ?? []
        var overlap = false

        var monX = monitor?.x ?? 0
        var monY = monitor?.y ?? 0
        var barH = BarStyleConfig.barHeight
        var sW = screen?.width ?? 1920
        var sH = screen?.height ?? 1080
        var bRect = (BarStyleConfig.barPosition === "bottom")
            ? Qt.rect(monX, monY + sH - barH, sW, barH)
            : Qt.rect(monX, monY, sW, barH)

        for (var i = 0; i < tls.length; i++) {
            var t = tls[i]
            if ((t.workspace?.id ?? -2) === activeWs) {
                out.push(t)
                var c = t.lastIpcObject
                if (c) {
                    if (!c.floating) {
                        overlap = true
                    } else if (!overlap) {
                        var at = c.at; var sz = c.size
                        if (at && sz && at.length >= 2 && sz.length >= 2) {
                            var r = Qt.rect(at[0], at[1], sz[0], sz[1])
                            if (r.x + r.width  > bRect.x && r.x < bRect.x + bRect.width
                             && r.y + r.height > bRect.y && r.y < bRect.y + bRect.height)
                                overlap = true
                        }
                    }
                }
            }
        }

        currentWsToplevels = out
        anyOverlap = overlap
        // No tocamos hasFullscreenWindow aquí — es gestionado por queryFullscreen()
    }

    Component.onCompleted: {
        recalculate()
        queryFullscreen()
    }

    Component.onDestruction: {
        fsQueryProcess.running = false
    }
}
