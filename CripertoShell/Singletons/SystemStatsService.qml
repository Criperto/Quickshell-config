pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

// SystemStatsService.qml — Polling único compartido para métricas de sistema en barra.
// Solo corre cuando hay al menos un StatsPillWidget visible y Gamemode está inactivo.
Singleton {
    id: root

    property real cpuPct: 0.0
    property real ramPct: 0.0
    property int ramUsedMb: 0
    property int ramTotalMb: 0
    property real cpuTemp: 0.0
    property bool hasTemp: false
    property real netRxKbps: 0.0
    property real netTxKbps: 0.0

    property int intervalMs: 2000
    property var _consumers: ({})
    readonly property bool hasActiveConsumers: Object.keys(_consumers).length > 0
    readonly property bool active: hasActiveConsumers && !GamemodeService.gamemodeActive

    function registerConsumer(consumerId) {
        if (!consumerId || _consumers[consumerId]) return
        var copy = Object.assign({}, _consumers)
        copy[consumerId] = true
        _consumers = copy
        if (!GamemodeService.gamemodeActive && !statsProc.running) {
            statsProc.running = true
        }
    }

    function unregisterConsumer(consumerId) {
        if (!consumerId || !_consumers[consumerId]) return
        var copy = Object.assign({}, _consumers)
        delete copy[consumerId]
        _consumers = copy
    }

    Process {
        id: statsProc
        running: false
        command: ConfigIO.resolveHelperCommand(["sys-stats"])
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = (text || "").trim()
                if (!raw || !raw.startsWith("{")) return
                try {
                    var data = JSON.parse(raw)
                    if (typeof data.cpu === "number") root.cpuPct = data.cpu
                    if (typeof data.ram === "number") root.ramPct = data.ram
                    if (typeof data.ramUsedMb === "number") root.ramUsedMb = data.ramUsedMb
                    if (typeof data.ramTotalMb === "number") root.ramTotalMb = data.ramTotalMb
                    if (typeof data.temp === "number") root.cpuTemp = data.temp
                    if (typeof data.hasTemp === "boolean") root.hasTemp = data.hasTemp
                    if (typeof data.netRxKbps === "number") root.netRxKbps = data.netRxKbps
                    if (typeof data.netTxKbps === "number") root.netTxKbps = data.netTxKbps
                } catch (e) {
                    console.warn("[SystemStatsService] Invalid JSON:", e.message)
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0) {
                // Conservar último valor válido cacheado
            }
        }
    }

    Timer {
        id: pollTimer
        interval: Math.max(1000, root.intervalMs)
        repeat: true
        running: root.active
        onTriggered: {
            if (!statsProc.running) {
                statsProc.running = true
            }
        }
    }

    Component.onDestruction: {
        pollTimer.stop()
        if (statsProc.running) statsProc.running = false
    }
}
