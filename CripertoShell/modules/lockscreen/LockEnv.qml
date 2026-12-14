pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import CripertoShell 1.0

Item {
    id: env

    // CICLO DE VIDA (modo embebido vs standalone)
    property bool lockActive: false

    // SIMULATION OVERRIDES (Lockscreen Editor)
    property var simOverrides: ({})

    function setSimOverride(key, val) {
        if (!key) return
        var next = Object.assign({}, simOverrides)
        next[key] = val
        simOverrides = next
    }

    function clearSimOverride(key) {
        if (!key || simOverrides[key] === undefined) return
        var next = Object.assign({}, simOverrides)
        delete next[key]
        simOverrides = next
    }

    function clearAllSimOverrides() {
        audioSimPulse = false
        if (Object.keys(simOverrides).length === 0) return
        simOverrides = ({})
    }

    function hasSimOverride(key) {
        return key ? (simOverrides[key] !== undefined) : false
    }

    function getSimOverride(key, defaultVal) {
        return (key && simOverrides[key] !== undefined) ? simOverrides[key] : defaultVal
    }

    // Theme & animations (p9 / b6)
    readonly property bool gamemodeActive: (typeof GamemodeService !== "undefined" && !!GamemodeService.gamemodeActive)
    readonly property bool animationsEnabled: (typeof Theme !== "undefined" && Theme.animationsEnabled !== undefined) ? !!Theme.animationsEnabled : true
    readonly property bool animationsAllowed: animationsEnabled && !gamemodeActive
    readonly property color accent: (typeof Theme !== "undefined" && Theme.accent) ? Theme.accent : "#3b82f6"

    // Context ref opcional (enlazado por LockExpressionEngine/LockContext para authState/typing)
    property var lockContextRef: null
    // Puente hacia la instancia activa de estado (LockscreenState o EditorState)
    property var activeStateRef: null

    // Demandas reactivas del preset activo (evitan ticks innecesarios cuando están en false)
    property bool needsContinuousClock: false
    property bool needsSecondsTick: false

    // Demanda reactiva de estadísticas del sistema (/proc) — Cero consumo si no se usan
    property int sysStatsDemandCount: 0
    property bool exprUsesSysStats: false
    readonly property bool _pollSysStats: lockActive && (sysStatsDemandCount > 0 || exprUsesSysStats)

    // Demanda reactiva de Audio (PwNodePeakMonitor / cava) — Cero consumo en pausa o sin demanda
    property int audioPeakDemandCount: 0
    property bool exprUsesAudioPeak: false
    property int audioBandsDemandCount: 0
    property bool exprUsesAudioBands: false
    property bool audioSimPulse: false
    property real _simAudioWavePhase: 0.0
    property int _audioRev: 0

    property bool _probeRan: false
    property bool _cavaAvailable: false
    property bool _cavaPipewire: false
    property string _cpuTempPath: ""
    property string _gpuTempPath: ""
    readonly property var _zeroBands: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
    property var _cavaBands: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]

    readonly property bool _wantAudioPeak: lockActive && !gamemodeActive && isAudioPlaying
        && (audioPeakDemandCount > 0 || exprUsesAudioPeak || audioBandsDemandCount > 0 || exprUsesAudioBands)
    readonly property bool _wantCava: lockActive && !gamemodeActive && isAudioPlaying
        && (audioBandsDemandCount > 0 || exprUsesAudioBands)

    property real _rawCpuUsage: 0.0
    property real _rawRamUsage: 0.0
    property real _rawCpuTemp: 0.0
    property real _rawGpuTemp: 0.0
    property real _rawNetDownKbps: 0.0
    property real _rawNetUpKbps: 0.0
    property bool _rawVpnActive: false
    property double _prevNetRxBytes: 0.0
    property double _prevNetTxBytes: 0.0
    property double _prevNetMs: 0.0
    property string _rawUptimeText: "0m"
    property double _prevCpuTotal: 0.0
    property double _prevCpuIdle: 0.0
    property bool _cpuNeedsPrime: true

    on_PollSysStatsChanged: {
        if (_pollSysStats) {
            if (!env._probeRan && !sensorProbeProc.running) sensorProbeProc.running = true
            _cpuNeedsPrime = (_prevCpuTotal === 0.0)
            refreshSysStats()
        }
    }

    on_WantCavaChanged: {
        if (_wantCava && !env._probeRan && !sensorProbeProc.running) {
            sensorProbeProc.running = true
        }
        if (!_wantCava) {
            env._cavaBands = env._zeroBands
        }
    }

    function refreshSysStats() {
        procStatFile.reload()
        procMemFile.reload()
        procUptimeFile.reload()
        procNetDevFile.reload()
        procNetRouteFile.reload()
        if (_cpuTempPath !== "") cpuTempFile.reload()
        if (_gpuTempPath !== "") gpuTempFile.reload()
    }

    function ensureSysStatsPrimed() {
        if (!env._probeRan && !sensorProbeProc.running) sensorProbeProc.running = true
        if (!exprUsesSysStats) {
            exprUsesSysStats = true
            _cpuNeedsPrime = (_prevCpuTotal === 0.0)
            refreshSysStats()
        }
    }

    function ensureAudioPeakPrimed() {
        if (!env._probeRan && !sensorProbeProc.running) sensorProbeProc.running = true
        if (!exprUsesAudioPeak) exprUsesAudioPeak = true
    }

    function ensureAudioBandsPrimed() {
        if (!env._probeRan && !sensorProbeProc.running) sensorProbeProc.running = true
        if (!exprUsesAudioBands) exprUsesAudioBands = true
    }

    PwObjectTracker {
        objects: (env._wantAudioPeak && typeof Pipewire !== "undefined" && Pipewire.defaultAudioSink) ? [Pipewire.defaultAudioSink] : []
    }

    PwNodePeakMonitor {
        id: sinkPeakMonitor
        node: (env._wantAudioPeak && typeof Pipewire !== "undefined") ? Pipewire.defaultAudioSink : null
        enabled: env._wantAudioPeak && node !== null
        onPeakChanged: env._audioRev++
    }

    Timer {
        id: audioSimPulseTimer
        interval: 33
        repeat: true
        readonly property bool _needsFallbackAudioWave: env._wantCava && env._probeRan && !env._cavaAvailable
        running: env.lockActive && !env.gamemodeActive && (env.audioSimPulse || _needsFallbackAudioWave)
        onTriggered: {
            env._simAudioWavePhase += 0.26
            env._audioRev++
        }
    }

    Process {
        id: sensorProbeProc
        running: false
        command: [
            "sh", "-c",
            'command -v cava >/dev/null 2>&1 && echo "CAVA=1" || echo "CAVA=0"; '
            + 'test -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pipewire-0" && echo "CAVA_PW=1" || echo "CAVA_PW=0"; '
            + 'for f in /sys/class/hwmon/hwmon*/name; do '
            + '[ -r "$f" ] || continue; n=$(cat "$f" 2>/dev/null); d=${f%/name}; t="$d/temp1_input"; [ -r "$t" ] || continue; '
            + 'case "$n" in k10temp|coretemp|zenpower|fam15h_power|x86_pkg_temp) echo "CPU=$t" ;; '
            + 'amdgpu|radeon|nouveau|i915|xe|nvgpu) echo "GPU=$t" ;; esac; done; '
            + 'for z in /sys/class/thermal/thermal_zone*/type; do '
            + '[ -r "$z" ] || continue; zt=$(cat "$z" 2>/dev/null); zd=${z%/type}; [ -r "$zd/temp" ] || continue; '
            + 'case "$zt" in x86_pkg_temp|cpu-thermal|soc_thermal|acpitz) echo "THERM=$zd/temp" ;; esac; done'
        ]
        property string _thermFallback: ""
        stdout: SplitParser {
            onRead: data => {
                var line = String(data || "").trim()
                if (line === "CAVA=1") env._cavaAvailable = true
                else if (line === "CAVA=0") env._cavaAvailable = false
                else if (line === "CAVA_PW=1") env._cavaPipewire = true
                else if (line === "CAVA_PW=0") env._cavaPipewire = false
                else if (line.indexOf("CPU=") === 0 && env._cpuTempPath === "") env._cpuTempPath = line.slice(4)
                else if (line.indexOf("GPU=") === 0 && env._gpuTempPath === "") env._gpuTempPath = line.slice(4)
                else if (line.indexOf("THERM=") === 0 && sensorProbeProc._thermFallback === "") sensorProbeProc._thermFallback = line.slice(6)
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (env._cpuTempPath === "" && _thermFallback !== "") {
                env._cpuTempPath = _thermFallback
            }
            env._probeRan = true
            if (env._pollSysStats) {
                if (env._cpuTempPath !== "") cpuTempFile.reload()
                if (env._gpuTempPath !== "") gpuTempFile.reload()
            }
        }
    }

    Process {
        id: cavaProc
        running: env._wantCava && env._probeRan && env._cavaAvailable && !env.audioSimPulse
        command: [
            "sh", "-c",
            'cfg=$(if [ -n "$XDG_RUNTIME_DIR" ] && [ -d "$XDG_RUNTIME_DIR" ]; then echo "$XDG_RUNTIME_DIR/qs-lock-cava.ini"; else mktemp -t qs-lock-cava.XXXXXX.ini; fi); '
            + 'printf "[general]\\nbars = 16\\nframerate = 30\\nautosens = 1\\nsensitivity = 280\\nsleep_timer = 0\\nlower_cutoff_freq = 45\\nhigher_cutoff_freq = 12000\\n'
            + (env._cavaPipewire ? '[input]\\nmethod = pipewire\\nsource = auto\\n' : '')
            + '[output]\\nmethod = raw\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 1000\\nchannels = mono\\nmono_option = average\\n[smoothing]\\nmonstercat = 0\\nnoise_reduction = 22\\n" > "$cfg" && exec cava -p "$cfg"'
        ]
        stdout: SplitParser {
            onRead: data => {
                var s = String(data || "").trim()
                if (s === "") return
                var parts = s.split(";")
                var next = new Array(16)
                for (var i = 0; i < 16; i++) {
                    var v = (i < parts.length && parts[i] !== "") ? (parseInt(parts[i], 10) || 0) : 0
                    next[i] = Math.max(0.0, Math.min(1.0, v / 1000.0))
                }
                env._cavaBands = next
                env._audioRev++
            }
        }
    }

    Timer {
        id: cpuPrimeTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (env._pollSysStats) procStatFile.reload()
        }
    }

    Timer {
        id: sysStatsTimer
        interval: 2000
        repeat: true
        running: env._pollSysStats
        onTriggered: env.refreshSysStats()
    }

    FileView {
        id: procStatFile
        path: "/proc/stat"
        preload: false
        watchChanges: false
        onLoaded: {
            var txt = text()
            if (!txt) return
            var firstLine = txt.split("\n")[0] || ""
            var parts = firstLine.trim().split(/\s+/)
            if (parts.length < 5 || parts[0] !== "cpu") return
            var total = 0
            for (var i = 1; i < parts.length; i++) {
                total += Number(parts[i]) || 0
            }
            var idle = (Number(parts[4]) || 0) + (parts.length > 5 ? (Number(parts[5]) || 0) : 0)
            if (env._prevCpuTotal > 0 && total > env._prevCpuTotal) {
                var dTotal = total - env._prevCpuTotal
                var dIdle = Math.max(0, idle - env._prevCpuIdle)
                var pct = ((dTotal - dIdle) / dTotal) * 100.0
                env._rawCpuUsage = Math.max(0, Math.min(100, Math.round(pct * 10) / 10))
                env._cpuNeedsPrime = false
            } else if (env._prevCpuTotal === 0 && env._cpuNeedsPrime && env._pollSysStats) {
                env._cpuNeedsPrime = false
                cpuPrimeTimer.restart()
            }
            env._prevCpuTotal = total
            env._prevCpuIdle = idle
        }
    }

    FileView {
        id: procMemFile
        path: "/proc/meminfo"
        preload: false
        watchChanges: false
        onLoaded: {
            var txt = text()
            if (!txt) return
            var lines = txt.split("\n")
            var memTotal = 0
            var memAvail = -1
            var memFree = 0
            var buffers = 0
            var cached = 0
            for (var i = 0; i < lines.length; i++) {
                var l = lines[i]
                if (l.indexOf("MemTotal:") === 0) memTotal = parseInt(l.replace(/\D/g, ""), 10) || 0
                else if (l.indexOf("MemAvailable:") === 0) memAvail = parseInt(l.replace(/\D/g, ""), 10) || 0
                else if (l.indexOf("MemFree:") === 0) memFree = parseInt(l.replace(/\D/g, ""), 10) || 0
                else if (l.indexOf("Buffers:") === 0) buffers = parseInt(l.replace(/\D/g, ""), 10) || 0
                else if (l.indexOf("Cached:") === 0) cached = parseInt(l.replace(/\D/g, ""), 10) || 0
            }
            if (memTotal > 0) {
                var avail = (memAvail >= 0) ? memAvail : (memFree + buffers + cached)
                var used = Math.max(0, memTotal - avail)
                env._rawRamUsage = Math.max(0, Math.min(100, Math.round((used / memTotal) * 1000) / 10))
            }
        }
    }

    FileView {
        id: procUptimeFile
        path: "/proc/uptime"
        preload: false
        watchChanges: false
        onLoaded: {
            var txt = text()
            if (!txt) return
            var secs = Math.floor(parseFloat(txt.trim().split(/\s+/)[0]) || 0)
            var days = Math.floor(secs / 86400)
            var hrs = Math.floor((secs % 86400) / 3600)
            var mins = Math.floor((secs % 3600) / 60)
            if (days > 0) env._rawUptimeText = days + "d " + hrs + "h"
            else if (hrs > 0) env._rawUptimeText = hrs + "h " + mins + "m"
            else env._rawUptimeText = mins + "m"
        }
    }

    FileView {
        id: cpuTempFile
        path: env._cpuTempPath
        preload: false
        watchChanges: false
        printErrors: false
        onLoaded: {
            var v = parseFloat(String(text() || "").trim())
            if (!isNaN(v)) {
                env._rawCpuTemp = Math.round((v > 200 ? (v / 1000.0) : v) * 10) / 10
            }
        }
    }

    FileView {
        id: gpuTempFile
        path: env._gpuTempPath
        preload: false
        watchChanges: false
        printErrors: false
        onLoaded: {
            var v = parseFloat(String(text() || "").trim())
            if (!isNaN(v)) {
                env._rawGpuTemp = Math.round((v > 200 ? (v / 1000.0) : v) * 10) / 10
            }
        }
    }

    FileView {
        id: procNetDevFile
        path: "/proc/net/dev"
        preload: false
        watchChanges: false
        printErrors: false
        onLoaded: {
            var txt = text()
            if (!txt) return
            var lines = txt.split("\n")
            var totalRx = 0
            var totalTx = 0
            for (var i = 2; i < lines.length; i++) {
                var l = lines[i].trim()
                if (l === "") continue
                var colon = l.indexOf(":")
                if (colon === -1) continue
                var iface = l.slice(0, colon).trim()
                if (iface === "lo") continue
                var cols = l.slice(colon + 1).trim().split(/\s+/)
                if (cols.length < 9) continue
                totalRx += Number(cols[0]) || 0
                totalTx += Number(cols[8]) || 0
            }
            var now = Date.now()
            if (env._prevNetMs > 0 && now > env._prevNetMs && totalRx >= env._prevNetRxBytes && totalTx >= env._prevNetTxBytes) {
                var dtSec = (now - env._prevNetMs) / 1000.0
                env._rawNetDownKbps = Math.round(((totalRx - env._prevNetRxBytes) / 1024.0 / dtSec) * 10) / 10
                env._rawNetUpKbps = Math.round(((totalTx - env._prevNetTxBytes) / 1024.0 / dtSec) * 10) / 10
            }
            env._prevNetRxBytes = totalRx
            env._prevNetTxBytes = totalTx
            env._prevNetMs = now
        }
    }

    FileView {
        id: procNetRouteFile
        path: "/proc/net/route"
        preload: false
        watchChanges: false
        printErrors: false
        onLoaded: {
            var txt = text()
            if (!txt) { env._rawVpnActive = false; return }
            var lines = txt.split("\n")
            var vpnRe = /^(tun|tap|wg|tailscale|proton|mullvad|nordlynx|ppp)\d*/i
            var active = false
            for (var i = 1; i < lines.length; i++) {
                var cols = lines[i].trim().split(/\s+/)
                if (cols.length > 0 && vpnRe.test(cols[0])) {
                    active = true
                    break
                }
            }
            env._rawVpnActive = active
        }
    }

    readonly property real cpuUsage: simOverrides.cpuUsage !== undefined ? Math.max(0, Math.min(100, Number(simOverrides.cpuUsage) || 0)) : _rawCpuUsage
    readonly property real ramUsage: simOverrides.ramUsage !== undefined ? Math.max(0, Math.min(100, Number(simOverrides.ramUsage) || 0)) : _rawRamUsage
    readonly property real cpuTemp: simOverrides.cpuTemp !== undefined ? Math.max(0, Math.min(130, Number(simOverrides.cpuTemp) || 0)) : _rawCpuTemp
    readonly property real gpuTemp: simOverrides.gpuTemp !== undefined ? Math.max(0, Math.min(130, Number(simOverrides.gpuTemp) || 0)) : _rawGpuTemp
    readonly property real netDownKbps: simOverrides.netDownKbps !== undefined ? Math.max(0, Number(simOverrides.netDownKbps) || 0) : _rawNetDownKbps
    readonly property real netUpKbps: simOverrides.netUpKbps !== undefined ? Math.max(0, Number(simOverrides.netUpKbps) || 0) : _rawNetUpKbps
    readonly property bool isWifiConnected: simOverrides.isWifiConnected !== undefined
        ? Boolean(simOverrides.isWifiConnected)
        : (typeof WifiState !== "undefined" ? (!!WifiState.isConnected || !!WifiState.ethernetConnected) : false)
    readonly property int wifiSignal: {
        if (simOverrides.wifiSignal !== undefined) return Math.max(0, Math.min(100, Math.round(Number(simOverrides.wifiSignal) || 0)))
        if (typeof WifiState === "undefined") return 0
        if (WifiState.isConnected) {
            var lvl = Math.max(0, Math.min(3, Math.round(Number(WifiState.signalLevel) || 0)))
            return lvl === 0 ? 0 : (lvl === 1 ? 33 : (lvl === 2 ? 66 : 100))
        }
        return WifiState.ethernetConnected ? 100 : 0
    }
    readonly property string wifiSsid: {
        if (simOverrides.wifiSsid !== undefined) return String(simOverrides.wifiSsid)
        if (typeof WifiState === "undefined") return ""
        if (WifiState.isConnected) return String(WifiState.currentSsid || "")
        if (WifiState.ethernetConnected) return String(WifiState.ethernetConnection || "Ethernet")
        return ""
    }
    readonly property bool isVpnActive: simOverrides.isVpnActive !== undefined ? Boolean(simOverrides.isVpnActive) : _rawVpnActive
    readonly property string uptimeText: simOverrides.uptimeText !== undefined ? String(simOverrides.uptimeText) : _rawUptimeText

    readonly property real audioPeak: {
        var _r = env._audioRev
        if (env.audioSimPulse) {
            var ph = env._simAudioWavePhase
            return Math.max(0.05, Math.min(1.0, 0.48 + 0.35 * Math.sin(ph) + 0.14 * Math.sin(ph * 2.3)))
        }
        if (simOverrides.audioPeak !== undefined) return Math.max(0.0, Math.min(1.0, Number(simOverrides.audioPeak) || 0))
        if (env._wantAudioPeak && sinkPeakMonitor.enabled) return Math.max(0.0, Math.min(1.0, Number(sinkPeakMonitor.peak) || 0))
        return 0.0
    }

    readonly property var audioBands: {
        var _r = env._audioRev
        if (simOverrides.audioBands !== undefined && Array.isArray(simOverrides.audioBands)) {
            return simOverrides.audioBands
        }
        if (!env.audioSimPulse && simOverrides.audioPeak === undefined && env._wantCava && env._cavaAvailable && cavaProc.running) {
            var cb = env._cavaBands
            var cbPeak = 0.0
            for (var ci = 0; cb && ci < cb.length; ci++) {
                if (cb[ci] > cbPeak) cbPeak = cb[ci]
            }
            if (cbPeak > 0.008 || env.audioPeak <= 0.02) {
                return cb
            }
        }
        var pk = env.audioPeak
        if (pk <= 0.001 && !env.audioSimPulse && simOverrides.audioPeak === undefined) {
            return env._zeroBands
        }
        var ph = (env.audioSimPulse || (env._wantCava && env._probeRan && !env._cavaAvailable)) ? env._simAudioWavePhase : (env.t * 5.0)
        var arr = new Array(16)
        for (var i = 0; i < 16; i++) {
            var envCurve = Math.sin(ph * 1.15 + i * 0.62) * 0.28 + Math.cos(ph * 0.75 + i * 0.31) * 0.18 + 0.54
            var tilt = 1.0 - (i / 22.0)
            arr[i] = Math.max(0.0, Math.min(1.0, pk * envCurve * tilt * 1.25))
        }
        return arr
    }

    function audioBand(idx, minVal, maxVal) {
        var lo = (minVal !== undefined && !isNaN(Number(minVal))) ? Number(minVal) : 0.0
        var hi = (maxVal !== undefined && !isNaN(Number(maxVal))) ? Number(maxVal) : 1.0
        var bi = Math.max(0, Math.min(15, Math.floor(Number(idx) || 0)))
        var bands = env.audioBands
        var v = (bands && bi < bands.length) ? Math.max(0.0, Math.min(1.0, Number(bands[bi]) || 0.0)) : 0.0
        return lo + (hi - lo) * v
    }

    // Puente de notificaciones unificado (Daemon in-process o IPC en procesos secundarios Edit/Test)
    property int _notifStoreRev: 0
    property var _ipcNotifs: []
    property int _ipcUnreadCount: 0
    property bool _ipcDnd: false
    readonly property bool _useIpcNotifs: (typeof NotificationStore === "undefined") || !NotificationStore.ownsServer

    Connections {
        target: (typeof NotificationStore !== "undefined" && NotificationStore.model) ? NotificationStore.model : null
        enabled: !env._useIpcNotifs
        ignoreUnknownSignals: true
        function onCountChanged() { env._notifStoreRev++ }
        function onRowsInserted() { env._notifStoreRev++ }
        function onRowsRemoved() { env._notifStoreRev++ }
        function onDataChanged() { env._notifStoreRev++ }
        function onModelReset() { env._notifStoreRev++ }
    }

    Connections {
        target: (typeof NotificationStore !== "undefined") ? NotificationStore : null
        enabled: !env._useIpcNotifs
        ignoreUnknownSignals: true
        function on_PersistedTsChanged() { env._notifStoreRev++ }
    }

    function refreshLockNotifications() {
        if (!env._useIpcNotifs || !env.lockActive) return
        if (!notifIpcProc.running) {
            notifIpcProc.running = true
        }
    }

    on_UseIpcNotifsChanged: {
        if (env._useIpcNotifs && env.lockActive) {
            env.refreshLockNotifications()
        }
    }

    property string _lastIpcNotifsRaw: ""

    Process {
        id: notifIpcProc
        command: ["qs", "-c", "CripertoShell", "ipc", "call", "shell", "getLockNotifications"]
        running: false
        stdout: StdioCollector { id: notifIpcCollector }
        onExited: (code, status) => {
            if (code !== 0) return
            var raw = (notifIpcCollector.text || "").trim()
            if (!raw || raw === env._lastIpcNotifsRaw) return
            env._lastIpcNotifsRaw = raw
            // Unwrap possible JSON string quoting if IPC wrapped output
            try {
                var parsed = JSON.parse(raw)
                if (typeof parsed === "string") parsed = JSON.parse(parsed)
                if (parsed && typeof parsed === "object") {
                    env._ipcDnd = !!parsed.doNotDisturb
                    env._ipcUnreadCount = Math.max(0, Number(parsed.unreadCount) || 0)
                    env._ipcNotifs = Array.isArray(parsed.items) ? parsed.items : []
                }
            } catch(e) {}
        }
    }

    Timer {
        id: notifIpcTimer
        interval: 2500
        repeat: true
        triggeredOnStart: true
        running: env.lockActive && env._useIpcNotifs
        onTriggered: env.refreshLockNotifications()
    }

    readonly property var lockNotifications: {
        var _r = env._notifStoreRev
        if (env._useIpcNotifs) return env._ipcNotifs || []
        if (typeof NotificationStore !== "undefined" && typeof NotificationStore.getSnapshotList === "function") {
            return NotificationStore.getSnapshotList()
        }
        return []
    }

    function dismissLockNotification(nid) {
        if (nid === undefined || nid === null) return
        if (!env._useIpcNotifs && typeof NotificationStore !== "undefined" && typeof NotificationStore.dismissNotif === "function") {
            NotificationStore.dismissNotif(nid)
            return
        }
        var cur = env._ipcNotifs || []
        var next = []
        var nStr = String(nid)
        for (var i = 0; i < cur.length; i++) {
            if (cur[i] && String(cur[i].notifId) !== nStr) next.push(cur[i])
        }
        env._lastIpcNotifsRaw = ""
        env._ipcNotifs = next
        Quickshell.execDetached(["qs", "-c", "CripertoShell", "ipc", "call", "shell", "dismissNotification", nStr])
    }

    function clearLockNotifications() {
        if (!env._useIpcNotifs && typeof NotificationStore !== "undefined" && typeof NotificationStore.clearAll === "function") {
            NotificationStore.clearAll()
            return
        }
        env._lastIpcNotifsRaw = ""
        env._ipcNotifs = []
        Quickshell.execDetached(["qs", "-c", "CripertoShell", "ipc", "call", "shell", "clearAllNotifications"])
    }

    // Sistema, privacidad, notificaciones, clima, media y autenticación
    readonly property bool isMuted: simOverrides.isMuted !== undefined ? Boolean(simOverrides.isMuted) : ((typeof OsdManager !== "undefined") ? !!OsdManager.muted : false)
    readonly property bool isRecording: simOverrides.isRecording !== undefined ? Boolean(simOverrides.isRecording) : ((typeof RecordingState !== "undefined") ? !!RecordingState.recording : false)
    readonly property bool isMicActive: simOverrides.isMicActive !== undefined ? Boolean(simOverrides.isMicActive) : ((typeof PrivacyState !== "undefined") ? !!PrivacyState.micActive : false)
    readonly property int notifCount: simOverrides.notifCount !== undefined ? Math.max(0, Math.round(Number(simOverrides.notifCount) || 0)) : env.lockNotifications.length
    readonly property int notifUnreadCount: simOverrides.notifCount !== undefined ? Math.max(0, Math.round(Number(simOverrides.notifCount) || 0)) : (env._useIpcNotifs ? env._ipcUnreadCount : ((typeof NotificationStore !== "undefined") ? Math.max(0, Number(NotificationStore.unreadCount) || 0) : 0))
    readonly property bool isDnd: simOverrides.isDnd !== undefined ? Boolean(simOverrides.isDnd) : (env._useIpcNotifs ? env._ipcDnd : ((typeof NotificationStore !== "undefined") ? !!NotificationStore.doNotDisturb : false))
    readonly property bool isNight: simOverrides.isNight !== undefined ? Boolean(simOverrides.isNight) : ((typeof WeatherService !== "undefined" && WeatherService.isDay !== undefined) ? !WeatherService.isDay : (hour < 6 || hour >= 20))
    readonly property real dayProgress: simOverrides.dayProgress !== undefined ? Math.max(0.0, Math.min(1.0, Number(simOverrides.dayProgress) || 0.0)) : ((hour * 3600 + minute * 60 + second) / 86400.0)
    readonly property real weatherTemp: simOverrides.weatherTemp !== undefined ? (Number(simOverrides.weatherTemp) || 0.0) : ((typeof WeatherService !== "undefined" && WeatherService.currentTemp !== undefined && !isNaN(Number(WeatherService.currentTemp))) ? Number(WeatherService.currentTemp) : 0.0)
    readonly property int passwordLength: simOverrides.passwordLength !== undefined ? Math.max(0, Math.round(Number(simOverrides.passwordLength) || 0)) : ((lockContextRef && lockContextRef.currentText !== undefined) ? String(lockContextRef.currentText).length : 0)
    readonly property bool isTypingPassword: simOverrides.isTypingPassword !== undefined ? Boolean(simOverrides.isTypingPassword) : (passwordLength > 0)
    readonly property string authState: {
        if (simOverrides.authState !== undefined) return String(simOverrides.authState)
        if (lockContextRef) {
            if (lockContextRef.unlockInProgress) return "checking"
            if (lockContextRef.showFailure) return "fail"
            if (isTypingPassword) return "typing"
        }
        return "idle"
    }
    readonly property color mediaAccent: (typeof MediaColors !== "undefined" && MediaColors.accentColor) ? MediaColors.accentColor : accent
    readonly property string currentLyric: {
        if (simOverrides.currentLyric !== undefined) return String(simOverrides.currentLyric)
        if (!env.lockActive) return ""
        if (typeof LyricsService === "undefined") return ""
        var ls = LyricsService.lines
        if (ls && ls.length > 0) {
            var pos = Number(mediaPosition) || 0
            var best = ""
            for (var i = 0; i < ls.length; i++) {
                var entry = ls[i]
                if (entry && Number(entry.t) <= pos + 0.15) {
                    best = String(entry.text || "")
                } else if (entry && Number(entry.t) > pos + 0.15) {
                    break
                }
            }
            if (best !== "") return best
            if (ls[0] && ls[0].text) return String(ls[0].text)
        }
        if (LyricsService.currentTitle) return "♪ " + String(LyricsService.currentTitle)
        return ""
    }

    // Battery
    readonly property bool hasBattery: simOverrides.hasBattery !== undefined ? Boolean(simOverrides.hasBattery) : ((typeof BatteryState !== "undefined" && !!BatteryState.hasBattery))
    readonly property bool isCharging: simOverrides.isCharging !== undefined ? Boolean(simOverrides.isCharging) : ((typeof BatteryState !== "undefined" && !!BatteryState.isCharging))
    readonly property real batteryPercentage: {
        if (simOverrides.battery !== undefined) return Number(simOverrides.battery)
        if (simOverrides.batteryPercentage !== undefined) return Number(simOverrides.batteryPercentage)
        return (typeof BatteryState !== "undefined" && BatteryState.hasBattery && BatteryState.percentage !== undefined) ? BatteryState.percentage : 85.0
    }

    // Audio
    readonly property real masterVolume: {
        if (simOverrides.volume !== undefined) return Number(simOverrides.volume)
        if (simOverrides.masterVolume !== undefined) return Number(simOverrides.masterVolume)
        return (typeof OsdManager !== "undefined" && OsdManager.volume !== undefined) ? Number(OsdManager.volume) : 0.7
    }
    readonly property real volume: masterVolume

    // Screen (t5.2) — respeta viewport simulado en el Editor
    readonly property real screenW: (env.activeStateRef && env.activeStateRef.screenWidth > 0) ? env.activeStateRef.screenWidth : ((typeof Quickshell !== "undefined" && Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].width : 1920)
    readonly property real screenH: (env.activeStateRef && env.activeStateRef.screenHeight > 0) ? env.activeStateRef.screenHeight : ((typeof Quickshell !== "undefined" && Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].height : 1080)

    // Time & clock (t5.2)
    readonly property real t: (typeof LockClock !== "undefined") ? LockClock.t : 0.0
    readonly property int hour: {
        if (simOverrides.hour !== undefined) return Math.floor(Number(simOverrides.hour))
        return (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate.getHours() : 0
    }
    readonly property int minute: {
        if (simOverrides.minute !== undefined) return Math.floor(Number(simOverrides.minute))
        return (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate.getMinutes() : 0
    }
    readonly property real second: {
        if (simOverrides.second !== undefined) return Number(simOverrides.second)
        return (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate.getSeconds() : 0
    }
    readonly property real millisecond: {
        if (simOverrides.millisecond !== undefined) return Number(simOverrides.millisecond)
        return (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate.getMilliseconds() : 0
    }

    // MEDIA PLAYER (MPRIS & MediaPrefs)
    readonly property var activePlayer: {
        if (!env.lockActive) return null
        var _ = (typeof Mpris !== "undefined" && Mpris.players) ? Mpris.players.values : null
        if (typeof MediaPrefs !== "undefined" && typeof Mpris !== "undefined" && Mpris.players) {
            return MediaPrefs.pick(Mpris.players.values)
        }
        return null
    }
    readonly property alias player: env.activePlayer

    property int _playerMetaTick: 0

    Connections {
        target: env.activePlayer
        enabled: env.lockActive
        ignoreUnknownSignals: true
        function onTrackArtUrlChanged() { env._playerMetaTick++ }
        function onTrackTitleChanged() { env._playerMetaTick++ }
        function onTrackArtistChanged() { env._playerMetaTick++ }
        function onPlaybackStateChanged() { env._playerMetaTick++ }
        function onShuffleChanged() { env._playerMetaTick++ }
        function onLoopStatusChanged() { env._playerMetaTick++ }
        function onCanGoNextChanged() { env._playerMetaTick++ }
        function onCanGoPreviousChanged() { env._playerMetaTick++ }
    }

    readonly property bool isAudioPlaying: {
        if (simOverrides.isPlaying !== undefined) return Boolean(simOverrides.isPlaying)
        if (simOverrides.isAudioPlaying !== undefined) return Boolean(simOverrides.isAudioPlaying)
        var _ = env._playerMetaTick
        if (typeof MediaPlayerState !== "undefined" && !!MediaPlayerState.isPlaying) return true
        if (activePlayer) {
            return activePlayer.playbackState === 1 || (typeof MprisPlaybackState !== "undefined" && activePlayer.playbackState === MprisPlaybackState.Playing)
        }
        return false
    }

    readonly property bool hasMedia: {
        if (simOverrides.hasMedia !== undefined) return Boolean(simOverrides.hasMedia)
        var _ = env._playerMetaTick
        return activePlayer !== null && activePlayer !== undefined && !!activePlayer.trackTitle
    }
    readonly property bool hasCover: {
        if (simOverrides.hasCover !== undefined) return Boolean(simOverrides.hasCover)
        var _ = env._playerMetaTick
        return activePlayer !== null && activePlayer !== undefined && !!activePlayer.trackArtUrl
    }
    readonly property string mediaTitle: {
        if (simOverrides.mediaTitle !== undefined) return String(simOverrides.mediaTitle)
        var _ = env._playerMetaTick
        if (activePlayer && activePlayer.trackTitle) return activePlayer.trackTitle
        if (hasMedia) return I18n.t("lockscreen.widgets.demo_song", "Test Song")
        return ""
    }
    readonly property string mediaArtist: {
        if (simOverrides.mediaArtist !== undefined) return String(simOverrides.mediaArtist)
        var _ = env._playerMetaTick
        if (activePlayer && activePlayer.trackArtist) return activePlayer.trackArtist
        if (hasMedia) return I18n.t("lockscreen.widgets.demo_artist", "Demo Artist")
        return ""
    }
    readonly property string mediaAlbum: {
        if (simOverrides.mediaAlbum !== undefined) return String(simOverrides.mediaAlbum)
        var _ = env._playerMetaTick
        if (activePlayer && activePlayer.trackAlbum) return activePlayer.trackAlbum
        if (hasMedia) return I18n.t("lockscreen.widgets.demo_album", "Demo Album")
        return ""
    }
    readonly property string mediaArtUrl: {
        if (simOverrides.mediaArtUrl !== undefined) return String(simOverrides.mediaArtUrl)
        var _ = env._playerMetaTick
        return activePlayer ? (activePlayer.trackArtUrl || "") : ""
    }

    readonly property bool canNext: {
        if (simOverrides.canNext !== undefined) return Boolean(simOverrides.canNext)
        var _ = env._playerMetaTick
        return activePlayer ? !!activePlayer.canGoNext : true
    }
    readonly property bool canPrev: {
        if (simOverrides.canPrev !== undefined) return Boolean(simOverrides.canPrev)
        var _ = env._playerMetaTick
        return activePlayer ? !!activePlayer.canGoPrevious : true
    }
    readonly property int isShuffle: {
        if (simOverrides.isShuffle !== undefined) return simOverrides.isShuffle ? 1 : 0
        var _ = env._playerMetaTick
        return (activePlayer && activePlayer.shuffle) ? 1 : 0
    }
    readonly property int isLoop: {
        if (simOverrides.isLoop !== undefined) return simOverrides.isLoop ? 1 : 0
        var _ = env._playerMetaTick
        if (!activePlayer) return 0
        if (activePlayer.loopState !== undefined) {
            return (activePlayer.loopState !== 0 && (typeof MprisLoopState === "undefined" || activePlayer.loopState !== MprisLoopState.None)) ? 1 : 0
        }
        if (activePlayer.loopStatus !== undefined) return activePlayer.loopStatus !== 0 ? 1 : 0
        return 0
    }

    // Media position, length & progress (t5.3)
    property bool needsMediaProgress: false
    property int _mediaPollTick: 0

    Timer {
        id: mediaPollTimer
        interval: 1000
        repeat: true
        running: env.lockActive && env.isAudioPlaying && env.needsMediaProgress && env.activePlayer !== null
        onTriggered: {
            env._mediaPollTick++
        }
    }

    function scanPresetDemands(presetOrObjects) {
        if (!presetOrObjects) {
            needsMediaProgress = false
            needsContinuousClock = false
            needsSecondsTick = false
            exprUsesSysStats = false
            exprUsesAudioPeak = false
            exprUsesAudioBands = false
            return
        }
        var objects = Array.isArray(presetOrObjects) ? presetOrObjects : (presetOrObjects.objects || [])
        var mediaRe = /\b(mediaProgress|mediaPosition|mediaLength)\b/
        var contRe = /(?:\b(?:t|time|millisecond)\b|\b(?:spin|pulse|osc|wave|wiggle|pingpong|saw|triangle)\s*\(|\btime(?:Second|Minute|Hour|Hour24)\s*\(\s*(?:true|1)\s*\))/i
        var secRe = /(?:\b(?:second|millisecond|dayProgress)\b|\btimeSecond\s*\(|\btime(?:Minute|Hour|Hour24)\s*\(\s*(?:true|1)\s*\)|\$DATETIME\b|\$SECOND\b)/i
        var sysRe = /\b(cpuUsage|ramUsage|cpuTemp|gpuTemp|netDownKbps|netUpKbps|isVpnActive)\b|\$(CPU|RAM|UPTIME|CPU_TEMP|GPU_TEMP|NET_DOWN|NET_UP)\b/
        var pkRe = /\baudioPeak\b/i
        var bandRe = /\b(audioBand|audioBands)\b/i

        var wantMedia = false
        var wantCont = false
        var wantSec = false
        var wantSys = false
        var wantPk = false
        var wantBand = false

        function _scanStr(s) {
            if (!s || typeof s !== "string") return
            if (!wantMedia && mediaRe.test(s)) wantMedia = true
            if (!wantCont && contRe.test(s)) wantCont = true
            if (!wantSec && secRe.test(s)) wantSec = true
            if (!wantSys && sysRe.test(s)) wantSys = true
            if (!wantPk && pkRe.test(s)) wantPk = true
            if (!wantBand && bandRe.test(s)) wantBand = true
        }

        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (!obj || obj.visible === false) continue
            if (obj.type === "media" || obj.type === "media_position") wantMedia = true
            if (obj.type === "progress_widget") {
                var psrc = (obj.progressSource !== undefined && obj.progressSource !== null) ? String(obj.progressSource) : "mediaProgress"
                if (psrc === "mediaProgress") wantMedia = true
                else if (psrc === "dayProgress") wantSec = true
                else if (psrc === "cpuUsage" || psrc === "ramUsage") wantSys = true
            }
            if (obj.type === "clock" && (obj.timeFormat === 1 || obj.timeFormat === 5)) {
                wantSec = true
            }
            _scanStr(obj.visibleCondition)
            if (obj.hitbox) _scanStr(obj.hitbox.enabledWhen)
            _scanStr(obj.customContent)
            _scanStr(obj.textContent)
            if (obj.expressions && typeof obj.expressions === "object") {
                for (var prop in obj.expressions) {
                    _scanStr(obj.expressions[prop])
                }
            }
            if (obj.colors && typeof obj.colors === "object") {
                for (var cprop in obj.colors) {
                    _scanStr(obj.colors[cprop])
                }
            }
        }
        needsMediaProgress = wantMedia
        needsContinuousClock = wantCont
        needsSecondsTick = wantSec
        exprUsesSysStats = wantSys
        exprUsesAudioPeak = wantPk
        exprUsesAudioBands = wantBand
        if ((wantSys || wantPk || wantBand) && !env._probeRan && !sensorProbeProc.running) {
            sensorProbeProc.running = true
        }
    }

    function scanForMediaProgress(presetOrObjects) {
        scanPresetDemands(presetOrObjects)
    }

    onActiveStateRefChanged: {
        if (env.activeStateRef && env.activeStateRef.objects) {
            env.scanPresetDemands(env.activeStateRef.objects)
        }
    }

    Connections {
        target: env.activeStateRef
        ignoreUnknownSignals: true
        function onObjectsChanged() {
            if (env.activeStateRef) env.scanPresetDemands(env.activeStateRef.objects)
        }
    }

    Component.onCompleted: {
        if (env.activeStateRef && env.activeStateRef.objects) {
            env.scanPresetDemands(env.activeStateRef.objects)
        }
        if (env.lockActive) {
            kbQueryProc.running = true
        }
    }

    // MPRIS position / length in seconds (safe reading)
    readonly property real mediaPosition: {
        var ov = simOverrides
        if (ov && ov.mediaPosition !== undefined) {
            var np = Number(ov.mediaPosition)
            return isFinite(np) ? np : 0.0
        }
        var _ = _mediaPollTick
        if (!activePlayer) return 0.0
        var pos = activePlayer.position
        if (pos === undefined || typeof pos !== "number" || isNaN(pos) || !isFinite(pos) || pos < 0) return 0.0
        return pos
    }

    readonly property real mediaLength: {
        var ov = simOverrides
        if (ov && ov.mediaLength !== undefined) {
            var nl = Number(ov.mediaLength)
            return isFinite(nl) ? nl : 0.0
        }
        if (!activePlayer) return 0.0
        var len = activePlayer.length
        if (len === undefined || typeof len !== "number" || isNaN(len) || !isFinite(len) || len <= 0) return 0.0
        return len
    }

    readonly property real mediaProgress: {
        if (simOverrides && simOverrides.mediaProgress !== undefined) return Number(simOverrides.mediaProgress)
        var len = mediaLength
        if (len <= 0) return 0.0
        var pos = mediaPosition
        return Math.min(1.0, Math.max(0.0, pos / len))
    }

    // Osd / capslock / password / biometría / teclado XKB
    readonly property bool capsLockActive: {
        if (simOverrides.isCapsLock !== undefined) return Boolean(simOverrides.isCapsLock)
        if (simOverrides.capsLockActive !== undefined) return Boolean(simOverrides.capsLockActive)
        if (lockContextRef && lockContextRef.capsLockActive !== undefined) return Boolean(lockContextRef.capsLockActive)
        return (typeof OsdManager !== "undefined") ? !!OsdManager.capsOn : false
    }

    readonly property bool isWrongPassword: {
        if (simOverrides.isWrongPassword !== undefined) return Boolean(simOverrides.isWrongPassword)
        return (lockContextRef && lockContextRef.showFailure !== undefined) ? Boolean(lockContextRef.showFailure) : false
    }

    readonly property string pendingPowerAction: {
        if (simOverrides.pendingPowerAction !== undefined) return String(simOverrides.pendingPowerAction)
        return (lockContextRef && lockContextRef.pendingPowerAction !== undefined) ? String(lockContextRef.pendingPowerAction || "") : ""
    }
    readonly property bool hasPendingPowerAction: pendingPowerAction !== ""

    readonly property bool fingerprintAvailable: {
        if (simOverrides.fingerprintAvailable !== undefined) return Boolean(simOverrides.fingerprintAvailable)
        return (lockContextRef && lockContextRef.fingerprintAvailable !== undefined) ? Boolean(lockContextRef.fingerprintAvailable) : false
    }
    readonly property bool fingerprintScanning: {
        if (simOverrides.fingerprintScanning !== undefined) return Boolean(simOverrides.fingerprintScanning)
        return (lockContextRef && lockContextRef.fingerprintScanning !== undefined) ? Boolean(lockContextRef.fingerprintScanning) : false
    }
    readonly property string fingerprintState: {
        if (simOverrides.fingerprintState !== undefined) return String(simOverrides.fingerprintState)
        return (lockContextRef && lockContextRef.fingerprintState !== undefined) ? String(lockContextRef.fingerprintState || "idle") : "idle"
    }
    readonly property string pamMessage: {
        if (simOverrides.pamMessage !== undefined) return String(simOverrides.pamMessage)
        return (lockContextRef && lockContextRef.pamInfoMessage !== undefined) ? String(lockContextRef.pamInfoMessage || "") : ""
    }
    readonly property int lockoutSeconds: {
        if (simOverrides.lockoutSeconds !== undefined) return Math.max(0, Math.round(Number(simOverrides.lockoutSeconds) || 0))
        return (lockContextRef && lockContextRef.lockoutSecondsRemaining !== undefined) ? Math.max(0, Number(lockContextRef.lockoutSecondsRemaining) || 0) : 0
    }

    // Detección de layout de teclado (XKB / Hyprland) sin procesos persistentes
    property string _rawKbLayoutFull: ""
    property string _rawKbLayoutShort: ""

    function _extractShortKbCode(keymapName) {
        var raw = String(keymapName || "").trim()
        if (raw === "") return ""
        var lower = raw.toLowerCase()
        var paren = raw.match(/\(([A-Za-z]{2,3})\)/)
        if (paren && paren[1]) {
            var code = paren[1].toUpperCase()
            if (code !== "US" && code !== "UK" && code !== "GB" && code !== "BR" && code !== "DE" && code !== "FR" && code !== "ES" && code !== "IT" && code !== "PT" && code !== "RU") {
                code = ""
            }
            if (code !== "") return code === "GB" ? "UK" : code
        }
        var prefixMap = [
            ["spanish", "ES"], ["español", "ES"], ["english", "EN"], ["french", "FR"], ["français", "FR"],
            ["german", "DE"], ["deutsch", "DE"], ["portuguese", "PT"], ["português", "PT"],
            ["italian", "IT"], ["russian", "RU"], ["japanese", "JA"], ["korean", "KO"],
            ["chinese", "ZH"], ["hindi", "HI"], ["thai", "TH"], ["vietnamese", "VI"],
            ["latin american", "LA"], ["latam", "LA"]
        ]
        for (var i = 0; i < prefixMap.length; i++) {
            if (lower.indexOf(prefixMap[i][0]) !== -1) return prefixMap[i][1]
        }
        var alpha = raw.replace(/[^A-Za-z]/g, "")
        return alpha.length >= 2 ? alpha.slice(0, 2).toUpperCase() : raw.toUpperCase()
    }

    function _setRawKbLayout(keymapName) {
        var full = String(keymapName || "").trim()
        if (full === "") return
        env._rawKbLayoutFull = full
        env._rawKbLayoutShort = env._extractShortKbCode(full)
    }

    readonly property string keyboardLayoutFull: simOverrides.keyboardLayout !== undefined ? String(simOverrides.keyboardLayout) : _rawKbLayoutFull
    readonly property string keyboardLayoutShort: simOverrides.keyboardLayout !== undefined ? _extractShortKbCode(String(simOverrides.keyboardLayout)) : _rawKbLayoutShort
    readonly property string keyboardLayout: keyboardLayoutShort

    Process {
        id: kbQueryProc
        command: ["hyprctl", "devices", "-j"]
        running: false
        stdout: StdioCollector { id: kbQueryCollector }
        onExited: (code, status) => {
            if (code !== 0) return
            try {
                var parsed = JSON.parse(kbQueryCollector.text || "{}")
                var kbs = parsed.keyboards || []
                var fallbackMap = ""
                for (var i = 0; i < kbs.length; i++) {
                    var k = kbs[i]
                    if (!k || !k.active_keymap) continue
                    if (k.main) {
                        env._setRawKbLayout(k.active_keymap)
                        return
                    }
                    if (fallbackMap === "") fallbackMap = k.active_keymap
                }
                if (fallbackMap !== "") env._setRawKbLayout(fallbackMap)
            } catch(e) {}
        }
    }

    Connections {
        target: (typeof HyprlandEvents !== "undefined") ? HyprlandEvents : null
        enabled: env.lockActive
        ignoreUnknownSignals: true
        function onActivelayout(keyboard, layout) {
            if (layout) env._setRawKbLayout(layout)
        }
    }

    onLockActiveChanged: {
        if (env.lockActive) {
            kbQueryProc.running = false
            kbQueryProc.running = true
            if (env._useIpcNotifs) env.refreshLockNotifications()
        }
    }

    Component.onDestruction: {
        if (notifIpcProc.running) notifIpcProc.running = false
        notifIpcTimer.stop()
        if (kbQueryProc.running) kbQueryProc.running = false
        if (sensorProbeProc.running) sensorProbeProc.running = false
        if (cavaProc.running) cavaProc.running = false
    }

    // Weather
    readonly property var currentTemperature: (typeof WeatherService !== "undefined" && WeatherService.currentTemp !== undefined) ? WeatherService.currentTemp : null
    readonly property string weatherIcon: (typeof WeatherService !== "undefined" && WeatherService.weatherCode !== undefined && WeatherService.weatherCode !== null) ? String(WeatherService.weatherCode) : ""

    // Config
    readonly property bool allowCommands: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.allowCommands !== undefined) ? !!LockscreenConfig.allowCommands : false
}
