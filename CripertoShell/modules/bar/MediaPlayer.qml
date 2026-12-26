import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

Scope {
    id: mediaRoot

    property bool _lingerActive: false
    property bool _surfaceWarm: false
    readonly property bool _hasActivePillTarget: Boolean(winLoader.item && winLoader.item._hasPillUnderneath)

    Timer {
        id: openSuppressTimer
        interval: 20
        repeat: false
        onTriggered: {
            if (MediaPlayerState.isExpanded) {
                MediaPlayerState.pillSuppressed = true
            }
        }
    }

    Timer {
        id: warmSurfaceTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (winLoader.active) {
                mediaRoot._surfaceWarm = true
            }
        }
    }

    Timer {
        id: pillRevealTimer
        interval: 175
        repeat: false
        onTriggered: {
            if (MediaPlayerState.isExpanded || !MediaPlayerState.isAnimating) return
            MediaPlayerState.pillSuppressed = false
        }
    }

    Timer {
        id: closeHandoffTimer
        interval: mediaRoot._hasActivePillTarget ? 225 : 195
        repeat: false
        onTriggered: {
            if (MediaPlayerState.isExpanded || !MediaPlayerState.isAnimating) return
            MediaPlayerState.closingHandoff = true
        }
    }

    Timer {
        id: animFinishTimer
        interval: (Theme.animationsEnabled && !GamemodeService.gamemodeActive)
            ? (mediaRoot._hasActivePillTarget ? 245 : 330)
            : 20
        repeat: false
        onTriggered: {
            openSuppressTimer.stop()
            pillRevealTimer.stop()
            closeHandoffTimer.stop()
            if (!MediaPlayerState.isExpanded) {
                MediaPlayerState.isAnimating = false
                MediaPlayerState.pillSuppressed = false
                MediaPlayerState.closingHandoff = false
                MediaPlayerState.expandedFromDynamicIsland = false
            }
        }
    }

    Timer {
        id: lingerTimer
        interval: 2500
        repeat: false
        onTriggered: {
            if (!MediaPlayerState.isExpanded && !MediaPlayerState.isAnimating) {
                mediaRoot._lingerActive = false
                mediaRoot._surfaceWarm = false
            }
        }
    }

    Connections {
        target: HyprlandEvents
        function onFullscreenChanged() {
            if (!MediaPlayerState.isExpanded && !MediaPlayerState.isAnimating) {
                lingerTimer.stop()
                mediaRoot._lingerActive = false
                mediaRoot._surfaceWarm = false
            }
        }
    }

    Connections {
        target: MediaPlayerState
        function onIsExpandedChanged() {
            if (!MediaPlayerState.isExpanded) {
                openSuppressTimer.stop()
                if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                    MediaPlayerState.closingHandoff = false
                    pillRevealTimer.restart()
                    closeHandoffTimer.restart()
                    animFinishTimer.restart()
                } else {
                    pillRevealTimer.stop()
                    closeHandoffTimer.stop()
                    animFinishTimer.stop()
                    MediaPlayerState.isAnimating = false
                    MediaPlayerState.pillSuppressed = false
                    MediaPlayerState.closingHandoff = false
                    MediaPlayerState.expandedFromDynamicIsland = false
                }
                lingerTimer.restart()
            } else {
                pillRevealTimer.stop()
                closeHandoffTimer.stop()
                animFinishTimer.stop()
                lingerTimer.stop()
                mediaRoot._lingerActive = true
                MediaPlayerState.closingHandoff = false
                MediaPlayerState.isAnimating = true
                if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                    MediaPlayerState.pillSuppressed = true
                }
            }
        }
    }

    Component.onDestruction: {
        openSuppressTimer.stop()
        warmSurfaceTimer.stop()
        pillRevealTimer.stop()
        closeHandoffTimer.stop()
        animFinishTimer.stop()
        lingerTimer.stop()
    }

    LazyLoader {
        id: winLoader
        active: MediaPlayerState.isExpanded || MediaPlayerState.isAnimating || mediaRoot._lingerActive

        PanelWindow {
            id: win

            property bool _morphOpen: false
            property bool _morphFadeVisible: false
            property bool _openPending: false
            property bool _destroyed: false
            property int _handledOpenSeq: -1
            property var _lastSourceScreen: null
            property bool _lastSourceDyn: false
            readonly property bool _hasPillUnderneath: win.hasPlayer && MediaPlayerState.activePillItem !== null && MediaPlayerState.pillW > 0

            screen: MediaPlayerState.targetScreen ?? HyprlandEvents.resolveFocusedScreen()
            visible: MediaPlayerState.isExpanded || MediaPlayerState.isAnimating || mediaRoot._lingerActive

            WlrLayershell.namespace:     "mediaplayer_applet"
            WlrLayershell.layer:         WlrLayer.Overlay
            WlrLayershell.exclusiveZone: -1
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            mask: (MediaPlayerState.isExpanded || MediaPlayerState.isAnimating)
                ? null
                : emptyRegion

            Region {
                id: emptyRegion
            }

            anchors.top:    true
            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            exclusiveZone:  -1
            exclusionMode:  ExclusionMode.Ignore
            color:          "transparent"

            readonly property var _scrCfg: BarStyleConfig.effectiveConfigForScreen((win.screen && win.screen.name) ? win.screen.name : "")
            readonly property string _barPos: _scrCfg.barPosition || BarStyleConfig.barPosition
            readonly property string _barStyle: _scrCfg.barStyle || BarStyleConfig.effectiveBarStyle
            readonly property int _barHeight: _scrCfg.barHeight || BarStyleConfig.barHeight
            readonly property real targetW: MediaPlayerState.expandedFromDynamicIsland ? 376 : 360
            readonly property real targetH: MediaPlayerState.expandedFromDynamicIsland ? 176 : 170
            readonly property bool barAtBottom: _barPos === "bottom"
            readonly property bool barAtLeft: _barPos === "left"
            readonly property bool barAtRight: _barPos === "right"
            readonly property bool barVertical: barAtLeft || barAtRight
            readonly property bool isDynIslandMorph: MediaPlayerState.expandedFromDynamicIsland
            readonly property real barExclusion: {
                var st = _barStyle
                if (st === "floating" || st === "islands" || st === "dynamic-island") {
                    var h = _barHeight;
                    var m = BarStyleConfig.effectiveFloatingMargin;
                    var g = HyprlandConfig.gapsOut;
                    var extraBottom = Math.round(m * 0.5) + 4;
                    return Math.max(0, h + (m * 2) + extraBottom - g);
                }
                return _barHeight;
            }
            readonly property real _scrW: (win.screen && win.screen.width > 0) ? win.screen.width : Math.max(win.width, 1)
            readonly property real _scrH: (win.screen && win.screen.height > 0) ? win.screen.height : Math.max(win.height, 1)
            readonly property real sideMargin: HyprlandConfig.gapsOut
            readonly property real rawTargetY: MediaPlayerState.pillY + (MediaPlayerState.pillH / 2) - (targetH / 2)
            readonly property real targetY: {
                if (isDynIslandMorph) {
                    if (barVertical) {
                        return Math.max(sideMargin, Math.min(win._scrH - targetH - sideMargin, MediaPlayerState.pillY))
                    }
                    if (barAtBottom) {
                        return Math.max(sideMargin, MediaPlayerState.pillY + MediaPlayerState.pillH - targetH)
                    }
                    return Math.max(0, MediaPlayerState.pillY)
                }
                return barVertical
                    ? Math.max(sideMargin, Math.min(win._scrH - targetH - sideMargin, rawTargetY))
                    : (barAtBottom
                        ? (win._scrH - (barExclusion + HyprlandConfig.gapsOut) - targetH)
                        : (barExclusion + HyprlandConfig.gapsOut))
            }
            readonly property real rawTargetX: MediaPlayerState.pillX + (MediaPlayerState.pillW / 2) - (targetW / 2)
            readonly property real targetX: {
                if (isDynIslandMorph) {
                    if (barAtLeft) return Math.max(0, MediaPlayerState.pillX)
                    if (barAtRight) return Math.max(sideMargin, MediaPlayerState.pillX + MediaPlayerState.pillW - targetW)
                    return Math.max(sideMargin, Math.min(win._scrW - targetW - sideMargin, rawTargetX))
                }
                return barAtLeft
                    ? (barExclusion + HyprlandConfig.gapsOut)
                    : (barAtRight
                        ? (win._scrW - (barExclusion + HyprlandConfig.gapsOut) - targetW)
                        : Math.max(sideMargin, Math.min(win._scrW - targetW - sideMargin, rawTargetX)))
            }

            function triggerOpenFromCurrentPill() {
                if (!win || win._destroyed) return
                win._lastSourceScreen = MediaPlayerState.targetScreen
                win._lastSourceDyn = MediaPlayerState.expandedFromDynamicIsland
                morphBg._allowMorphAnim = false
                win._morphOpen = false
                win._morphFadeVisible = false
                if (!MediaPlayerState.isExpanded) {
                    win._openPending = false
                    return
                }
                if (win._openPending) return
                win._openPending = true
                Qt.callLater(function() {
                    if (!win || win._destroyed) return
                    win._openPending = false
                    if (!MediaPlayerState.isExpanded) {
                        morphBg._allowMorphAnim = Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        win._morphOpen = false
                        return
                    }
                    if (MediaPlayerState.pillW > 0 && win._scrW > 1 && win._scrH > 1) {
                        morphBg._allowMorphAnim = true
                        win._morphOpen = MediaPlayerState.isExpanded
                        win._morphFadeVisible = MediaPlayerState.isExpanded
                        if (MediaPlayerState.isExpanded && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                            openSuppressTimer.interval = mediaRoot._surfaceWarm ? 20 : 75
                            openSuppressTimer.restart()
                        } else if (MediaPlayerState.isExpanded) {
                            MediaPlayerState.pillSuppressed = true
                        }
                    }
                })
            }

            function resumeMorphOpen() {
                if (!win || win._destroyed) return
                win._lastSourceScreen = MediaPlayerState.targetScreen
                win._lastSourceDyn = MediaPlayerState.expandedFromDynamicIsland
                win._openPending = false
                morphBg._allowMorphAnim = true
                win._morphOpen = true
                win._morphFadeVisible = true
                if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                    openSuppressTimer.interval = mediaRoot._surfaceWarm ? 20 : 75
                    openSuppressTimer.restart()
                } else {
                    MediaPlayerState.pillSuppressed = true
                }
            }

            function _handleStateExpand() {
                if (!MediaPlayerState.isExpanded) return
                if (win._handledOpenSeq === MediaPlayerState.openSeq && (win._morphOpen || win._openPending)) return
                win._handledOpenSeq = MediaPlayerState.openSeq
                if (win.hasPlayer) {
                    win._gPosSnapshot  = win.player.position || 0
                    win._gTimeSnapshot = Date.now() / 1000.0
                    win._gBlockUntil   = 0
                }
                var sameSurface = (win._lastSourceScreen === MediaPlayerState.targetScreen)
                    && (win._lastSourceDyn === MediaPlayerState.expandedFromDynamicIsland)
                if (sameSurface && win._morphFadeVisible && !win._morphOpen && MediaPlayerState.pillW > 0 && win._scrW > 1 && win._scrH > 1) {
                    win.resumeMorphOpen()
                } else {
                    win.triggerOpenFromCurrentPill()
                }
            }

            on_ScrWChanged: {
                if (MediaPlayerState.isExpanded && !win._morphOpen && !win._openPending
                        && MediaPlayerState.pillW > 0 && win._scrW > 1 && win._scrH > 1) {
                    win.triggerOpenFromCurrentPill()
                }
            }
            on_ScrHChanged: {
                if (MediaPlayerState.isExpanded && !win._morphOpen && !win._openPending
                        && MediaPlayerState.pillW > 0 && win._scrW > 1 && win._scrH > 1) {
                    win.triggerOpenFromCurrentPill()
                }
            }

            Component.onCompleted: {
                warmSurfaceTimer.restart()
                if (win.hasPlayer) {
                    var u = win.player.trackArtUrl || ""
                    if (u) win.stableArtUrl = u
                    win._gPosSnapshot  = win.player.position || 0
                    win._gTimeSnapshot = Date.now() / 1000.0
                }
                if (MediaPlayerState.isExpanded) {
                    _handleStateExpand()
                }
            }

            Component.onDestruction: {
                _destroyed = true
                mediaRoot._surfaceWarm = false
                warmSurfaceTimer.stop()
                mprisOverridesRewatchTimer.stop()
            }

    // Lógica de medios
    property real mprisChipW: 26
    property var _mprisOverrides: ({})

    property bool _mprisOverridesSeeded: false

    FileView {
        id: mprisOverridesFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/mpris-overrides.conf"
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            var map = ({})
            var lines = text().split("\n")
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim()
                if (!line || line.startsWith("#")) continue
                var eq = line.indexOf("=")
                if (eq < 0) continue
                var k = line.slice(0, eq).trim().toLowerCase()
                var v = line.slice(eq + 1).trim()
                if (k && v) map[k] = v
            }
            win._mprisOverrides = map
        }
        onLoadFailed: function(error) {
            if (!win._mprisOverridesSeeded) {
                win._mprisOverridesSeeded = true
                mprisOverridesFile.watchChanges = false
                mprisOverridesFile.setText("# MPRIS player overrides (ej: spotify = spotify.svg)\n")
                mprisOverridesRewatchTimer.restart()
            }
        }
        onFileChanged: reload()
    }

    Timer {
        id: mprisOverridesRewatchTimer
        interval: 250
        repeat: false
        onTriggered: mprisOverridesFile.watchChanges = true
    }

    property MprisPlayer _overridePlayer: null
    readonly property MprisPlayer player: {
        if (_overridePlayer !== null && MediaPrefs.isValidPlayer(_overridePlayer)) {
            return _overridePlayer
        }
        return MediaPrefs.pick(Mpris.players.values)
    }
    property bool selectorOpen: false

    property bool hasPlayer: player !== null
    property bool hasCover:  hasPlayer && (player.trackArtUrl || "") !== ""

    property string stableArtUrl: ""
    onPlayerChanged: {
        Qt.callLater(function() {
            if (!win || win._destroyed) return
            var u = player !== null ? (player.trackArtUrl||"") : ""
            if (u && u !== stableArtUrl) stableArtUrl = u
        })
        _gPosSnapshot  = player !== null ? (player.position || 0) : 0
        _gTimeSnapshot = Date.now() / 1000.0
        _gBlockUntil   = 0
    }
    Connections {
        target:  win.player
        enabled: win.hasPlayer
        ignoreUnknownSignals: true
        function onTrackArtUrlChanged() { var u = win.player.trackArtUrl || ""; if (u && u !== win.stableArtUrl) win.stableArtUrl = u }
    }

    property real _gPosSnapshot:  0
    property real _gTimeSnapshot: 0
    property real _gBlockUntil:   0

    Connections {
        target: MediaPlayerState
        function onOpenSeqChanged() {
            if (MediaPlayerState.isExpanded) {
                win._handleStateExpand()
            }
        }
        function onPillWChanged() {
            if (MediaPlayerState.isExpanded && !win._morphOpen && !win._openPending
                    && MediaPlayerState.pillW > 0 && win._scrW > 1 && win._scrH > 1) {
                win.triggerOpenFromCurrentPill()
            }
        }
        function onIsAnimatingChanged() {
            if (!MediaPlayerState.isAnimating && !MediaPlayerState.isExpanded) {
                win._morphFadeVisible = false
                morphBg._allowMorphAnim = false
            }
        }
        function onIsExpandedChanged() {
            if (!MediaPlayerState.isExpanded) {
                win._openPending = false
                if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                    morphBg._allowMorphAnim = true
                    win._morphOpen = false
                } else {
                    morphBg._allowMorphAnim = false
                    win._morphOpen = false
                    win._morphFadeVisible = false
                }
                win._overridePlayer = null
                win.selectorOpen    = false
            } else {
                win._handleStateExpand()
            }
        }
    }

    Connections {
        target: Mpris.players
        function onValuesChanged() {
            if (win._overridePlayer !== null
                    && MediaPrefs.validPlayers(Mpris.players.values).indexOf(win._overridePlayer) === -1)
                win._overridePlayer = null
        }
    }

    function _mprisAppClass(player) {
        if (!player) return ""
        var de   = (player.desktopEntry || "").trim()
        var dbus = (player.dbusName     || "").trim()
        var id   = (player.identity     || "").trim()

        var dbusCandidate = ""
        var mprisPrefix = "org.mpris.MediaPlayer2."
        if (dbus.startsWith(mprisPrefix)) {
            dbusCandidate = dbus.slice(mprisPrefix.length)
                               .replace(/\.(instance[_\w]*|\d+)$/i, "")
        }

        var overrideKeys = [
            dbusCandidate.toLowerCase(),
            de.toLowerCase(),
            id.toLowerCase()
        ]
        for (var oi = 0; oi < overrideKeys.length; oi++) {
            var ok = overrideKeys[oi]
            if (ok && win._mprisOverrides[ok])
                return win._mprisOverrides[ok]
        }

        if (de && (AppService.appByWindowClass(de) || AppService.appById(de))) return de
        if (id && (AppService.appByWindowClass(id) || AppService.appById(id))) return id
        if (dbusCandidate && (AppService.appByWindowClass(dbusCandidate) || AppService.appById(dbusCandidate)))
            return dbusCandidate

        return de || dbusCandidate || id
    }

    Connections {
        id:      globalPlayerConn
        target:  win.player
        enabled: win.hasPlayer
        ignoreUnknownSignals: true

        function onPositionChanged() {
            var now = Date.now() / 1000.0
            if (now < win._gBlockUntil) return
            win._gPosSnapshot  = win.player.position
            win._gTimeSnapshot = now
        }
        function onPlaybackStateChanged() {
            var now = Date.now() / 1000.0
            if (now >= win._gBlockUntil) {
                win._gPosSnapshot  = win.player.position
                win._gTimeSnapshot = now
            }
        }
        function onTrackTitleChanged() {
            var now = Date.now() / 1000.0
            win._gPosSnapshot  = 0
            win._gTimeSnapshot = now
            win._gBlockUntil   = now + 0.60
        }
        function onTrackArtUrlChanged() {
            var now = Date.now() / 1000.0
            if (now >= win._gBlockUntil) {
                win._gPosSnapshot  = 0
                win._gTimeSnapshot = now
                win._gBlockUntil   = now + 0.3
            }
        }
    }

    // Mouse area dismiss por click outside
    MouseArea {
        anchors.fill: parent
        z: 0
        visible: MediaPlayerState.isExpanded
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: {
            if (MediaPlayerState.isExpanded) {
                MediaPlayerState.close()
            }
        }
    }

    // Proxy hitbox de píldora en la barra
    // Permite spam-clicking / jitterclicking inmediato mientras el overlay está activo
    Item {
        id: pillHitboxProxy
        z: 2
        visible: (MediaPlayerState.isExpanded || MediaPlayerState.isAnimating) && !win.isDynIslandMorph && MediaPlayerState.pillW > 0
        x: MediaPlayerState.pillX - 6
        y: win.barAtBottom ? (MediaPlayerState.pillY - 4) : MediaPlayerState.pillY
        width: MediaPlayerState.pillW + 12
        height: Math.max(MediaPlayerState.pillH + 8, BarStyleConfig.barHeight)

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            onClicked: {
                MediaPlayerState.toggle(null, MediaPlayerState.targetScreen, null, MediaPlayerState.expandedFromDynamicIsland)
            }
        }
    }

    // Contenedor fondo morfable
    ClippingRectangle {
        id: morphBg
        z: 1
        visible: MediaPlayerState.isExpanded || MediaPlayerState.isAnimating
        property bool _allowMorphAnim: false

        opacity: (win._morphFadeVisible && !MediaPlayerState.closingHandoff) ? 1.0 : 0.0
        // FBO temporal solo cuando hace fade sin píldora subyacente; con píldora debajo el handoff atómico evita hyprglass
        layer.enabled: !win._hasPillUnderneath && visible && opacity > 0.005 && opacity < 0.995
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && MediaPlayerState.closingHandoff && !win._hasPillUnderneath
            NumberAnimation {
                duration: 95
                easing.type: Easing.InOutQuad
            }
        }

        // Progreso continuo ligado a la geometría del morph para que el título siga al fondo y se adapte
        readonly property real _pillHClamped: Math.max(12.0, MediaPlayerState.pillH)
        readonly property real _morphSpanH: Math.max(1.0, win.targetH - _pillHClamped)
        readonly property real morphProgress: Math.max(0.0, Math.min(1.0, (height - _pillHClamped) / _morphSpanH))

        readonly property int _pillPx: win.isDynIslandMorph
            ? Math.max(10, Math.round(Theme.fontSizeBodySecondary * (win._barHeight / 30.0)))
            : Math.max(9, Math.round(Theme.fontSizeBodySecondary * (win._barHeight / 30.0)))
        readonly property real _expPx: 14.0
        readonly property real _visPx: _pillPx + (_expPx - _pillPx) * morphProgress
        readonly property real _collapsedScale: _pillPx > 0 ? (_visPx / _pillPx) : 1.0
        readonly property real _expandedScale: _visPx / _expPx
        readonly property real _titleCross: Math.max(0.0, Math.min(1.0, (morphProgress - 0.05) / 0.45))

        readonly property real _pillThumbSize: win.isDynIslandMorph ? Math.max(16, Math.round(_pillHClamped) - 8) : 0
        readonly property real _pillLeftPad: win.isDynIslandMorph ? (6 + _pillThumbSize + 6) : 9
        readonly property real _pillRightPad: win.isDynIslandMorph ? 8 : 9

        readonly property real _expLeftPad: (cardCol && titleRow && expandedTitleSlot)
            ? (cardCol.x + titleRow.x + expandedTitleSlot.x)
            : 10
        readonly property real _expRightPad: (cardCol && titleRow && expandedTitleSlot && expandedTitleSlot.width > 0)
            ? (win.targetW - (cardCol.x + titleRow.x + expandedTitleSlot.x + expandedTitleSlot.width))
            : 56
        readonly property real _expCenterY: (cardCol && titleRow && expandedTitleSlot && titleRow.height > 0)
            ? (cardCol.y + titleRow.y + expandedTitleSlot.y + expandedTitleSlot.height / 2)
            : (10 + (win.hasPlayer ? 42 : 26) + 4 + 19)

        readonly property real _curLeftPad: _pillLeftPad + (_expLeftPad - _pillLeftPad) * morphProgress
        readonly property real _curRightPad: _pillRightPad + (_expRightPad - _pillRightPad) * morphProgress
        readonly property real _curCenterY: (height / 2) + (_expCenterY - (height / 2)) * morphProgress
        readonly property real _curAvailW: Math.max(0, width - _curLeftPad - _curRightPad)

        readonly property string _titleExpandedText: win.hasPlayer
            ? (win.player.trackTitle || I18n.t("common.states.untitled"))
            : I18n.t("gameoverlay.multimedia.no_player", "Sin reproductor activo")
        readonly property string _titlePillText: {
            if (!win.hasPlayer) return ""
            var t = win.player.trackTitle || ""
            var a = win.player.trackArtist || ""
            if (!win.isDynIslandMorph && MediaPlayerState.pillShowArtist && t && a) return t + ": " + a
            return t || a || (win.player.identity || "")
        }

        x:      win._morphOpen ? win.targetX : MediaPlayerState.pillX
        y:      win._morphOpen ? win.targetY : MediaPlayerState.pillY
        width:  win._morphOpen ? win.targetW : MediaPlayerState.pillW
        height: win._morphOpen ? win.targetH : MediaPlayerState.pillH
        radius: win._morphOpen
            ? (win.isDynIslandMorph
                ? Math.min(win.targetH / 2, Math.max(HyprlandConfig.rounding, BarStyleConfig.effectiveIslandRadius))
                : HyprlandConfig.rounding)
            : MediaPlayerState.pillRadius

        readonly property real currentBgOpacity: win.isDynIslandMorph
            ? Math.max(win._morphOpen ? 0.84 : 0.78, BarStyleConfig.effectiveIslandOpacity)
            : BarStyleConfig.effectiveAppletOpacity

        color: win.isDynIslandMorph
            ? Theme.elevatedSurface(Theme.surface, 0.04, -0.10, currentBgOpacity)
            : Theme.elevatedSurface(Theme.surface, 0.14, win.hasCover ? -0.10 : 0.06, currentBgOpacity)

        border.width: (win.isDynIslandMorph && BarStyleConfig.borderEnabled) ? BarStyleConfig.borderWidth : 0
        border.color: {
            if (!win.isDynIslandMorph || !BarStyleConfig.borderEnabled) return "transparent"
            var scrName = (win.screen && win.screen.name) ? win.screen.name : ""
            var geo = scrName ? BarStyleConfig.centerIslandGeoForScreen(scrName) : null
            return (geo && geo.valid && geo.borderColor !== undefined)
                ? geo.borderColor
                : Theme.tint(Theme.text, 0.16)
        }

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 180; easing.type: Easing.InOutQuad }
        }

        Behavior on x {
            enabled: morphBg._allowMorphAnim && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
        }
        Behavior on y {
            enabled: morphBg._allowMorphAnim && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
        }
        Behavior on width {
            enabled: morphBg._allowMorphAnim && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
        }
        Behavior on height {
            enabled: morphBg._allowMorphAnim && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
        }
        Behavior on radius {
            enabled: morphBg._allowMorphAnim && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.5 }
        }

        // Absorbe clicks sobre el card cuando está expandido, o permite reabrir si se clica mientras contrae
        MouseArea {
            anchors.fill: parent
            cursorShape: MediaPlayerState.isExpanded ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: {
                if (!MediaPlayerState.isExpanded) {
                    MediaPlayerState.open(null, MediaPlayerState.targetScreen, null, MediaPlayerState.expandedFromDynamicIsland)
                }
            }
        }

        // En píldora con portada, mantener portada con dim uniforme sin blanquear hasta completar el cierre
        Item {
            id: mediaCoverLayer
            anchors.fill: parent
            visible: win.hasCover
            opacity: win.isDynIslandMorph ? (win._morphOpen ? 1.0 : 0.0) : 1.0

            Behavior on opacity {
                enabled: win.isDynIslandMorph && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: win._morphOpen ? 150 : 100; easing.type: Easing.OutCubic }
            }

            Image {
                id: bgCoverImg
                anchors.fill: parent
                source:       win.stableArtUrl
                fillMode:     Image.PreserveAspectCrop
                asynchronous: true
                cache:        false
                sourceSize:   Qt.size(400, 400)
            }

            MediaCoverBackdrop {
                anchors.fill: parent
                showDim: true
                animateDim: false
            }
        }

        // Contenido completo del reproductor
        Item {
            id: mediaCardContent
            width:  win.targetW
            height: win.targetH
            anchors.centerIn: parent

            opacity: (win._morphOpen && !MediaPlayerState.closingHandoff && morphBg.height > Math.max(54, MediaPlayerState.pillH * 1.45)) ? 1.0 : 0.0
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: win._morphOpen ? 110 : 75; easing.type: Easing.OutCubic }
            }

            ColumnLayout {
                id: cardCol
                anchors.fill:    parent
                anchors.margins: 10
                spacing:         4

                // Header: icono app + nombre app
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    AppIcon {
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 42
                        width: 42; height: 42
                        visible: win.hasPlayer
                        appClass: {
                            if (!win.hasPlayer) return ""
                            var _ = win.player.desktopEntry
                            var __ = win.player.dbusName
                            var ___ = win.player.identity
                            return win._mprisAppClass(win.player)
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Item {
                        id: appNameChipAnchor
                        height: 26
                        implicitWidth: win.mprisChipW
                        Layout.preferredWidth: win.mprisChipW
                        Layout.preferredHeight: 26
                        Layout.alignment: Qt.AlignVCenter
                    }
                }

                // Fila: título (reservado para sharedTitleBox) + play/pause
                RowLayout {
                    id: titleRow
                    Layout.fillWidth: true
                    spacing: 8

                    Item {
                        id: expandedTitleSlot
                        Layout.fillWidth: true
                        Layout.preferredHeight: sharedExpandedText.implicitHeight
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // Play / pause
                    ClippingRectangle {
                        id: playPauseBtn
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        width: 38; height: 38
                        readonly property bool isPlaying: win.player && win.player.playbackState === MprisPlaybackState.Playing
                        radius: isPlaying ? 7 : 14
                        opacity: (win.hasPlayer && win.player.canTogglePlaying) ? 1.0 : (win.hasPlayer ? 0.7 : 0.4)
                        Behavior on radius {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
                        }
                        Layout.alignment: Qt.AlignVCenter
                        color: win.hasCover
                               ? MediaColors.accentColor
                               : Qt.hsva(Theme.accent.hsvHue,
                                         Theme.accent.hsvSaturation,
                                         Theme.accent.hsvValue, 0.85)
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 300 }
                        }

                        readonly property color iconColor: MediaColors.textOn(color)

                        Image {
                            anchors.centerIn: parent
                            source: playPauseBtn.isPlaying
                                    ? Theme.iconsPath + "pause.svg"
                                    : Theme.iconsPath + "play.svg"
                            width:      18; height: 18
                            sourceSize: Qt.size(36, 36)
                            layer.enabled: morphBg.visible
                            layer.effect: MultiEffect {
                                colorization:      1
                                colorizationColor: playPauseBtn.iconColor
                                Behavior on colorizationColor {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 200 }
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill:    parent
                            acceptedButtons: Qt.NoButton
                            cursorShape:     Qt.PointingHandCursor
                        }
                        TapHandler {
                            enabled: win.hasPlayer && win.player.canTogglePlaying
                            onTapped: if (win.player && win.player.canTogglePlaying)
                                          win.player.togglePlaying()
                        }
                    }
                }

                // Artista
                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: -6
                    text:    win.hasPlayer ? (win.player.trackArtist || "") : ""
                    color:   Theme.text
                    opacity: 0.60
                    font     { pixelSize: 12; family: Theme.fontFamilyRounded }
                    elide:   Text.ElideRight
                }

                Item { Layout.fillHeight: true }

                // Barra + botones
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    // Anterior
                    MediaIconButton {
                        width: 28; height: 28
                        Layout.alignment: Qt.AlignVCenter
                        iconSource: Theme.iconsPath + "skip-back.svg"
                        effectEnabled: morphBg.visible
                        onClicked: if (win.player && win.player.canGoPrevious) {
                            win.player.previous()
                            popupProgressBar.livePosition = 0
                            popupProgressBar.progress     = 0
                        }
                    }

                    // Barra de progreso
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Item {
                            id: popupProgressBar
                            Layout.fillWidth: true
                            height: 6

                            property real dragProgress: 0
                            property real _posSnapshot:  0
                            property real _timeSnapshot: 0
                            property real livePosition:  0
                            property real progress:      0

                            function takeSnapshot() {
                                if (!win.player || win.player.length <= 0) {
                                    _posSnapshot = 0; _timeSnapshot = 0; return
                                }
                                if (win._gTimeSnapshot > 0) {
                                    _posSnapshot  = win._gPosSnapshot
                                    _timeSnapshot = win._gTimeSnapshot
                                } else {
                                    _posSnapshot  = win.player.position
                                    _timeSnapshot = Date.now() / 1000.0
                                }
                            }

                            function hardReset() {
                                livePosition  = 0
                                progress      = 0
                                _posSnapshot  = 0
                                _timeSnapshot = Date.now() / 1000.0
                            }

                            function tick() {
                                var res = MediaPlayerState.computeInterpolatedPosition(
                                    win.player, _posSnapshot, _timeSnapshot, false)
                                livePosition = res.position
                                progress     = res.progress
                            }

                            Timer {
                                id: progressTimer
                                running:  win.hasPlayer && MediaPlayerState.isExpanded && morphBg.visible
                                interval: 500
                                repeat:   true
                                onTriggered: popupProgressBar.tick()
                                onRunningChanged: if (running) Qt.callLater(function() {
                                    if (!win || win._destroyed || !popupProgressBar) return
                                    popupProgressBar.takeSnapshot()
                                    popupProgressBar.tick()
                                })
                            }

                            Connections {
                                target:  win.player
                                enabled: win.hasPlayer
                                ignoreUnknownSignals: true
                                function onPositionChanged()      { popupProgressBar.takeSnapshot(); popupProgressBar.tick() }
                                function onPlaybackStateChanged() { popupProgressBar.takeSnapshot(); popupProgressBar.tick() }
                                function onLengthChanged()        { popupProgressBar.takeSnapshot(); popupProgressBar.tick() }
                                function onTrackTitleChanged()    { popupProgressBar.hardReset() }
                                function onTrackArtUrlChanged()   { popupProgressBar.hardReset() }
                            }

                            Connections {
                                target:  win
                                function onStableArtUrlChanged() { popupProgressBar.hardReset() }
                                function onPlayerChanged() {
                                    Qt.callLater(function() {
                                        if (!win || win._destroyed || !popupProgressBar) return
                                        popupProgressBar.takeSnapshot()
                                        popupProgressBar.tick()
                                    })
                                }
                            }

                            Component.onCompleted: {
                                Qt.callLater(function() {
                                    if (!win || win._destroyed || !popupProgressBar) return
                                    takeSnapshot()
                                    tick()
                                })
                            }
                            onVisibleChanged: if (visible) {
                                Qt.callLater(function() {
                                    if (!win || win._destroyed || !popupProgressBar) return
                                    takeSnapshot()
                                    tick()
                                })
                            }
                            Connections {
                                target:  MediaPlayerState
                                function onIsExpandedChanged() {
                                    if (MediaPlayerState.isExpanded)
                                        Qt.callLater(function() {
                                            if (!win || win._destroyed || !popupProgressBar) return
                                            popupProgressBar.takeSnapshot()
                                            popupProgressBar.tick()
                                        })
                                }
                            }

                            ClippingRectangle {
                                readonly property real _prog:
                                    popupScrubDrag.active
                                        ? popupProgressBar.dragProgress
                                        : popupProgressBar.progress
                                x: _prog * popupProgressBar.width
                                width: Math.max(0, popupProgressBar.width - x)
                                height: parent.height
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 3
                                color: Qt.hsva(
                                    Theme.text.hsvHue,
                                    Theme.text.hsvSaturation,
                                    Theme.text.hsvValue, 0.15
                                )
                            }

                            WaveProgressBar {
                                anchors.verticalCenter: parent.verticalCenter
                                height: 14
                                width:  Math.max(0,
                                    (popupScrubDrag.active
                                        ? popupProgressBar.dragProgress
                                        : popupProgressBar.progress
                                    ) * popupProgressBar.width - 4)
                                color: win.hasCover
                                       ? MediaColors.accentColor
                                       : Theme.accent
                                playing: win.player
                                    && win.player.playbackState === MprisPlaybackState.Playing
                                dragging: popupScrubDrag.active
                                strokeWidth: 6
                                amplitudeMax: 2
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 300 }
                                }
                            }

                            ClippingRectangle {
                                id: popupScrubDot
                                width: 4; height: 14; radius: 2
                                anchors.verticalCenter: parent.verticalCenter
                                x: popupScrubDrag.active
                                   ? (popupProgressBar.dragProgress * popupProgressBar.width - 2)
                                   : (popupProgressBar.progress    * popupProgressBar.width - 2)
                                color: win.hasCover
                                       ? MediaColors.accentColor
                                       : Theme.accent
                                visible: popupProgressBar.progress > 0
                                scale: popupScrubDrag.active ? 1.3 : 1.0
                                Behavior on scale {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 120 }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 300 }
                                }

                                DragHandler {
                                    id: popupScrubDrag
                                    target:        null
                                    xAxis.enabled: true
                                    yAxis.enabled: false
                                    onActiveChanged: {
                                        if (active) {
                                            popupProgressBar.dragProgress = popupProgressBar.progress
                                        } else if (win.player && win.player.canSeek && win.player.lengthSupported && win.player.length > 0) {
                                            win.player.position =
                                                popupProgressBar.dragProgress * win.player.length
                                        }
                                    }
                                    onCentroidChanged: {
                                        if (active && popupProgressBar.width > 0) {
                                            var nx = Math.max(0, Math.min(popupProgressBar.width,
                                                centroid.position.x + popupScrubDot.x + 2))
                                            popupProgressBar.dragProgress = nx / popupProgressBar.width
                                        }
                                    }
                                }
                                MouseArea {
                                    anchors.fill:    parent
                                    acceptedButtons: Qt.NoButton
                                    cursorShape:     Qt.SizeHorCursor
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: (mouse) => {
                                    if (win.player && win.player.canSeek && win.player.lengthSupported && win.player.length > 0 && popupProgressBar.width > 0) {
                                        win.player.position =
                                            (mouse.x / popupProgressBar.width) * win.player.length
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: {
                                    var s = Math.floor(popupProgressBar.livePosition)
                                    return Math.floor(s / 60) + ":"
                                         + (s % 60).toString().padStart(2, "0")
                                }
                                color:   Theme.text; opacity: 0.605
                                font     { pixelSize: 10; family: Theme.fontFamilyRounded }
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: {
                                    if (!win.player || win.player.length <= 0) return ""
                                    var s = Math.floor(win.player.length)
                                    return Math.floor(s / 60) + ":"
                                         + (s % 60).toString().padStart(2, "0")
                                }
                                color:   Theme.text; opacity: 0.605
                                font     { pixelSize: 10; family: Theme.fontFamilyRounded }
                            }
                        }
                    }

                    // Siguiente
                    MediaIconButton {
                        width: 28; height: 28
                        Layout.alignment: Qt.AlignVCenter
                        iconSource: Theme.iconsPath + "skip-forward.svg"
                        effectEnabled: morphBg.visible
                        onClicked: if (win.player && win.player.canGoNext) {
                            win.player.next()
                            popupProgressBar.livePosition = 0
                            popupProgressBar.progress     = 0
                        }
                    }

                    // Shuffle
                    MediaIconButton {
                        id: shuffleBtn
                        width: 24; height: 28
                        Layout.alignment: Qt.AlignVCenter
                        visible: win.hasPlayer && win.player.shuffleSupported

                        readonly property bool active: win.hasPlayer && win.player.shuffle
                        readonly property color activeColor: win.hasCover
                            ? MediaColors.accentColor : Theme.accent
                        readonly property color mutedColor: Qt.hsva(
                            Theme.text.hsvHue, Theme.text.hsvSaturation,
                            Theme.text.hsvValue, 0.60)

                        iconSource: Theme.iconsPath + "shuffle.svg"
                        iconColor: shuffleBtn.active ? shuffleBtn.activeColor : shuffleBtn.mutedColor
                        animateColor: true
                        effectEnabled: morphBg.visible
                        onClicked: if (win.player && win.player.shuffleSupported)
                                       MediaPlayerState.toggleShuffle(win.player)
                    }

                    // Repeat
                    MediaIconButton {
                        id: repeatBtn
                        width: 24; height: 28
                        Layout.alignment: Qt.AlignVCenter
                        visible: win.hasPlayer && win.player.loopSupported

                        readonly property bool active: win.hasPlayer &&
                            win.player.loopState !== MprisLoopState.None
                        readonly property bool isTrack: win.hasPlayer &&
                            win.player.loopState === MprisLoopState.Track
                        readonly property color activeColor: win.hasCover
                            ? MediaColors.accentColor : Theme.accent
                        readonly property color mutedColor: Qt.hsva(
                            Theme.text.hsvHue, Theme.text.hsvSaturation,
                            Theme.text.hsvValue, 0.60)

                        iconSource: repeatBtn.isTrack
                                ? Theme.iconsPath + "repeat-one.svg"
                                : Theme.iconsPath + "repeat.svg"
                        iconColor: repeatBtn.active ? repeatBtn.activeColor : repeatBtn.mutedColor
                        animateColor: true
                        effectEnabled: morphBg.visible
                        onClicked: if (win.player && win.player.loopSupported)
                                       MediaPlayerState.cycleLoop(win.player)
                    }
                }
            }
        }

        // Mini portada circular de Isla Dinámica durante el inicio/fin del morph
        ClippingRectangle {
            id: dynIslandMiniThumb
            z: 2
            x: 6
            y: (morphBg.height - height) / 2
            width: morphBg._pillThumbSize
            height: morphBg._pillThumbSize
            radius: width / 2
            color: Theme.tint(Theme.text, 0.14)
            opacity: (win.isDynIslandMorph && !win.barVertical && morphBg._pillThumbSize > 0)
                ? Math.max(0.0, 1.0 - Math.min(1.0, morphBg.morphProgress / 0.35))
                : 0.0
            visible: win.isDynIslandMorph && !win.barVertical && opacity > 0.005

            Image {
                anchors.fill: parent
                source: win.hasCover ? win.stableArtUrl : ""
                fillMode: Image.PreserveAspectCrop
                smooth: true
                asynchronous: true
                cache: false
                sourceSize: Qt.size(64, 64)
                visible: win.hasCover
            }

            Image {
                anchors.centerIn: parent
                width: 11
                height: 11
                visible: !win.hasCover
                source: Theme.iconsPath + "library-music.svg"
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.text
                }
            }
        }

        // Título compartido que sigue la geometría y escala del fondo entre píldora y card
        Item {
            id: sharedTitleBox
            z: 2
            x: morphBg._curLeftPad
            y: morphBg._curCenterY - (height / 2)
            width: morphBg._curAvailW
            height: Math.max(sharedCollapsedText.implicitHeight, sharedExpandedText.implicitHeight)
            visible: width > 2

            MenuMarqueeText {
                id: sharedCollapsedText
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                visible: !win.barVertical && opacity > 0.005
                opacity: win.barVertical ? 0.0 : (1.0 - morphBg._titleCross)
                text: morphBg._titlePillText
                color: Theme.text
                fontFamily: Theme.fontFamilyRounded
                pixelSize: morphBg._pillPx
                bold: win.isDynIslandMorph
                active: false
                elideWhenInactive: true
                width: morphBg._collapsedScale > 0.01 ? (sharedTitleBox.width / morphBg._collapsedScale) : 0
                transform: Scale {
                    origin.x: 0
                    origin.y: sharedCollapsedText.height / 2
                    xScale: morphBg._collapsedScale
                    yScale: morphBg._collapsedScale
                }
            }

            MenuMarqueeText {
                id: sharedExpandedText
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                opacity: win.barVertical
                    ? Math.max(0.0, Math.min(1.0, (morphBg.morphProgress - 0.12) / 0.45))
                    : morphBg._titleCross
                visible: opacity > 0.005
                text: morphBg._titleExpandedText
                color: Theme.text
                fontFamily: Theme.fontFamilyRounded
                pixelSize: 14
                bold: true
                gap: 48
                active: MediaPlayerState.isExpanded && win._morphOpen && morphBg.morphProgress >= 0.98
                pauseDuration: 1500
                msPerPx: 12
                minDuration: 0
                elideWhenInactive: true
                width: morphBg._expandedScale > 0.01 ? (sharedTitleBox.width / morphBg._expandedScale) : 0
                transform: Scale {
                    origin.x: 0
                    origin.y: sharedExpandedText.height / 2
                    xScale: morphBg._expandedScale
                    yScale: morphBg._expandedScale
                }
            }
        }
    }

    // Chip overlay (desplegable selector de reproductor)
    Item {
        id: chipOverlay
        z: 10
        opacity: (win._morphOpen && !MediaPlayerState.closingHandoff && win.hasPlayer && morphBg.height > Math.max(54, MediaPlayerState.pillH * 1.45)) ? 1.0 : 0.0
        visible: morphBg.visible && opacity > 0.01
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: win._morphOpen ? 110 : 75; easing.type: Easing.OutCubic }
        }

        readonly property var validPlayers: MediaPrefs.validPlayers(Mpris.players.values)
        readonly property bool showChevron: validPlayers.length > 1
        readonly property color chipColor: win.hasCover
            ? MediaColors.accentColor
            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation,
                      Theme.accent.hsvValue, 0.85)
        readonly property color textColor: MediaColors.textOn(chipColor)
        readonly property int chipH: 26
        readonly property int rowH: 28
        readonly property int listRows: Math.min(validPlayers.length, 4)
        readonly property int listH: listRows * rowH + (listRows + 1) * 4

        Repeater {
            id: nameMeasurer
            model: chipOverlay.validPlayers
            Text {
                visible: false
                text: modelData.identity || modelData.dbusName || "?"
                font { pixelSize: 11; family: Theme.fontFamilyRounded }
            }
        }
        readonly property int listMaxW: {
            var max = 0
            for (var i = 0; i < nameMeasurer.count; i++) {
                var it = nameMeasurer.itemAt(i)
                if (it && it.implicitWidth > max) max = it.implicitWidth
            }
            return Math.ceil(max)
        }

        readonly property int chipWMax: 290
        readonly property int chipWClosed: Math.min(
            Math.ceil(chipText.implicitWidth) + 22 + (showChevron ? 18 : 0), chipWMax)
        readonly property int chipWOpen: Math.min(
            Math.max(chipWClosed, listMaxW + 26), chipWMax)
        readonly property int chipW: win.selectorOpen ? chipWOpen : chipWClosed

        property real chipWAnim: chipWClosed
        onChipWChanged: chipWAnim = chipW
        Behavior on chipWAnim {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.1 }
        }
        onChipWAnimChanged: win.mprisChipW = chipWAnim

        x: morphBg.x + morphBg.width - 10 - chipWAnim
        y: morphBg.y + 18
        width:  chipWAnim
        height: chipH + (win.selectorOpen ? listH : 0)
        clip:   true
        Behavior on height {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.4 }
        }

        MouseArea { anchors.fill: parent }

        Rectangle {
            anchors.fill: parent; radius: 8
            color: chipOverlay.chipColor
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 300 }
            }
        }

        Item {
            width: parent.width; height: chipOverlay.chipH

            Row {
                anchors.centerIn: parent
                spacing: 4

                Text {
                    id: chipText
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.hasPlayer ? (win.player.identity || "") : ""
                    color: chipOverlay.textColor
                    opacity: 0.85
                    font { pixelSize: 11; family: Theme.fontFamilyRounded }
                    elide: Text.ElideRight
                    width: Math.min(Math.ceil(implicitWidth), Math.max(0, chipOverlay.width - 18 - (chipOverlay.showChevron ? 16 : 0)))
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 200 }
                    }
                }

                Image {
                    visible: chipOverlay.showChevron
                    anchors.verticalCenter: parent.verticalCenter
                    source: Theme.iconsPath + "chevron-down.svg"
                    width: 12; height: 12; sourceSize: Qt.size(24, 24)
                    rotation: win.selectorOpen ? 180 : 0
                    Behavior on rotation {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.4 }
                    }
                    layer.enabled: chipOverlay.visible
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: chipOverlay.textColor
                    }
                }
            }

            TapHandler {
                enabled: chipOverlay.showChevron
                onTapped: win.selectorOpen = !win.selectorOpen
            }
            MouseArea {
                anchors.fill: parent
                enabled: chipOverlay.showChevron
                acceptedButtons: Qt.NoButton
                cursorShape: Qt.PointingHandCursor
            }
        }

        Rectangle {
            y: chipOverlay.chipH
            width: parent.width - 16; height: 1
            anchors.horizontalCenter: parent.horizontalCenter
            color: Qt.rgba(1, 1, 1, 0.18)
            opacity: win.selectorOpen ? 1 : 0
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150 }
            }
        }

        Column {
            x: 4; y: chipOverlay.chipH + 4
            width: parent.width - 8
            spacing: 4

            Repeater {
                model: chipOverlay.validPlayers
                delegate: Rectangle {
                    required property var modelData
                    width: parent.width
                    height: chipOverlay.rowH
                    radius: 6
                    readonly property bool isCurrent: modelData === win.player
                    color: isCurrent ? Qt.rgba(1, 1, 1, 0.22) : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
                    }

                    Text {
                        anchors {
                            left: parent.left; verticalCenter: parent.verticalCenter
                            leftMargin: 8
                        }
                        text: modelData.identity || modelData.dbusName || "?"
                        color: chipOverlay.textColor
                        font { pixelSize: 11; family: Theme.fontFamilyRounded }
                        elide: Text.ElideRight
                        width: parent.width - 16
                        opacity: parent.isCurrent ? 1.0 : 0.72
                    }
                    TapHandler {
                        onTapped: {
                            win._overridePlayer = modelData
                            win.selectorOpen = false
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; acceptedButtons: Qt.NoButton
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
        }
    }
        }
    }
}
