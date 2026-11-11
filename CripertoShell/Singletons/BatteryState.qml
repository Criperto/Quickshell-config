// ─────────────────────────────────────────────────────────────────────────────
// BatteryState.qml  —  Singleton de estado de batería
//
// Prioridad de fuente de datos:
//   1. ~/.config/quickshell/battery_sim.txt   (simulación — prioridad máxima)
//   2. UPower (D-Bus, vía Quickshell.Services.UPower — reactivo, sin polling)
//   3. /sys/class/power_supply/ (fallback sysfs — polling con Process)
//   Si ninguna fuente detecta batería, hasBattery = false.
//
// Formato de battery_sim.txt:
//   percentage=75
//   status=Discharging          (Charging, Discharging, Full, Not charging)
//   time_to_full=3600           (segundos, opcional)
//   time_to_empty=7200          (segundos, opcional)
//   change_rate=15.2            (watts, opcional — positivo cargando, negativo descargando)
//   health=92                   (porcentaje de salud, opcional)
//   energy=30.5                 (Wh actuales, opcional)
//   energy_capacity=55.0        (Wh máximos, opcional)
// ─────────────────────────────────────────────────────────────────────────────

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

import CripertoShell 1.0

Singleton {
    id: root

    // ── Propiedades públicas (interfaz existente — NO CAMBIA) ─────────────────
    property real percentage:       0
    property int  state:            2   // 1 = charging  2 = discharging  4 = full
    property bool hasBattery:       false
    property int  estimatedSeconds: -1
    property bool popupOpen:        false

    // ── Propiedades nuevas (UPower) ──────────────────────────────────────────
    // changeRate: Tasa de cambio de energía en watts.
    //   Positivo = cargando, negativo = descargando.
    //   Ej: -15.2 significa que la laptop consume 15.2W.
    property real changeRate:       0.0

    // healthPercentage: Salud de la batería como % de su capacidad original.
    //   100 = batería nueva. 80 = retiene el 80% de la capacidad de fábrica.
    property real healthPercentage: -1

    // energy: Energía actual almacenada en la batería, en watt-hora (Wh).
    property real energy:           0.0

    // energyCapacity: Capacidad máxima actual de la batería en Wh.
    //   (No es la de fábrica, sino la que hoy puede almacenar dado el desgaste.)
    property real energyCapacity:   0.0

    // iconName: Nombre de ícono freedesktop que representa el estado actual.
    //   Ej: "battery-good-charging", "battery-low-symbolic".
    //   String vacío si no disponible.
    property string iconName:       ""

    // isPresent: Si la batería está físicamente presente en el slot.
    //   Relevante para laptops con baterías removibles.
    property bool isPresent:        false

    // Estado interno
    // Modo activo: "sim", "upower", "sysfs"
    property string _mode: "sysfs"

    // Re-arrancar/parar el re-check del sim al cambiar de modo
    on_ModeChanged: {
        if (root._mode === "sim") _simRecheck.restart()
        else                      _simRecheck.stop()
    }

    // Alias al displayDevice de UPower para acceso cómodo
    readonly property var _upDev: UPower.displayDevice

    // Verdadero solo si UPower tiene un displayDevice con batería real (laptop)
    function _upowerHasBattery() {
        return root._upDev && root._upDev.ready && root._upDev.isLaptopBattery
    }

    // ── Reset de propiedades (llamado en cada transición de modo) ─────────────
    function _resetProperties() {
        root.percentage       = 0
        root.state            = 2
        root.hasBattery       = false
        root.estimatedSeconds = -1
        root.changeRate       = 0.0
        root.healthPercentage = -1
        root.energy           = 0.0
        root.energyCapacity   = 0.0
        root.iconName         = ""
        root.isPresent        = false
    }

    // ── Historial de batería (para EnergyManager) ─────────────────────────────
    // Se samplea cada 30 min → 96 muestras = 48 horas de historia.
    readonly property int historySize:  96
    property var batteryHistory:        []   // porcentaje 0..100
    property var batteryTimestamps:     []   // Date.now() de cada muestra

    function _pushBatteryHistory() {
        if (!root.hasBattery) return
        var arr  = root.batteryHistory.slice()
        var tArr = root.batteryTimestamps.slice()
        arr.push(root.percentage)
        tArr.push(Date.now())
        if (arr.length  > root.historySize) arr.shift()
        if (tArr.length > root.historySize) tArr.shift()
        root.batteryHistory    = arr
        root.batteryTimestamps = tArr
    }

    // Timer en segundo plano: cada 30 minutos.
    // Gateado con hasBattery para no consumir CPU/timers en desktops sin batería.
    Timer {
        id: _historyTimer
        interval:        1800000   // 30 min en ms
        running:         root.hasBattery
        repeat:           true
        triggeredOnStart: true     // toma una muestra inicial al arrancar
        onTriggered:     root._pushBatteryHistory()
    }

    // Re-arrancar el timer cuando aparece/desaparece la batería
    onHasBatteryChanged: {
        if (root.hasBattery) _historyTimer.restart()
        else                 _historyTimer.stop()
    }

    // ── Inicialización ────────────────────────────────────────────────────────
    Component.onCompleted: {
        // Lanzar detección de sim file
        _simCheckProc.running = true
    }

    // ── 1. Detección de sim file ──────────────────────────────────────────────
    Process {
        id: _simCheckProc
        command: ["test", "-f", Theme.homeDir + "/.config/quickshell/battery_sim.txt"]
        running: false
        onExited: (code, status) => {
            if (code === 0) {
                root._mode = "sim"
                _simTimer.running = true
            } else {
                root._resetProperties()
                if (root._upowerHasBattery()) {
                    root._mode = "upower"
                    root._syncFromUPower()
                } else {
                    root._mode = "sysfs"
                    _sysfsTimer.running = true
                }
            }
        }
    }

    // ── Detección dinámica de UPower (si displayDevice se vuelve ready) ───────
    Connections {
        target: root._upDev
        enabled: root._mode === "sysfs"
        function onReadyChanged() {
            if (root._upowerHasBattery()) {
                root._mode = "upower"
                _sysfsTimer.running = false
                root._syncFromUPower()
            }
        }
    }

    // ── Re-check periódico de sim file (por si lo crean/borran en caliente) ──
    // Solo corre si estamos en modo sim; en desktops sin batería ni sim
    // este timer era un proceso eterno inútil.
    Timer {
        id: _simRecheck
        interval: 3000
        running:  root._mode === "sim" && Theme.animationsEnabled
        repeat:   true
        onTriggered: {
            _simRecheckProc.running = true
        }
    }
    Process {
        id: _simRecheckProc
        command: ["test", "-f", Theme.homeDir + "/.config/quickshell/battery_sim.txt"]
        running: false
        onExited: (code, status) => {
            if (code === 0 && root._mode !== "sim") {
                // Sim file apareció → cambiar a modo sim
                root._resetProperties()
                root._mode = "sim"
                _sysfsTimer.running = false
                _simTimer.running = true
            } else if (code !== 0 && root._mode === "sim") {
                // Sim file desapareció → resetear y volver a UPower o sysfs
                _simTimer.running = false
                root._resetProperties()
                if (root._upowerHasBattery()) {
                    root._mode = "upower"
                    root._syncFromUPower()
                } else {
                    root._mode = "sysfs"
                    _sysfsTimer.running = true
                }
            }
        }
    }

    // =========================================================================
    // ██  MODO UPOWER — Reactivo vía D-Bus, sin polling
    // =========================================================================

    function _mapUPowerState(s) {
        if (s === UPowerDeviceState.Charging)         return 1
        if (s === UPowerDeviceState.FullyCharged)      return 4
        if (s === UPowerDeviceState.PendingCharge)     return 1
        if (s === UPowerDeviceState.PendingDischarge)  return 2
        if (s === UPowerDeviceState.Discharging)       return 2
        if (s === UPowerDeviceState.Empty)             return 2
        return 2 // Unknown → discharging (fallback seguro)
    }

    function _syncFromUPower() {
        if (root._mode !== "upower") return
        var dev = root._upDev
        if (!dev || !dev.ready) return

        root.hasBattery       = true
        root.percentage       = dev.percentage
        root.state            = _mapUPowerState(dev.state)
        root.changeRate       = dev.changeRate
        root.energy           = dev.energy
        root.energyCapacity   = dev.energyCapacity
        root.iconName         = dev.iconName
        root.isPresent        = dev.isPresent
        root.healthPercentage = dev.healthPercentage

        // Tiempo estimado: UPower da timeToFull/timeToEmpty en segundos
        if (root.state === 4) {
            root.estimatedSeconds = 0
        } else if (root.state === 1) {
            root.estimatedSeconds = dev.timeToFull > 0 ? Math.round(dev.timeToFull) : -1
        } else {
            root.estimatedSeconds = dev.timeToEmpty > 0 ? Math.round(dev.timeToEmpty) : -1
        }
    }

    // Reaccionar a cambios de UPower en tiempo real
    Connections {
        target:  root._upDev
        enabled: root._mode === "upower"
        function onPercentageChanged()       { root._syncFromUPower() }
        function onStateChanged()            { root._syncFromUPower() }
        function onTimeToFullChanged()       { root._syncFromUPower() }
        function onTimeToEmptyChanged()      { root._syncFromUPower() }
        function onChangeRateChanged()       { root._syncFromUPower() }
        function onEnergyChanged()           { root._syncFromUPower() }
        function onEnergyCapacityChanged()   { root._syncFromUPower() }
        function onHealthPercentageChanged() { root._syncFromUPower() }
        function onIconNameChanged()         { root._syncFromUPower() }
        function onIsPresentChanged()        { root._syncFromUPower() }
    }

    // =========================================================================
    // ██  MODO SIM — Lee battery_sim.txt con polling (para testing)
    // =========================================================================

    // Propiedades temporales de sim
    property int  _simTimeToFull:  -1
    property int  _simTimeToEmpty: -1
    property bool _simGotData:     false

    function _parseSimLine(line) {
        var t = line.trim()
        if (t === "") return
        var eq = t.indexOf("=")
        if (eq < 0) return
        var key = t.substring(0, eq).trim()
        var val = t.substring(eq + 1).trim()

        if (key === "percentage") {
            root.percentage = parseFloat(val)
            root._simGotData = true
            root.hasBattery  = true
        } else if (key === "status") {
            root.state = (val === "Charging")     ? 1
                       : (val === "Full")         ? 4
                       : (val === "Not charging") ? 4
                       :                            2
        } else if (key === "state") {
            root.state = parseInt(val)
        } else if (key === "time_to_full") {
            root._simTimeToFull  = parseInt(val)
        } else if (key === "time_to_empty") {
            root._simTimeToEmpty = parseInt(val)
        } else if (key === "change_rate") {
            root.changeRate = parseFloat(val)
        } else if (key === "health") {
            root.healthPercentage = parseFloat(val)
        } else if (key === "energy") {
            root.energy = parseFloat(val)
        } else if (key === "energy_capacity") {
            root.energyCapacity = parseFloat(val)
        }
    }

    Process {
        id: _simProc
        command: ["cat", Theme.homeDir + "/.config/quickshell/battery_sim.txt"]
        running: false
        stdout: SplitParser {
            onRead: (line) => root._parseSimLine(line)
        }
        onExited: (code, exitStatus) => {
            if (root._simGotData) {
                // Calcular estimatedSeconds desde los overrides de sim
                if (root.state === 4) {
                    root.estimatedSeconds = 0
                } else if (root.state === 1 && root._simTimeToFull >= 0) {
                    root.estimatedSeconds = root._simTimeToFull
                } else if (root.state === 2 && root._simTimeToEmpty >= 0) {
                    root.estimatedSeconds = root._simTimeToEmpty
                }
            }
        }
    }

    Timer {
        id: _simTimer
        interval: root.popupOpen ? 500 : 1000
        running:  false
        repeat:   true
        triggeredOnStart: true
        onTriggered: {
            root._simGotData     = false
            root._simTimeToFull  = -1
            root._simTimeToEmpty = -1
            _simProc.running     = true
        }
    }

    // Cambio de estado o popup → reinicia para adoptar el nuevo intervalo
    onPopupOpenChanged: {
        if (root._mode === "sim") _simTimer.restart()
    }

    // =========================================================================
    // ██  MODO SYSFS (FALLBACK) — Polling con Process, estimador por regresión
    // =========================================================================

    property bool _sysfsGotData:  false
    property var  _sysfsSamples:  []
    property int  _sysfsLastSt:   -1
    property int  _sysfsTimeFull: -1
    property int  _sysfsTimeEmpty: -1

    function _parseSysfsLine(line) {
        var t = line.trim()
        if (t === "") return
        var eq = t.indexOf("=")
        if (eq < 0) return
        var key = t.substring(0, eq).trim()
        var val = t.substring(eq + 1).trim()

        if (key === "percentage") {
            root.percentage    = parseFloat(val)
            root._sysfsGotData = true
            root.hasBattery    = true
        } else if (key === "status") {
            root.state = (val === "Charging")     ? 1
                       : (val === "Full")         ? 4
                       : (val === "Not charging") ? 4
                       :                            2
        }
    }

    // Estimador de tiempo por regresión lineal + EMA (solo para sysfs)
    function _sysfsAddSample() {
        var s   = root.state
        var pct = root.percentage

        if (s === 4) {
            root.estimatedSeconds = 0
            root._sysfsSamples    = []
            root._sysfsLastSt     = s
            return
        }

        if (s !== root._sysfsLastSt) {
            root._sysfsSamples    = []
            root.estimatedSeconds = -1
            root._sysfsLastSt     = s
        }

        var now = Date.now() / 1000
        root._sysfsSamples.push({ t: now, pct: pct })

        // Ventana deslizante de 10 min + tope duro de 200 muestras
        var cutoff = now - 600
        var fresh  = []
        for (var i = 0; i < root._sysfsSamples.length; i++)
            if (root._sysfsSamples[i].t >= cutoff) fresh.push(root._sysfsSamples[i])
        if (fresh.length > 200) fresh = fresh.slice(fresh.length - 200)
        root._sysfsSamples = fresh

        var n = root._sysfsSamples.length
        if (n < 2) return
        if (root._sysfsSamples[n-1].t - root._sysfsSamples[0].t < 10) return

        // Regresión lineal mínimos cuadrados
        var tMid = (root._sysfsSamples[0].t + root._sysfsSamples[n-1].t) / 2
        var sumT = 0, sumP = 0, sumTT = 0, sumTP = 0
        for (var j = 0; j < n; j++) {
            var dt = root._sysfsSamples[j].t - tMid
            sumT  += dt
            sumP  += root._sysfsSamples[j].pct
            sumTT += dt * dt
            sumTP += dt * root._sysfsSamples[j].pct
        }
        var denom = n * sumTT - sumT * sumT
        if (Math.abs(denom) < 1e-10) { root.estimatedSeconds = -1; return }
        var rate = (n * sumTP - sumT * sumP) / denom
        if (Math.abs(rate) < 0.0001) { root.estimatedSeconds = -1; return }

        var secs = (s === 1)
            ? Math.round((100 - pct) / rate)
            : Math.round(pct / (-rate))
        if (secs <= 0) { root.estimatedSeconds = -1; return }

        root.estimatedSeconds = root.estimatedSeconds > 0
            ? Math.round(0.8 * root.estimatedSeconds + 0.2 * secs)
            : secs
    }

    Process {
        id: _sysfsProc
        command: ["sh", "-c",
            "for d in /sys/class/power_supply/*/; do " +
            "  [ \"$(cat \"$d/type\" 2>/dev/null)\" = \"Battery\" ] || continue; " +
            "  [ -r \"$d/capacity\" ] || continue; " +
            "  scope=$(cat \"$d/scope\" 2>/dev/null); " +
            "  [ \"$scope\" = \"Device\" ] && continue; " +
            "  echo \"percentage=$(cat \"$d/capacity\")\"; " +
            "  st=$(cat \"$d/status\" 2>/dev/null); " +
            "  [ -n \"$st\" ] && echo \"status=$st\"; " +
            "  break; " +
            "done"]
        running: false
        stdout: SplitParser {
            onRead: (line) => root._parseSysfsLine(line)
        }
        onExited: (code, exitStatus) => {
            if (!root._sysfsGotData) {
                root.hasBattery = false
                _sysfsTimer.running = false
            } else {
                root._sysfsAddSample()
            }
        }
    }

    Timer {
        id: _sysfsTimer
        interval: root.popupOpen ? 1000
                : root.state === 1 ? 2000
                : 5000
        running:  false
        repeat:   true
        triggeredOnStart: true
        onTriggered: {
            root._sysfsGotData = false
            _sysfsProc.running = true
        }
    }

    onStateChanged: {
        if (root._mode === "sysfs") _sysfsTimer.restart()
    }

    Component.onDestruction: {
        if (_simCheckProc.running) _simCheckProc.running = false
        if (_sysfsProc.running)    _sysfsProc.running    = false
    }
}
