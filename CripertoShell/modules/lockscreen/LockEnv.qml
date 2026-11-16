pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import CripertoShell 1.0

Item {
    id: env

    // ─── CICLO DE VIDA (modo embebido vs standalone) ─────────────────────────────
    property bool lockActive: true

    // ─── SIMULATION OVERRIDES (Lockscreen Editor) ──────────────────────────────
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

    // ─── THEME & ANIMATIONS (P9 / B6) ───────────────────────────────────────────
    readonly property bool gamemodeActive: (typeof GamemodeService !== "undefined" && !!GamemodeService.gamemodeActive)
    readonly property bool animationsEnabled: (typeof Theme !== "undefined" && Theme.animationsEnabled !== undefined) ? !!Theme.animationsEnabled : true
    readonly property bool animationsAllowed: animationsEnabled && !gamemodeActive
    readonly property color accent: (typeof Theme !== "undefined" && Theme.accent) ? Theme.accent : "#3b82f6"

    // ─── BATTERY ────────────────────────────────────────────────────────────────
    readonly property bool hasBattery: simOverrides.hasBattery !== undefined ? Boolean(simOverrides.hasBattery) : ((typeof BatteryState !== "undefined" && !!BatteryState.hasBattery))
    readonly property bool isCharging: simOverrides.isCharging !== undefined ? Boolean(simOverrides.isCharging) : ((typeof BatteryState !== "undefined" && !!BatteryState.isCharging))
    readonly property real batteryPercentage: {
        if (simOverrides.battery !== undefined) return Number(simOverrides.battery)
        if (simOverrides.batteryPercentage !== undefined) return Number(simOverrides.batteryPercentage)
        return (typeof BatteryState !== "undefined" && BatteryState.hasBattery && BatteryState.percentage !== undefined) ? BatteryState.percentage : 85.0
    }

    // ─── AUDIO ──────────────────────────────────────────────────────────────────
    readonly property real masterVolume: {
        if (simOverrides.volume !== undefined) return Number(simOverrides.volume)
        if (simOverrides.masterVolume !== undefined) return Number(simOverrides.masterVolume)
        return (typeof AudioConfig !== "undefined" && AudioConfig.masterVolume !== undefined) ? AudioConfig.masterVolume : 0.7
    }
    readonly property real volume: masterVolume

    // ─── SCREEN (T5.2) ──────────────────────────────────────────────────────────
    readonly property real screenW: (typeof Quickshell !== "undefined" && Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].width : 1920
    readonly property real screenH: (typeof Quickshell !== "undefined" && Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].height : 1080

    // ─── TIME & CLOCK (T5.2) ─────────────────────────────────────────────────────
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

    // ─── MEDIA PLAYER (MPRIS & MediaPrefs) ──────────────────────────────────────
    readonly property var activePlayer: {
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
        if (hasMedia) return "Canción de Prueba"
        return ""
    }
    readonly property string mediaArtist: {
        if (simOverrides.mediaArtist !== undefined) return String(simOverrides.mediaArtist)
        var _ = env._playerMetaTick
        if (activePlayer && activePlayer.trackArtist) return activePlayer.trackArtist
        if (hasMedia) return "Artista Demo"
        return ""
    }
    readonly property string mediaAlbum: {
        if (simOverrides.mediaAlbum !== undefined) return String(simOverrides.mediaAlbum)
        var _ = env._playerMetaTick
        if (activePlayer && activePlayer.trackAlbum) return activePlayer.trackAlbum
        if (hasMedia) return "Álbum Demo"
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

    // ─── MEDIA POSITION, LENGTH & PROGRESS (T5.3) ──────────────────────────────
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

    function scanForMediaProgress(presetOrObjects) {
        if (!presetOrObjects) {
            needsMediaProgress = false
            return
        }
        var objects = Array.isArray(presetOrObjects) ? presetOrObjects : (presetOrObjects.objects || [])
        var re = /\b(mediaProgress|mediaPosition|mediaLength)\b/
        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (!obj) continue
            if (obj.visibleCondition && re.test(obj.visibleCondition)) {
                needsMediaProgress = true
                return
            }
            if (obj.hitbox && obj.hitbox.enabledWhen && re.test(obj.hitbox.enabledWhen)) {
                needsMediaProgress = true
                return
            }
            if (obj.expressions && typeof obj.expressions === "object") {
                for (var prop in obj.expressions) {
                    if (typeof obj.expressions[prop] === "string" && re.test(obj.expressions[prop])) {
                        needsMediaProgress = true
                        return
                    }
                }
            }
        }
        needsMediaProgress = false
    }

    Connections {
        target: (typeof LockscreenState !== "undefined") ? LockscreenState : null
        function onObjectsChanged() {
            env.scanForMediaProgress(LockscreenState.objects)
        }
    }

    Component.onCompleted: {
        if (typeof LockscreenState !== "undefined" && LockscreenState.objects) {
            env.scanForMediaProgress(LockscreenState.objects)
        }
    }

    // MPRIS position / length in seconds (safe reading)
    readonly property real mediaPosition: {
        if (simOverrides.mediaPosition !== undefined) return Number(simOverrides.mediaPosition)
        var _ = _mediaPollTick
        if (!activePlayer) return 0.0
        var pos = activePlayer.position
        if (pos === undefined || typeof pos !== "number" || isNaN(pos) || !isFinite(pos) || pos < 0) return 0.0
        return pos
    }

    readonly property real mediaLength: {
        if (simOverrides.mediaLength !== undefined) return Number(simOverrides.mediaLength)
        if (!activePlayer) return 0.0
        var len = activePlayer.length
        if (len === undefined || typeof len !== "number" || isNaN(len) || !isFinite(len) || len <= 0) return 0.0
        return len
    }

    readonly property real mediaProgress: {
        if (simOverrides.mediaProgress !== undefined) return Number(simOverrides.mediaProgress)
        var len = mediaLength
        if (len <= 0) return 0.0
        var pos = mediaPosition
        return Math.min(1.0, Math.max(0.0, pos / len))
    }

    // ─── OSD / CAPSLOCK / PASSWORD STATE ───────────────────────────────────────
    readonly property bool capsLockActive: {
        if (simOverrides.isCapsLock !== undefined) return Boolean(simOverrides.isCapsLock)
        if (simOverrides.capsLockActive !== undefined) return Boolean(simOverrides.capsLockActive)
        return (typeof OsdManager !== "undefined") ? !!OsdManager.capsOn : false
    }

    readonly property bool isWrongPassword: {
        if (simOverrides.isWrongPassword !== undefined) return Boolean(simOverrides.isWrongPassword)
        return false
    }

    // ─── WEATHER ────────────────────────────────────────────────────────────────
    readonly property var currentTemperature: (typeof WeatherService !== "undefined" && WeatherService.currentTemperature !== undefined) ? WeatherService.currentTemperature : null
    readonly property string weatherIcon: (typeof WeatherService !== "undefined" && WeatherService.weatherIcon) ? WeatherService.weatherIcon : ""

    // ─── CONFIG ─────────────────────────────────────────────────────────────────
    readonly property bool allowCommands: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.allowCommands !== undefined) ? !!LockscreenConfig.allowCommands : false
}
