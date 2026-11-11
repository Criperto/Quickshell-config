import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import CripertoShell 1.0
Item {
    id: controller

    required property ShellScreen screen

    readonly property var monitor: HyprlandEvents.getMonitor(screen)

    // Trigger reactivo: fuerza re-evaluación de activeWsId cuando cambia el
    // workspace activo del monitor. Sin esto, getActiveWorkspaceId() (función
    // imperativa) no se re-invoca si los toplevels no cambian.
    readonly property int _wsTrigger: monitor?.activeWorkspace?.id ?? -1

    readonly property int activeWsId: {
        var _t = _wsTrigger
        return HyprlandEvents.getActiveWorkspaceId(screen, -1)
    }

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
    readonly property bool hasFullscreenWindow: (monitor && monitor.activeWorkspace && monitor.activeWorkspace.hasFullscreen) ? true : false
    property bool anyOverlap: false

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

    onActiveWsIdChanged: {
        updateTimer.restart()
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
    }
}
