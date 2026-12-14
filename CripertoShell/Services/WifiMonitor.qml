import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQuick
import CripertoShell 1.0

Scope {
    id: monitor

    property var pollBuffer: []
    property var ethBuffer:  []
    property bool _destroyed: false
    property int _nmMonitorRetries: 0

    Process {
        id: pollProc
        command: ["env", "LC_ALL=C.UTF-8", "nmcli", "-t", "-e", "no", "-f", "IN-USE,SSID,SIGNAL", "dev", "wifi", "list", "--rescan", "no"]
        running: false

        stdout: SplitParser {
            onRead: line => {
                if (line.trim() !== "")
                    monitor.pollBuffer.push(line)
            }
        }

        onStarted: monitor.pollBuffer = []
        onExited: (code, status) => {
            if (!monitor._destroyed && code === 0) {
                monitor.applyWifiResult()
            }
            monitor.pollBuffer = []
        }
    }

    Process {
        id: ethProc
        command: ["env", "LC_ALL=C.UTF-8", "nmcli", "-t", "-e", "no", "-f", "TYPE,STATE,DEVICE,CON-UUID,CONNECTION", "dev"]
        running: false

        stdout: SplitParser {
            onRead: line => {
                if (line.trim() !== "")
                    monitor.ethBuffer.push(line)
            }
        }

        onStarted: monitor.ethBuffer = []
        onExited: (code, status) => {
            if (!monitor._destroyed && code === 0) {
                monitor.applyEthResult()
            }
            monitor.ethBuffer = []
        }
    }

    function scheduleSync() {
        if (!DependencyService.has("nmcli")) return
        if (!ethProc.running && !pollProc.running) {
            ethProc.running = true
        }
    }

    Timer {
        id: nmDebounceTimer
        interval: 250
        repeat: false
        onTriggered: monitor.scheduleSync()
    }

    Timer {
        id: nmMonitorRetryTimer
        repeat: false
        onTriggered: {
            if (!monitor._destroyed && DependencyService.has("nmcli"))
                nmMonitor.running = true
        }
    }

    // Proceso persistente y reactivo que escucha eventos de NetworkManager
    Process {
        id: nmMonitor
        command: ["env", "LC_ALL=C.UTF-8", "nmcli", "monitor"]
        running: DependencyService.has("nmcli")
        stdout: SplitParser {
            onRead: line => {
                monitor._nmMonitorRetries = 0
                // Evento en NetworkManager: coalescer mediante timer debounce
                nmDebounceTimer.restart()
            }
        }
        onExited: (code, status) => {
            if (monitor._destroyed || code === 127 || code === 126 || !DependencyService.has("nmcli")) return
            if (monitor._nmMonitorRetries < 5) {
                var delay = 1000 * Math.pow(2, monitor._nmMonitorRetries)
                monitor._nmMonitorRetries++
                nmMonitorRetryTimer.interval = delay
                nmMonitorRetryTimer.restart()
            }
        }
    }

    // Reactivo desde Quickshell.Networking
    // wifiEnabled: toggle directo sin nmcli
    // hasInternet: conectividad vía DBus
    // Usamos string literal para evitar errores de tipo en las versiones de QML
    Binding { target: WifiState; property: "wifiEnabled"; value: Networking.wifiEnabled }
    Binding { target: WifiState; property: "hasInternet"; value: Networking.connectivity === NetworkConnectivity.Full }

    // Timer principal (solo corre cuando hay Wi-Fi disponible y conectado para actualizar señal)
    Timer {
        id: signalPollTimer
        interval:         120000
        running:          DependencyService.has("nmcli") && WifiState.wifiAvailable && WifiState.wifiEnabled && WifiState.isConnected
        repeat:           true
        onTriggered: {
            if (!pollProc.running && !ethProc.running)
                pollProc.running = true
        }
    }

    Connections {
        target: WifiState
        function onWifiEnabledChanged() {
            if (WifiState.wifiAvailable && WifiState.wifiEnabled) {
                nmDebounceTimer.restart()
            } else if (!WifiState.wifiEnabled) {
                if (WifiState.isConnected) WifiState.isConnected = false
                if (WifiState.currentSsid !== "") WifiState.currentSsid = ""
                if (WifiState.signalLevel !== 0) WifiState.signalLevel = 0
            }
        }
    }

    Component.onCompleted: {
        // Detectar dispositivos primero para evitar escanear Wi-Fi si no hay dongle
        if (DependencyService.has("nmcli")) {
            ethProc.running = true
        }
    }

    function applyWifiResult() {
        try {
            var foundActive = false

            for (var i = 0; i < (pollBuffer || []).length; i++) {
                var line  = pollBuffer[i]
                if (!line) continue
                var parts = line.split(":")
                if (parts.length < 3) continue

                var inUse  = (parts[0] === "*")
                var rawSignal = parts[parts.length - 1]
                var signal = parseInt(rawSignal, 10)
                var ssid   = parts.slice(1, parts.length - 1).join(":")

                if (!inUse || !ssid || isNaN(signal)) continue

                if (WifiState.isConnected !== true) WifiState.isConnected = true
                if (WifiState.currentSsid !== ssid) WifiState.currentSsid = ssid
                var lvl = WifiState.signalToLevel(signal)
                if (WifiState.signalLevel !== lvl) WifiState.signalLevel = lvl
                foundActive = true
                break
            }

            if (!foundActive) {
                if (WifiState.isConnected !== false) WifiState.isConnected = false
                if (WifiState.currentSsid !== "")    WifiState.currentSsid = ""
                if (WifiState.signalLevel !== 0)     WifiState.signalLevel = 0
            }
        } catch(e) {
            console.log("[WifiMonitor] Error procesando resultado Wi-Fi: " + e)
        }
    }

    function applyEthResult() {
        try {
            var foundEthAny  = false
            var bestEthPrio  = -1
            var bestEthState = ""
            var bestEthDev   = ""
            var bestEthConn  = ""
            var bestEthUuid  = ""
            var foundWifi    = false

            for (var i = 0; i < (ethBuffer || []).length; i++) {
                var line = ethBuffer[i]
                if (!line) continue
                var parts = line.split(":")
                if (parts.length < 5) continue

                var type = (parts[0] || "").trim()
                if (type === "wifi") {
                    foundWifi = true
                    continue
                }
                if (type !== "ethernet") continue

                var state      = (parts[1] || "").trim()
                var device     = (parts[2] || "").trim()
                var uuid       = (parts[3] || "").trim()
                var connection = parts.slice(4).join(":").trim()
                if (device === "") continue

                var prio = 0
                if (state === "connected") prio = 3
                else if (state.indexOf("connecting") === 0) prio = 2
                else if (state === "disconnected") prio = 1

                if (!foundEthAny || prio > bestEthPrio) {
                    foundEthAny  = true
                    bestEthPrio  = prio
                    bestEthState = state
                    bestEthDev   = device
                    bestEthConn  = (state === "connected") ? connection : ""
                    bestEthUuid  = (state === "connected") ? uuid : ""
                }
            }

            var isEthConn   = foundEthAny && bestEthState === "connected"
            var nextEthDev  = foundEthAny ? bestEthDev   : ""
            var nextEthSt   = foundEthAny ? bestEthState : ""
            var nextEthConn = isEthConn   ? bestEthConn  : ""
            var nextEthUuid = isEthConn   ? bestEthUuid  : ""

            if (WifiState.ethernetAvailable !== foundEthAny)  WifiState.ethernetAvailable  = foundEthAny
            if (WifiState.ethernetConnected !== isEthConn)    WifiState.ethernetConnected  = isEthConn
            if (WifiState.ethernetState !== nextEthSt)        WifiState.ethernetState      = nextEthSt
            if (WifiState.ethernetDevice !== nextEthDev)      WifiState.ethernetDevice     = nextEthDev
            if (WifiState.ethernetConnection !== nextEthConn) WifiState.ethernetConnection = nextEthConn
            if (WifiState.ethernetUuid !== nextEthUuid)       WifiState.ethernetUuid       = nextEthUuid
            if (WifiState.wifiAvailable !== foundWifi)        WifiState.wifiAvailable      = foundWifi

            if (foundWifi && WifiState.wifiEnabled) {
                if (!pollProc.running)
                    pollProc.running = true
            } else {
                if (WifiState.isConnected !== false) WifiState.isConnected = false
                if (WifiState.currentSsid !== "")    WifiState.currentSsid = ""
                if (WifiState.signalLevel !== 0)     WifiState.signalLevel = 0
            }
        } catch(e) {
            console.log("[WifiMonitor] Error procesando resultado Ethernet: " + e)
        }
    }

    Component.onDestruction: {
        monitor._destroyed = true
        nmDebounceTimer.stop()
        nmMonitorRetryTimer.stop()
        signalPollTimer.stop()
        if (nmMonitor.running) nmMonitor.running = false
        if (pollProc.running)  pollProc.running  = false
        if (ethProc.running)   ethProc.running   = false
    }
}
