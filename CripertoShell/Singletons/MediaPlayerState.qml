pragma Singleton
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import QtQuick
import CripertoShell 1.0

Singleton {
    id: root

    property bool isExpanded: false
    property bool immediateClose: false
    property bool isAnimating: false
    property bool isOpening: false
    property bool pillSuppressed: false
    property bool closingHandoff: false

    // Coordenadas de la píldora EN PANTALLA (ya convertidas).
    // El overlay las usa directamente.
    property real pillX: 0
    property real pillY: 0
    property real pillW: 0
    property real pillH: 0
    property real pillRadius: 0
    property bool pillShowArtist: true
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

    Component.onCompleted: {
        OverlayManager.register("media_player", function(immediate) {
            if (immediate) root.closeImmediate()
            else root.close()
        }, OverlayManager.tierInteractive)
    }

    property bool activePillIsDynamicIsland: false
    property var _barPillSources: ({})
    property var _dynIslandSources: ({})

    function _screenKey(scr) {
        try {
            return (scr && scr.name) ? scr.name : "__default__"
        } catch (e) {
            return "__default__"
        }
    }

    function registerPillSource(pillItem, screen, barWindow, fromDynamicIsland) {
        if (!pillItem) return
        var key = _screenKey(screen)
        var entry = {
            pillItem: pillItem,
            screen: screen || null,
            barWindow: barWindow || null,
            fromDynamicIsland: Boolean(fromDynamicIsland)
        }
        if (fromDynamicIsland) {
            _dynIslandSources[key] = entry
        } else {
            _barPillSources[key] = entry
        }
    }

    function unregisterPillSource(pillItem, screen, fromDynamicIsland) {
        if (!pillItem) return
        var key = _screenKey(screen)
        var map = fromDynamicIsland ? _dynIslandSources : _barPillSources
        if (map[key] && map[key].pillItem === pillItem) {
            delete map[key]
        }
        if (activePillItem === pillItem) {
            activePillItem = null
        }
    }

    function _syncFromRegisteredSource(resolvedScreen, preferDyn) {
        var key = _screenKey(resolvedScreen)
        var entry = preferDyn
            ? (_dynIslandSources[key] || _dynIslandSources["__default__"])
            : (_barPillSources[key] || _barPillSources["__default__"])
        if (!entry || !entry.pillItem) return false
        try {
            if (!entry.pillItem.visible || entry.pillItem.width <= 0 || entry.pillItem.height <= 0) {
                return false
            }
            var ok = _syncPillCoords(entry.pillItem, resolvedScreen || entry.screen, entry.barWindow, false)
            if (ok) {
                activePillItem = entry.pillItem
                activePillIsDynamicIsland = Boolean(entry.fromDynamicIsland)
            }
            return ok
        } catch (e) {
            return false
        }
    }

    function _syncPillCoords(pillItem, resolvedScreen, barWindow, onlyIfOnscreen) {
        if (!pillItem) return false
        if (!(pillItem.width > 0 && pillItem.height > 0)) return false
        if (!barWindow && !pillItem.parent) return false
        if (barWindow && (barWindow.width <= 0 || barWindow.height <= 0)) return false

        // mapToItem(null) da coordenadas dentro del PanelWindow de la barra.
        var pos = pillItem.mapToItem(null, 0, 0)
        if (!pos || !isFinite(pos.x) || !isFinite(pos.y)) return false
        var screenX = pos.x
        var screenY = pos.y

        var scrW = (resolvedScreen && resolvedScreen.width > 0) ? resolvedScreen.width : 1920
        var scrH = (resolvedScreen && resolvedScreen.height > 0) ? resolvedScreen.height : 1080

        if (barWindow) {
            var margins = (barWindow.WlrLayershell && barWindow.WlrLayershell.margins)
                ? barWindow.WlrLayershell.margins : null
            var topMargin = margins ? (margins.top || 0) : 0
            var botMargin = margins ? (margins.bottom || 0) : 0
            var leftMargin = margins ? (margins.left || 0) : 0
            var rightMargin = margins ? (margins.right || 0) : 0

            var barPos = (barWindow._myPosition !== undefined && barWindow._myPosition !== "")
                ? barWindow._myPosition
                : BarStyleConfig.barPosition

            if (barPos === "bottom") {
                screenY = scrH - barWindow.height - botMargin + pos.y
                screenX = pos.x + leftMargin
            } else if (barPos === "right") {
                screenX = scrW - barWindow.width - rightMargin + pos.x
                screenY = pos.y + topMargin
            } else {
                screenX = pos.x + leftMargin
                screenY = pos.y + topMargin
            }
        }

        if (!isFinite(screenX) || !isFinite(screenY)) return false

        var nextX = Math.round(screenX)
        var nextY = Math.round(screenY)
        var nextW = Math.round(pillItem.width)
        var nextH = Math.round(pillItem.height)

        if (onlyIfOnscreen && (nextX + nextW <= 0 || nextY + nextH <= 0 || nextX >= scrW || nextY >= scrH)) {
            return false
        }

        pillX = nextX
        pillY = nextY
        pillW = nextW
        pillH = nextH
        pillRadius = pillItem.radius !== undefined ? pillItem.radius : (nextH / 2)
        if (pillItem.pillShowArtist !== undefined) {
            pillShowArtist = Boolean(pillItem.pillShowArtist)
        }
        return true
    }

    function toggle(pillItem, screen, barWindow, fromDynamicIsland) {
        var resolvedScreen = screen || resolveFocusedScreen()
        var asDyn = (fromDynamicIsland !== undefined)
            ? Boolean(fromDynamicIsland)
            : (pillItem ? false : (activePillItem ? activePillIsDynamicIsland : expandedFromDynamicIsland))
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
        if (!OverlayManager.requestOpen("media_player")) return
        root.immediateClose = false
        var resolvedScreen = screen || resolveFocusedScreen()
        var nextDyn = expandedFromDynamicIsland
        if (pillItem) {
            activePillItem = pillItem
            nextDyn = Boolean(fromDynamicIsland)
            activePillIsDynamicIsland = nextDyn
            _syncPillCoords(pillItem, resolvedScreen, barWindow, false)
        } else {
            var scrName = ""
            try { scrName = (resolvedScreen && resolvedScreen.name) ? resolvedScreen.name : "" } catch (e) {}
            var scrCfg = scrName ? BarStyleConfig.effectiveConfigForScreen(scrName) : null
            var effStyle = (scrCfg && scrCfg.barStyle) ? scrCfg.barStyle : BarStyleConfig.effectiveBarStyle
            var preferDyn = (fromDynamicIsland !== undefined) ? Boolean(fromDynamicIsland) : (effStyle === "dynamic-island")
            if (_syncFromRegisteredSource(resolvedScreen, preferDyn)) {
                nextDyn = activePillIsDynamicIsland
            } else {
                if (fromDynamicIsland !== undefined) {
                    nextDyn = Boolean(fromDynamicIsland)
                } else if (activePillItem) {
                    nextDyn = activePillIsDynamicIsland
                }
                var curTargetName = ""
                try { curTargetName = (targetScreen && targetScreen.name) ? targetScreen.name : "" } catch (e2) {}
                var screenChanged = (scrName !== "" && curTargetName !== "" && scrName !== curTargetName)
                    || (targetScreen !== resolvedScreen)
                var activeBelongsToScreen = false
                if (activePillItem) {
                    var activeEntry = preferDyn
                        ? _dynIslandSources[_screenKey(resolvedScreen)]
                        : _barPillSources[_screenKey(resolvedScreen)]
                    activeBelongsToScreen = Boolean(activeEntry && activeEntry.pillItem === activePillItem)
                }
                if (pillW <= 0 || screenChanged || !activeBelongsToScreen) {
                    var sw = (resolvedScreen && resolvedScreen.width > 0) ? resolvedScreen.width : 1920
                    var sh = (resolvedScreen && resolvedScreen.height > 0) ? resolvedScreen.height : 1080
                    var barPos = (scrCfg && scrCfg.barPosition) ? scrCfg.barPosition : BarStyleConfig.barPosition
                    pillW = 150
                    pillH = 30
                    pillX = Math.round((sw - pillW) / 2)
                    pillY = (barPos === "bottom") ? Math.round(sh - pillH - 12) : 12
                    pillRadius = 15
                }
            }
        }
        expandedFromDynamicIsland = nextDyn
        targetScreen = resolvedScreen
        closingHandoff = false
        isAnimating = true
        isExpanded = true
        openSeq += 1
    }

    function updateTrackedPillCoords(pillItem, screen, barWindow, fromDynamicIsland) {
        if (!pillItem) return
        if (activePillItem && activePillItem !== pillItem) return
        if (isExpanded || isAnimating) return
        if (fromDynamicIsland !== undefined && (!activePillItem || activePillItem === pillItem)) {
            activePillIsDynamicIsland = Boolean(fromDynamicIsland)
        }
        _syncPillCoords(pillItem, screen || resolveFocusedScreen(), barWindow, true)
    }

    function close() {
        root.immediateClose = false
        OverlayManager.release("media_player")
        if (!isExpanded && !isAnimating) return
        _syncFromRegisteredSource(targetScreen || resolveFocusedScreen(), expandedFromDynamicIsland)
        closingHandoff = false
        isAnimating = true
        isExpanded = false
    }

    function closeImmediate() {
        root.immediateClose = true
        OverlayManager.release("media_player")
        isExpanded = false
        isAnimating = false
        pillSuppressed = false
        closingHandoff = false
        expandedFromDynamicIsland = false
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
