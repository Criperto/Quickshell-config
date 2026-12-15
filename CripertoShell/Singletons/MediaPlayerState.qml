pragma Singleton
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import QtQuick
import CripertoShell 1.0

Singleton {
    id: root

    property bool isExpanded: false
    property bool isAnimating: false
    property bool isOpening: false

    // Coordenadas de la píldora EN PANTALLA (ya convertidas).
    // El overlay las usa directamente.
    property real pillX: 0
    property real pillY: 0
    property real pillW: 0
    property real pillH: 0
    property real pillRadius: 0
    property var targetScreen: null
    property var activePillItem: null
    property bool expandedFromDynamicIsland: false
    property int openSeq: 0

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen()
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.targetScreen) {
                var oldName = ""
                try {
                    oldName = (root.targetScreen && root.targetScreen.name) ? root.targetScreen.name : ""
                } catch (e) {
                    oldName = ""
                }
                var found = null
                if (oldName && Quickshell.screens) {
                    for (var i = 0; i < Quickshell.screens.length; i++) {
                        if (Quickshell.screens[i] && Quickshell.screens[i].name === oldName) {
                            found = Quickshell.screens[i]
                            break
                        }
                    }
                }
                root.targetScreen = found
            }
        }
    }

    function _syncPillCoords(pillItem, resolvedScreen, barWindow) {
        if (!pillItem) return
        // mapToItem(null) da coordenadas dentro del PanelWindow de la barra.
        var pos = pillItem.mapToItem(null, 0, 0)
        var screenX = pos.x
        var screenY = pos.y

        if (barWindow) {
            var topMargin = (barWindow.WlrLayershell && barWindow.WlrLayershell.margins)
                ? (barWindow.WlrLayershell.margins.top || 0) : 0
            var botMargin = (barWindow.WlrLayershell && barWindow.WlrLayershell.margins)
                ? (barWindow.WlrLayershell.margins.bottom || 0) : 0

            if (BarStyleConfig.barAtBottom) {
                var scrH = resolvedScreen ? resolvedScreen.height : 1080
                screenY = scrH - barWindow.height - botMargin + pos.y
            } else {
                screenY = pos.y + topMargin
            }
        }

        pillX = screenX
        pillY = screenY
        pillW = pillItem.width
        pillH = pillItem.height
        pillRadius = pillItem.radius !== undefined ? pillItem.radius : (pillH / 2)
    }

    function toggle(pillItem, screen, barWindow, fromDynamicIsland) {
        var resolvedScreen = screen || resolveFocusedScreen()
        var asDyn = Boolean(fromDynamicIsland)
        if (isExpanded) {
            var curName = ""
            var resName = ""
            try { curName = targetScreen ? targetScreen.name : "" } catch(e) {}
            try { resName = resolvedScreen ? resolvedScreen.name : "" } catch(e) {}
            var differentSource = (pillItem && activePillItem && activePillItem !== pillItem)
                || (asDyn !== expandedFromDynamicIsland)
            if ((curName && resName && curName !== resName) || differentSource) {
                open(pillItem, resolvedScreen, barWindow, asDyn)
                return
            }
            close()
        } else {
            open(pillItem, resolvedScreen, barWindow, asDyn)
        }
    }

    function open(pillItem, screen, barWindow, fromDynamicIsland) {
        var resolvedScreen = screen || resolveFocusedScreen()
        if (pillItem) {
            activePillItem = pillItem
            _syncPillCoords(pillItem, resolvedScreen, barWindow)
        } else if (pillW <= 0) {
            pillX = 100; pillY = 0; pillW = 150; pillH = 30; pillRadius = 15
        }
        expandedFromDynamicIsland = Boolean(fromDynamicIsland)
        targetScreen = resolvedScreen
        openSeq += 1
        isAnimating = true
        isExpanded = true
    }

    function updateTrackedPillCoords(pillItem, screen, barWindow) {
        if (!pillItem) return
        if (activePillItem && activePillItem !== pillItem) return
        if (isExpanded || isAnimating) return
        _syncPillCoords(pillItem, screen || resolveFocusedScreen(), barWindow)
    }

    function close() {
        if (!isExpanded && !isAnimating) return
        isAnimating = true
        isExpanded = false
    }

    // ── Shared MPRIS helpers (position interpolation + DBus fallback) ────────
    function _runDbusPlayerSet(player, propName, variantArg) {
        if (!player || !player.dbusName) return
        Quickshell.execDetached([
            "gdbus", "call", "--session",
            "--dest", player.dbusName,
            "--object-path", "/org/mpris/MediaPlayer2",
            "--method", "org.freedesktop.DBus.Properties.Set",
            "org.mpris.MediaPlayer2.Player", propName, variantArg
        ])
    }

    function dbusSetShuffle(player, val) {
        _runDbusPlayerSet(player, "Shuffle", "<" + (val ? "true" : "false") + ">")
    }

    function dbusSetLoop(player, str) {
        _runDbusPlayerSet(player, "LoopStatus", "<'" + str + "'>")
    }

    function toggleShuffle(player) {
        if (!player) return
        if (player.shuffleSupported) {
            player.shuffle = !player.shuffle
        } else if (player.canControl) {
            dbusSetShuffle(player, !player.shuffle)
        }
    }

    function cycleLoop(player) {
        if (!player) return
        var next
        if      (player.loopState === MprisLoopState.None)     next = MprisLoopState.Playlist
        else if (player.loopState === MprisLoopState.Playlist) next = MprisLoopState.Track
        else                                                   next = MprisLoopState.None

        if (player.loopSupported) {
            player.loopState = next
        } else if (player.canControl) {
            var s = next === MprisLoopState.Playlist ? "Playlist"
                  : next === MprisLoopState.Track    ? "Track"
                  : "None"
            dbusSetLoop(player, s)
        }
    }

    function computeInterpolatedPosition(player, posSnapshot, timeSnapshot, requireLengthSupported) {
        var checkSupported = (requireLengthSupported !== false)
        if (!player || (checkSupported && !player.lengthSupported) || player.length <= 0) {
            return { position: 0, progress: 0 }
        }
        var pos
        if (player.playbackState === MprisPlaybackState.Playing) {
            var elapsed = (Date.now() / 1000.0) - timeSnapshot
            pos = Math.max(0, Math.min(player.length, posSnapshot + elapsed))
        } else {
            pos = posSnapshot
        }
        return { position: pos, progress: pos / player.length }
    }
}
