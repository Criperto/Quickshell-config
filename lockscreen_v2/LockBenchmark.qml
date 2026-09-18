pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property real startTime: Date.now()

    function elapsed() {
        return Math.max(0, Date.now() - startTime)
    }

    function log(category, message) {
        var t = elapsed()
        var msg = message !== undefined ? String(message) : ""
        console.log("[Lockscreen +" + t + "ms] [" + category + "] " + msg)
    }

    function formatObjectsSummary(objs) {
        if (!objs || objs.length === 0) return "0 objects"
        var summary = []
        for (var i = 0; i < objs.length; i++) {
            var o = objs[i]
            var desc = (i + 1) + ". " + o.type + " (id: " + o.id + (o.name ? ", name: '" + o.name + "'" : "") + (o.isMask ? ", mask: true" : "") + ", z: " + (o.zIndex ?? (i + 1)) + ")"
            summary.push(desc)
        }
        return objs.length + " objects:\n    • " + summary.join("\n    • ")
    }
}
