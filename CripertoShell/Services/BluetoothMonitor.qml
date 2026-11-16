import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import QtQuick
import CripertoShell 1.0

Scope {
    id: monitor

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config"))
    readonly property string qsHelperBin: {
        var base = Quickshell.shellDir ? Quickshell.shellDir.toString().replace("file://", "") : ""
        if (base && base.indexOf(".gemini") === -1 && base.indexOf("quickshell") !== -1) {
            return base + "/bin/qs-helper"
        }
        return configDir + "/quickshell/bin/qs-helper"
    }

    property string rawOutputBuffer: ""

    function scheduleSync(delayMs) {
        if (delayMs === undefined || delayMs <= 0) {
            if (!queryProc.running && !actionProc.running) {
                queryProc.running = true
            }
        } else {
            debounceTimer.interval = delayMs
            debounceTimer.restart()
        }
    }

    Timer {
        id: debounceTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (!queryProc.running && !actionProc.running) {
                queryProc.running = true
            }
        }
    }

    Timer {
        id: wakeDebounceTimer
        interval: 800
        repeat: false
        onTriggered: {
            console.log("[BluetoothMonitor] Reanudación de suspensión detectada. Ejecutando reconciliación...")
            monitor.scheduleSync(0)
        }
    }

    // ── Proceso de Consulta de Estado ─────────────────────────────────────────
    Process {
        id: queryProc
        command: [monitor.qsHelperBin, "bluetooth", "--status"]
        running: false

        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => {
                monitor.rawOutputBuffer += chunk
            }
        }

        onRunningChanged: {
            if (running) {
                monitor.rawOutputBuffer = ""
            } else {
                monitor.applyStatusResult(monitor.rawOutputBuffer)
                monitor.rawOutputBuffer = ""
            }
        }
    }

    // ── Proceso de Acciones (power, connect, disconnect) ──────────────────────
    Process {
        id: actionProc
        property var pendingArgs: []
        command: [monitor.qsHelperBin, "bluetooth"].concat(pendingArgs)
        running: false

        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => {
                monitor.rawOutputBuffer += chunk
            }
        }

        onRunningChanged: {
            if (running) {
                monitor.rawOutputBuffer = ""
            } else {
                if (monitor.rawOutputBuffer.trim() !== "") {
                    monitor.applyStatusResult(monitor.rawOutputBuffer)
                } else {
                    monitor.scheduleSync(100)
                }
                monitor.rawOutputBuffer = ""
            }
        }
    }

    function runAction(args) {
        if (actionProc.running) return
        actionProc.pendingArgs = args || []
        actionProc.command = [monitor.qsHelperBin, "bluetooth"].concat(actionProc.pendingArgs)
        actionProc.running = true
    }

    // ── Monitor udev de hardware Bluetooth (hotplug USB/HCI en tiempo real) ──
    Process {
        id: udevBtMonitor
        command: ["stdbuf", "-oL", "udevadm", "monitor", "--udev", "--subsystem-match=bluetooth"]
        running: true

        stdout: SplitParser {
            onRead: line => {
                var s = line.trim()
                if (s.indexOf("UDEV") !== -1 && (s.indexOf(" add ") !== -1 || s.indexOf(" remove ") !== -1 || s.indexOf(" change ") !== -1)) {
                    monitor.scheduleSync(250)
                }
            }
        }
    }

    // ── Monitor de Suspensión / Despertar vía PrivacyState (reutiliza login1 monitor) ─
    Connections {
        target: PrivacyState
        function onPrepareForSleep(sleeping) {
            if (!sleeping) {
                wakeDebounceTimer.restart()
            }
        }
    }

    // ── Conexión con señales de intención de BluetoothState ───────────────────
    Connections {
        target: BluetoothState

        function onRequestPower(enable) {
            // Acción directa en C++ si el adaptador nativo está disponible y funcional
            var adapter = Bluetooth.defaultAdapter
            if (adapter) {
                try {
                    adapter.enabled = enable
                } catch(e) {}
            }
            monitor.runAction(["--power", enable ? "on" : "off"])
        }

        function onRequestConnect(address) {
            monitor.runAction(["--connect", address])
        }

        function onRequestDisconnect(address) {
            monitor.runAction(["--disconnect", address])
        }

        function onRequestResync() {
            monitor.scheduleSync(0)
        }
    }

    // ── Sincronización reactiva con Quickshell.Bluetooth nativo ───────────────
    Connections {
        target: Bluetooth

        function onDefaultAdapterChanged() {
            monitor.scheduleSync(100)
        }
    }

    Connections {
        target: Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter : null
        ignoreUnknownSignals: true

        function onEnabledChanged() {
            monitor.scheduleSync(80)
        }
    }

    // ── Polling defensivo cada 30s mientras esté encendido ────────────────────
    Timer {
        interval: 30000
        running: BluetoothState.enabled && Theme.animationsEnabled
        repeat: true
        onTriggered: monitor.scheduleSync(0)
    }

    Component.onCompleted: {
        monitor.scheduleSync(0)
    }

    function applyStatusResult(jsonStr) {
        if (!jsonStr || jsonStr.trim() === "") return
        try {
            var data = JSON.parse(jsonStr.trim())
            if (!data) return

            var avail = Boolean(data.available)
            var enab = avail && Boolean(data.enabled)
            var disc = avail && Boolean(data.discovering)
            var name = avail ? String(data.adapterName || "") : ""
            var devs = avail ? (data.devices || []) : []

            var conns = []
            for (var i = 0; i < devs.length; i++) {
                if (devs[i] && devs[i].connected) {
                    conns.push(devs[i])
                }
            }

            // Aplicar con guardas de igualdad estrictas (SSOT y Anti-Binding-Loop)
            if (BluetoothState.available !== avail) BluetoothState.available = avail
            if (BluetoothState.enabled !== enab)     BluetoothState.enabled = enab
            if (BluetoothState.discovering !== disc) BluetoothState.discovering = disc
            if (BluetoothState.adapterName !== name) BluetoothState.adapterName = name

            // Comparar listas para evitar re-evaluaciones innecesarias
            var currentJson = JSON.stringify(BluetoothState.pairedDevices)
            var newJson = JSON.stringify(devs)
            if (currentJson !== newJson) {
                BluetoothState.pairedDevices = devs
            }

            var currentConnJson = JSON.stringify(BluetoothState.connectedDevices)
            var newConnJson = JSON.stringify(conns)
            if (currentConnJson !== newConnJson) {
                BluetoothState.connectedDevices = conns
            }
        } catch(e) {
            console.log("[BluetoothMonitor] Error parseando estado JSON:", e)
        }
    }

    Component.onDestruction: {
        wakeDebounceTimer.stop()
        debounceTimer.stop()
        if (udevBtMonitor.running) udevBtMonitor.running = false
        if (queryProc.running)     queryProc.running     = false
        if (actionProc.running)    actionProc.running    = false
    }
}
