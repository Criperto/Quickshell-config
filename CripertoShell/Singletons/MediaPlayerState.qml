pragma Singleton
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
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

    function toggle(pillItem, screen, barWindow) {
        var resolvedScreen = screen || resolveFocusedScreen()
        if (isExpanded) {
            var curName = ""
            var resName = ""
            try { curName = targetScreen ? targetScreen.name : "" } catch(e) {}
            try { resName = resolvedScreen ? resolvedScreen.name : "" } catch(e) {}
            if (curName && resName && curName !== resName) {
                open(pillItem, resolvedScreen, barWindow)
                return
            }
            close()
        } else {
            open(pillItem, resolvedScreen, barWindow)
        }
    }

    function open(pillItem, screen, barWindow) {
        var resolvedScreen = screen || resolveFocusedScreen()
        if (pillItem) {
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
        } else if (pillW <= 0) {
            pillX = 100; pillY = 0; pillW = 150; pillH = 30; pillRadius = 15
        }
        targetScreen = resolvedScreen
        isAnimating = true
        isExpanded = true
    }

    function close() {
        if (!isExpanded && !isAnimating) return
        isAnimating = true
        isExpanded = false
    }

    // ── Shared MPRIS helpers (position interpolation + DBus fallback) ────────
    Process {
        id: _mprisSetProc
        running: false
    }

    Component.onDestruction: {
        _mprisSetProc.running = false
    }

    function _runDbusPlayerSet(player, propName, variantArg) {
        if (!player || !player.dbusName) return
        _mprisSetProc.running = false
        _mprisSetProc.command = [
            "gdbus", "call", "--session",
            "--dest", player.dbusName,
            "--object-path", "/org/mpris/MediaPlayer2",
            "--method", "org.freedesktop.DBus.Properties.Set",
            "org.mpris.MediaPlayer2.Player", propName, variantArg
        ]
        _mprisSetProc.running = true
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
