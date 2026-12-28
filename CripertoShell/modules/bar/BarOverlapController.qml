import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import CripertoShell 1.0
Item {
    id: controller

    required property ShellScreen screen

    readonly property var monitor: HyprlandEvents.getMonitor(screen)

    readonly property string _screenName: (screen && screen.name) ? screen.name : ""
    readonly property var _screenCfg: BarStyleConfig.effectiveConfigForScreen(_screenName)
    readonly property string _effPos: (_screenCfg && _screenCfg.barPosition) ? _screenCfg.barPosition : BarStyleConfig.barPosition
    readonly property int _effHeight: (_screenCfg && _screenCfg.barHeight) ? _screenCfg.barHeight : BarStyleConfig.barHeight
    readonly property bool _effAutoHide: (_screenCfg && _screenCfg.autoHide !== undefined) ? !!_screenCfg.autoHide : BarStyleConfig.autoHide

    // Reactive trigger: force activeWsId re-evaluation on workspace change
    readonly property int _wsTrigger: (monitor && monitor.activeWorkspace && monitor.activeWorkspace.id !== undefined) ? monitor.activeWorkspace.id : -1

    readonly property int activeWsId: {
        var _t = _wsTrigger
        return HyprlandEvents.getActiveWorkspaceId(screen, -1)
    }

    property int _fsTick: 0
    Connections {
        target: HyprlandEvents
        function onFullscreenChanged() {
            controller._fsTick++
            if (controller._effAutoHide) updateTimer.restart()
        }
    }

    readonly property bool hasFullscreenWindow: {
        var _t = HyprlandEvents.monitorsVersion + HyprlandEvents.workspacesVersion + controller._fsTick
        if (monitor && monitor.activeWorkspace && monitor.activeWorkspace.hasFullscreen !== undefined) {
            return !!monitor.activeWorkspace.hasFullscreen
        }
        var ws = controller.activeWsId
        if (ws > 0 && Hyprland.toplevels && Hyprland.toplevels.values) {
            var tls = Hyprland.toplevels.values
            for (var i = 0; i < tls.length; i++) {
                var t = tls[i]
                var tWs = (t && t.workspace && t.workspace.id !== undefined) ? t.workspace.id : -2
                if (tWs === ws && t.lastIpcObject && Number(t.lastIpcObject.fullscreen) >= 1) {
                    return true
                }
            }
        }
        return false
    }
    property bool anyOverlap: false

    Timer {
        id: updateTimer
        interval: 35
        repeat: false
        onTriggered: controller.recalculate()
    }

    Connections {
        target: Hyprland.toplevels
        enabled: controller._effAutoHide
        function onValuesChanged() { updateTimer.restart() }
    }

    on_EffAutoHideChanged: {
        if (_effAutoHide) {
            updateTimer.restart()
        } else {
            updateTimer.stop()
            anyOverlap = false
        }
    }

    onActiveWsIdChanged: {
        if (_effAutoHide) updateTimer.restart()
    }

    on_EffPosChanged: {
        if (_effAutoHide) updateTimer.restart()
    }

    on_EffHeightChanged: {
        if (_effAutoHide) updateTimer.restart()
    }

    function recalculate() {
        if (!controller._effAutoHide) {
            anyOverlap = false
            return
        }
        var activeWs = activeWsId
        var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        var overlap = false

        var monX = (monitor && monitor.x !== undefined) ? monitor.x : 0
        var monY = (monitor && monitor.y !== undefined) ? monitor.y : 0
        var pos = controller._effPos
        var barH = controller._effHeight
        var sW = (screen && screen.width !== undefined) ? screen.width : 1920
        var sH = (screen && screen.height !== undefined) ? screen.height : 1080
        var bRect
        if (pos === "bottom") {
            bRect = Qt.rect(monX, monY + sH - barH, sW, barH)
        } else if (pos === "left") {
            bRect = Qt.rect(monX, monY, barH, sH)
        } else if (pos === "right") {
            bRect = Qt.rect(monX + sW - barH, monY, barH, sH)
        } else {
            bRect = Qt.rect(monX, monY, sW, barH)
        }

        for (var i = 0; i < tls.length; i++) {
            var t = tls[i]
            var wsId = (t.workspace && t.workspace.id !== undefined) ? t.workspace.id : -2
            if (wsId === activeWs) {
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

        anyOverlap = overlap
    }

    Component.onCompleted: {
        recalculate()
    }
}
