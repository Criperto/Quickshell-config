pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    property real startTime: Date.now()
    property bool loggingEnabled: true
    property var entries: []

    function reset() {
        startTime = Date.now()
        loggingEnabled = true
        entries = []
        startupTimer.restart()
    }

    function elapsed() {
        return Math.max(0, Date.now() - startTime)
    }

    function _appendEntry(line) {
        entries.push(line)
    }

    function getLogsText() {
        return entries.join("\n")
    }

    function log(category, message) {
        if (!loggingEnabled) return
        var t = elapsed()
        var msg = message !== undefined ? String(message) : ""
        var line = "[Lockscreen +" + t + "ms] [" + category + "] " + msg
        _appendEntry(line)
        console.log(line)
    }

    function logLazy(category, msgFn) {
        if (!loggingEnabled) return
        var t = elapsed()
        var msg = typeof msgFn === "function" ? msgFn() : (msgFn !== undefined ? String(msgFn) : "")
        var line = "[Lockscreen +" + t + "ms] [" + category + "] " + msg
        _appendEntry(line)
        console.log(line)
    }

    function complete(reason) {
        if (!loggingEnabled) return
        var t = elapsed()
        var r = reason ? (" (" + reason + ")") : ""
        var line = "[Lockscreen +" + t + "ms] [Benchmark] Startup completed" + r + " - Silencing console debug logs"
        _appendEntry(line)
        console.log(line)
        loggingEnabled = false
        startupTimer.stop()
    }

    // Safety fallback: silenciar automáticamente tras 2.5s desde el arranque
    Timer {
        id: startupTimer
        interval: 2500
        running: root.loggingEnabled
        repeat: false
        onTriggered: {
            if (root.loggingEnabled) {
                root.complete("startup timeout 2.5s reached")
            }
        }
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
