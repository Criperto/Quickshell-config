pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Item {
    id: env

    // ─── THEME & ANIMATIONS (P9 / B6) ───────────────────────────────────────────
    readonly property bool gamemodeActive: (typeof GamemodeService !== "undefined" && !!GamemodeService.gamemodeActive)
    readonly property bool animationsEnabled: (typeof Theme !== "undefined" && Theme.animationsEnabled !== undefined) ? !!Theme.animationsEnabled : true
    readonly property bool animationsAllowed: animationsEnabled && !gamemodeActive
    readonly property color accent: (typeof Theme !== "undefined" && Theme.accent) ? Theme.accent : "#3b82f6"

    // ─── BATTERY ────────────────────────────────────────────────────────────────
    readonly property bool hasBattery: (typeof BatteryState !== "undefined" && !!BatteryState.hasBattery)
    readonly property bool isCharging: (typeof BatteryState !== "undefined" && !!BatteryState.isCharging)
    readonly property real batteryPercentage: (typeof BatteryState !== "undefined" && BatteryState.hasBattery && BatteryState.percentage !== undefined) ? BatteryState.percentage : 85.0

    // ─── AUDIO ──────────────────────────────────────────────────────────────────
    readonly property real masterVolume: (typeof AudioConfig !== "undefined" && AudioConfig.masterVolume !== undefined) ? AudioConfig.masterVolume : 0.7
    readonly property real volume: masterVolume

    // ─── SCREEN (T5.2) ──────────────────────────────────────────────────────────
    readonly property real screenW: (typeof Quickshell !== "undefined" && Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].width : 1920
    readonly property real screenH: (typeof Quickshell !== "undefined" && Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].height : 1080

    // ─── TIME & CLOCK (T5.2) ─────────────────────────────────────────────────────
    readonly property real t: (typeof LockClock !== "undefined") ? LockClock.t : 0.0
    readonly property int hour: (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate.getHours() : 0
    readonly property int minute: (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate.getMinutes() : 0
    readonly property int second: (typeof TimeProvider !== "undefined" && TimeProvider.currentDate) ? TimeProvider.currentDate.getSeconds() : 0

    // ─── MEDIA PLAYER (MPRIS & MediaPrefs) ──────────────────────────────────────
    readonly property var activePlayer: {
        if (typeof MediaPrefs !== "undefined" && typeof Mpris !== "undefined" && Mpris.players) {
            return MediaPrefs.pick(Mpris.players.values)
        }
        if (typeof Mpris !== "undefined" && Mpris.players && Mpris.players.values && Mpris.players.values.length > 0) {
            return Mpris.players.values[0]
        }
        return null
    }

    readonly property bool isAudioPlaying: {
        if (typeof MediaPlayerState !== "undefined" && !!MediaPlayerState.isPlaying) return true
        if (activePlayer) {
            return activePlayer.playbackState === 1 || (typeof MprisPlaybackState !== "undefined" && activePlayer.playbackState === MprisPlaybackState.Playing)
        }
        return false
    }

    readonly property bool hasMedia: activePlayer !== null && activePlayer !== undefined && !!activePlayer.trackTitle
    readonly property bool hasCover: activePlayer !== null && activePlayer !== undefined && !!activePlayer.trackArtUrl
    readonly property string mediaTitle: activePlayer ? (activePlayer.trackTitle || "") : ""
    readonly property string mediaArtist: activePlayer ? (activePlayer.trackArtist || "") : ""
    readonly property string mediaAlbum: activePlayer ? (activePlayer.trackAlbum || "") : ""
    readonly property string mediaArtUrl: activePlayer ? (activePlayer.trackArtUrl || "") : ""

    readonly property bool canNext: activePlayer ? !!activePlayer.canGoNext : false
    readonly property bool canPrev: activePlayer ? !!activePlayer.canGoPrevious : false
    readonly property int isShuffle: (activePlayer && activePlayer.shuffle) ? 1 : 0
    readonly property int isLoop: {
        if (!activePlayer) return 0
        if (activePlayer.loopState !== undefined) {
            return (activePlayer.loopState !== 0 && (typeof MprisLoopState === "undefined" || activePlayer.loopState !== MprisLoopState.None)) ? 1 : 0
        }
        if (activePlayer.loopStatus !== undefined) return activePlayer.loopStatus !== 0 ? 1 : 0
        return 0
    }

    // MPRIS position / length in seconds
    readonly property real mediaPosition: activePlayer && activePlayer.position !== undefined ? (activePlayer.position / 1000000.0) : 0
    readonly property real mediaLength: activePlayer && activePlayer.length !== undefined ? (activePlayer.length / 1000000.0) : 0
    readonly property real mediaProgress: mediaLength > 0 ? Math.min(1.0, Math.max(0.0, mediaPosition / mediaLength)) : 0

    // ─── OSD / CAPSLOCK ────────────────────────────────────────────────────────
    readonly property bool capsLockActive: (typeof OsdManager !== "undefined") ? !!OsdManager.capsOn : false

    // ─── WEATHER ────────────────────────────────────────────────────────────────
    readonly property var currentTemperature: (typeof WeatherService !== "undefined" && WeatherService.currentTemperature !== undefined) ? WeatherService.currentTemperature : null
    readonly property string weatherIcon: (typeof WeatherService !== "undefined" && WeatherService.weatherIcon) ? WeatherService.weatherIcon : ""

    // ─── CONFIG ─────────────────────────────────────────────────────────────────
    readonly property bool allowCommands: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.allowCommands !== undefined) ? !!LockscreenConfig.allowCommands : false
}
