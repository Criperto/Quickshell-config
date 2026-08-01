import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../.."

Item {
    id: controller

    required property ShellScreen screen

    readonly property var monitor: {
        var mons = Hyprland.monitors?.values ?? []
        for (var i = 0; i < mons.length; i++) {
            if (mons[i].name === screen.name) return mons[i]
        }
        return null
    }

    readonly property int activeWsId: monitor?.activeWorkspace?.id ?? -1

    readonly property rect barRect: {
        var monX = monitor?.x ?? 0
        var monY = monitor?.y ?? 0
        var barH = BarStyleConfig.barHeight
        if (BarStyleConfig.barPosition === "bottom")
            return Qt.rect(monX, monY + screen.height - barH, screen.width, barH)
        return Qt.rect(monX, monY, screen.width, barH)
    }

    property var currentWsToplevels: []
    property bool hasFullscreenWindow: false
    property bool anyOverlap: false

    Timer {
        id: updateTimer
        interval: 35
        repeat: false
        onTriggered: controller.recalculate()
    }

    Connections {
        target: Hyprland.toplevels
        function onValuesChanged() { updateTimer.restart() }
    }

    Connections {
        target: HyprlandEvents
        function onFullscreenChanged() { updateTimer.restart() }
    }

    onActiveWsIdChanged: updateTimer.restart()

    function recalculate() {
        var activeWs = activeWsId
        var out = []
        var tls = Hyprland.toplevels?.values ?? []
        var hasFs = false
        var overlap = false

        var monX = monitor?.x ?? 0
        var monY = monitor?.y ?? 0
        var barH = BarStyleConfig.barHeight
        var bRect = (BarStyleConfig.barPosition === "bottom")
            ? Qt.rect(monX, monY + screen.height - barH, screen.width, barH)
            : Qt.rect(monX, monY, screen.width, barH)

        for (var i = 0; i < tls.length; i++) {
            var t = tls[i]
            if ((t.workspace?.id ?? -2) === activeWs) {
                out.push(t)
                var c = t.lastIpcObject
                var isFs = (t.fullscreen === true) || (c && (c.fullscreen === true || c.fullscreen === 1 || (c.fullscreenMode !== undefined && c.fullscreenMode > 0)))
                if (isFs) hasFs = true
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
        hasFullscreenWindow = hasFs
        anyOverlap = overlap
    }

    Component.onCompleted: recalculate()
}
