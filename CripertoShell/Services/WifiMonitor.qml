import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQuick
import CripertoShell 1.0

Scope {
    id: monitor

    property var pollBuffer: []
    property var ethBuffer:  []

    Process {
        id: pollProc
        command: ["env", "LC_ALL=C", "nmcli", "-t", "-e", "no", "-f", "IN-USE,SSID,SIGNAL", "dev", "wifi", "list", "--rescan", "no"]
        running: false

        stdout: SplitParser {
            onRead: line => {
                if (line.trim() !== "")
                    monitor.pollBuffer.push(line)
            }
        }

        onRunningChanged: {
            if (running) {
                monitor.pollBuffer = []
            } else {
                monitor.applyWifiResult()
                ethProc.running = true
            }
        }
    }

    Process {
        id: ethProc
        command: ["env", "LC_ALL=C", "nmcli", "-t", "-e", "no", "-f", "DEVICE,TYPE,STATE,CONNECTION", "dev"]
        running: false

        stdout: SplitParser {
            onRead: line => {
                if (line.trim() !== "")
                    monitor.ethBuffer.push(line)
            }
        }

        onRunningChanged: {
            if (running) {
                monitor.ethBuffer = []
            } else {
                monitor.applyEthResult()
            }
        }
    }

    Timer {
        id: nmDebounceTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (!pollProc.running && !ethProc.running) {
                pollProc.running = true
            }
        }
    }

    // Proceso persistente y reactivo que escucha eventos de NetworkManager
    Process {
        id: nmMonitor
        command: ["env", "LC_ALL=C", "nmcli", "monitor"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                // Evento en NetworkManager: coalescer mediante timer debounce
                nmDebounceTimer.restart()
            }
        }
    }

    // ── Reactivo desde Quickshell.Networking ────────────────────────────────
    // wifiEnabled: toggle directo sin nmcli
    // hasInternet: conectividad vía DBus
    // Usamos string literal para evitar errores de tipo en las versiones de QML
    Binding { target: WifiState; property: "wifiEnabled"; value: Networking.wifiEnabled }
    Binding { target: WifiState; property: "hasInternet"; value: Networking.connectivity === NetworkConnectivity.Full }

    // ── Timer principal (solo corre cuando estamos conectados a Wi-Fi para actualizar señal) ─────────────────────────────────────────────────────
    Timer {
        interval:         30000
        running:          WifiState.isConnected && Theme.animationsEnabled
        repeat:           true
        onTriggered: {
            if (!pollProc.running && !ethProc.running)
                pollProc.running = true
        }
    }

    Component.onCompleted: {
        // Carga inicial
        pollProc.running = true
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

                WifiState.isConnected = true
                WifiState.currentSsid = ssid
                WifiState.signalLevel  = WifiState.signalToLevel(signal)
                foundActive = true
                break
            }

            if (!foundActive) {
                WifiState.isConnected = false
                WifiState.currentSsid = ""
                WifiState.signalLevel  = 0
            }
        } catch(e) {
            console.log("[WifiMonitor] Error procesando resultado Wi-Fi: " + e)
        }
    }

    function applyEthResult() {
        try {
            var foundEth   = false
            var ethDevice  = ""
            var ethConn    = ""
            var foundWifi  = false

            for (var i = 0; i < (ethBuffer || []).length; i++) {
                var line  = ethBuffer[i]
                if (!line) continue
                var parts = line.split(":")
                if (parts.length < 4) continue

                var device     = (parts[0] || "").trim()
                var type       = (parts[1] || "").trim()
                var state      = (parts[2] || "").trim()
                var connection = parts.slice(3).join(":").trim()

                if (type === "wifi") foundWifi = true

                if (!foundEth && type === "ethernet" && state === "connected") {
                    foundEth  = true
                    ethDevice = device
                    ethConn   = connection
                }
            }

            WifiState.ethernetConnected  = foundEth
            WifiState.ethernetDevice     = foundEth ? ethDevice : ""
            WifiState.ethernetConnection = foundEth ? ethConn   : ""
            WifiState.wifiAvailable      = foundWifi
        } catch(e) {
            console.log("[WifiMonitor] Error procesando resultado Ethernet: " + e)
        }
    }

    Component.onDestruction: {
        nmDebounceTimer.stop()
        if (nmMonitor.running) nmMonitor.running = false
        if (pollProc.running)  pollProc.running  = false
        if (ethProc.running)   ethProc.running   = false
    }
}
