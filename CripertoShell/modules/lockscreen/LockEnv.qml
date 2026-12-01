pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import CripertoShell 1.0

Item {
    id: env

    // CICLO DE VIDA (modo embebido vs standalone)
    property bool lockActive: true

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

    property real _rawCpuUsage: 0.0
    property real _rawRamUsage: 0.0
    property string _rawUptimeText: "0m"
    property double _prevCpuTotal: 0.0
    property double _prevCpuIdle: 0.0
    property bool _cpuNeedsPrime: true

    on_PollSysStatsChanged: {
        if (_pollSysStats) {
            _cpuNeedsPrime = (_prevCpuTotal === 0.0)
            refreshSysStats()
        }
    }

    function refreshSysStats() {
        procStatFile.reload()
        procMemFile.reload()
        procUptimeFile.reload()
    }

    function ensureSysStatsPrimed() {
        if (!exprUsesSysStats) {
            exprUsesSysStats = true
            _cpuNeedsPrime = (_prevCpuTotal === 0.0)
            refreshSysStats()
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
        triggeredOnStart: true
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

    readonly property real cpuUsage: simOverrides.cpuUsage !== undefined ? Math.max(0, Math.min(100, Number(simOverrides.cpuUsage) || 0)) : _rawCpuUsage
    readonly property real ramUsage: simOverrides.ramUsage !== undefined ? Math.max(0, Math.min(100, Number(simOverrides.ramUsage) || 0)) : _rawRamUsage
    readonly property string uptimeText: simOverrides.uptimeText !== undefined ? String(simOverrides.uptimeText) : _rawUptimeText

    // Sistema, privacidad, notificaciones, clima, media y autenticación
    readonly property bool isMuted: simOverrides.isMuted !== undefined ? Boolean(simOverrides.isMuted) : ((typeof OsdManager !== "undefined") ? !!OsdManager.muted : false)
    readonly property bool isRecording: simOverrides.isRecording !== undefined ? Boolean(simOverrides.isRecording) : ((typeof RecordingState !== "undefined") ? !!RecordingState.recording : false)
    readonly property bool isMicActive: simOverrides.isMicActive !== undefined ? Boolean(simOverrides.isMicActive) : ((typeof PrivacyState !== "undefined") ? !!PrivacyState.micActive : false)
    readonly property int notifCount: simOverrides.notifCount !== undefined ? Math.max(0, Math.round(Number(simOverrides.notifCount) || 0)) : ((typeof NotificationStore !== "undefined") ? Math.max(0, Number(NotificationStore.unreadCount) || 0) : 0)
    readonly property bool isDnd: simOverrides.isDnd !== undefined ? Boolean(simOverrides.isDnd) : ((typeof NotificationStore !== "undefined") ? !!NotificationStore.doNotDisturb : false)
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
        return (typeof AudioConfig !== "undefined" && AudioConfig.masterVolume !== undefined) ? AudioConfig.masterVolume : 0.7
    }
    readonly property real volume: masterVolume

    // Screen (t5.2)
    readonly property real screenW: (typeof Quickshell !== "undefined" && Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].width : 1920
    readonly property real screenH: (typeof Quickshell !== "undefined" && Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].height : 1080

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
            return
        }
        var objects = Array.isArray(presetOrObjects) ? presetOrObjects : (presetOrObjects.objects || [])
        var mediaRe = /\b(mediaProgress|mediaPosition|mediaLength)\b/
        var contRe = /(?:\b(?:t|millisecond)\b|\b(?:spin|pulse|osc|wave|wiggle|pingpong|saw|triangle)\s*\(|\btime(?:Second|Minute|Hour|Hour24)\s*\(\s*(?:true|1)\s*\))/i
        var secRe = /(?:\b(?:second|millisecond|dayProgress)\b|\btimeSecond\s*\(|\btime(?:Minute|Hour|Hour24)\s*\(\s*(?:true|1)\s*\)|\$DATETIME\b|\$SECOND\b)/i

        var wantMedia = false
        var wantCont = false
        var wantSec = false

        function _scanStr(s) {
            if (!s || typeof s !== "string") return
            if (!wantMedia && mediaRe.test(s)) wantMedia = true
            if (!wantCont && contRe.test(s)) wantCont = true
            if (!wantSec && secRe.test(s)) wantSec = true
        }

        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (!obj) continue
            if (obj.type === "progress_widget") {
                var psrc = (obj.progressSource !== undefined && obj.progressSource !== null) ? String(obj.progressSource) : "mediaProgress"
                if (psrc === "mediaProgress") wantMedia = true
                else if (psrc === "dayProgress") wantSec = true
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
            if (wantMedia && wantCont && wantSec) break
        }
        needsMediaProgress = wantMedia
        needsContinuousClock = wantCont
        needsSecondsTick = wantSec
    }

    function scanForMediaProgress(presetOrObjects) {
        scanPresetDemands(presetOrObjects)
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
        }
    }

    Component.onDestruction: {
        if (kbQueryProc.running) kbQueryProc.running = false
    }

    // Weather
    readonly property var currentTemperature: (typeof WeatherService !== "undefined" && WeatherService.currentTemp !== undefined) ? WeatherService.currentTemp : null
    readonly property string weatherIcon: (typeof WeatherService !== "undefined" && WeatherService.weatherIcon) ? WeatherService.weatherIcon : ""

    // Config
    readonly property bool allowCommands: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.allowCommands !== undefined) ? !!LockscreenConfig.allowCommands : false
}
