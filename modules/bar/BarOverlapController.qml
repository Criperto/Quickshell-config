import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../.."

QtObject {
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

    // Toplevels del workspace activo de este monitor.
    readonly property var currentWsToplevels: {
        var _trigger = Hyprland.toplevels?.count ?? 0
        var out = []
        var tls = Hyprland.toplevels?.values ?? []
        for (var i = 0; i < tls.length; i++) {
            if ((tls[i].workspace?.id ?? -2) === activeWsId) out.push(tls[i])
        }
        return out
    }

    readonly property bool hasFullscreenWindow: {
        for (var i = 0; i < currentWsToplevels.length; i++) {
            var t = currentWsToplevels[i]
            var c = t.lastIpcObject
            if (c && c.fullscreen !== 0) return true
        }
        return false
    }

    // Rect global de la barra para detección de overlap con flotantes.
    readonly property rect barRect: {
        var monX = monitor?.x ?? 0
        var monY = monitor?.y ?? 0
        var barH = BarStyleConfig.barHeight
        if (BarStyleConfig.barPosition === "bottom")
            return Qt.rect(monX, monY + screen.height - barH, screen.width, barH)
        return Qt.rect(monX, monY, screen.width, barH)
    }

    // true si alguna ventana solaparía la barra:
    //   • tileada en el workspace activo → overlap siempre
    //   • flotante cuyo rect intersecta barRect → overlap
    readonly property bool anyOverlap: {
        var _trigger = Hyprland.toplevels?.count ?? 0
        for (var i = 0; i < currentWsToplevels.length; i++) {
            var t = currentWsToplevels[i]
            var c = t.lastIpcObject
            if (!c) continue
            if (!c.floating) return true
            var at = c.at; var sz = c.size
            if (!at || !sz || at.length < 2 || sz.length < 2) continue
            var r = Qt.rect(at[0], at[1], sz[0], sz[1])
            if (r.x + r.width  > barRect.x && r.x < barRect.x + barRect.width
             && r.y + r.height > barRect.y && r.y < barRect.y + barRect.height)
                return true
        }
        return false
    }
}
