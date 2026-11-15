import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

PanelWindow {
    id: win

    screen: MediaPlayerState.targetScreen ?? (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    visible: MediaPlayerState.isExpanded || MediaPlayerState.isAnimating

    WlrLayershell.namespace:     "mediaplayer_applet"
    WlrLayershell.layer:         WlrLayer.Overlay
    WlrLayershell.exclusiveZone: -1
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Evita que Hyprland aplique su animación de mapa/desmapa de ventana (fade 0->1 de capa).
    // La ventana permanece mapeada siempre y conmuta su región de entrada (mask) para pasar clics cuando está inactiva.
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

    readonly property real targetW: 360
    readonly property real targetH: 170
    readonly property bool barAtBottom: BarStyleConfig.barPosition === "bottom"
    readonly property real barExclusion: {
        if (BarStyleConfig.barStyle === "floating") {
            var h = BarStyleConfig.barHeight;
            var m = BarStyleConfig.effectiveFloatingMargin;
            var g = HyprlandConfig.gapsOut;
            var extraBottom = Math.round(m * 0.5) + 4;
            return Math.max(0, h + (m * 2) + extraBottom - g);
        }
        return BarStyleConfig.barHeight;
    }
    readonly property real sideMargin: HyprlandConfig.gapsOut
    readonly property real targetY: barAtBottom
        ? (win.height - (barExclusion + HyprlandConfig.gapsOut) - targetH)
        : (barExclusion + HyprlandConfig.gapsOut)
    readonly property real rawTargetX: MediaPlayerState.pillX + (MediaPlayerState.pillW / 2) - (targetW / 2)
    readonly property real targetX: Math.max(sideMargin, Math.min(win.width - targetW - sideMargin, rawTargetX))

    Timer {
        id: animFinishTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (!MediaPlayerState.isExpanded) {
                MediaPlayerState.isAnimating = false
            }
        }
    }

    Connections {
        target: MediaPlayerState
        function onIsExpandedChanged() {
            if (!MediaPlayerState.isExpanded) {
                animFinishTimer.restart()
            } else {
                animFinishTimer.stop()
                MediaPlayerState.isAnimating = true
            }
        }
    }

    // ── LÓGICA DE MEDIOS ──────────────────────────────────────────────────────
    property real mprisChipW: 26
    property var _mprisOverrides: ({})

    FileView {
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
        onFileChanged: reload()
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
        Qt.callLater(function() { var u = player !== null ? (player.trackArtUrl||"") : ""; if (u && u !== stableArtUrl) stableArtUrl = u })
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
        function onIsExpandedChanged() {
            if (!MediaPlayerState.isExpanded) {
                win._overridePlayer = null
                win.selectorOpen    = false
            } else if (win.hasPlayer) {
                win._gPosSnapshot  = win.player.position || 0
                win._gTimeSnapshot = Date.now() / 1000.0
                win._gBlockUntil   = 0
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

    // ── MOUSE AREA DISMISS POR CLICK OUTSIDE ───────────────────────────────────
    MouseArea {
        anchors.fill: parent
        z: 0
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: {
            if (MediaPlayerState.isExpanded) {
                MediaPlayerState.close()
            }
        }
    }

    // ── PROXY HITBOX DE PÍLDORA EN LA BARRA ────────────────────────────────────
    // Permite spam-clicking / jitterclicking inmediato mientras el overlay está activo
    Item {
        id: pillHitboxProxy
        z: 2
        visible: MediaPlayerState.pillW > 0
        x: MediaPlayerState.pillX - 6
        y: win.barAtBottom ? (MediaPlayerState.pillY - 4) : MediaPlayerState.pillY
        width: MediaPlayerState.pillW + 12
        height: Math.max(MediaPlayerState.pillH + 8, BarStyleConfig.barHeight)

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            onClicked: {
                MediaPlayerState.toggle(null, MediaPlayerState.targetScreen, null)
            }
        }
    }

    // ── CONTENEDOR FONDO MORFABLE ─────────────────────────────────────────────
    ClippingRectangle {
        id: morphBg
        z: 1
        visible: MediaPlayerState.isExpanded || MediaPlayerState.isAnimating

        x:      MediaPlayerState.isExpanded ? win.targetX : MediaPlayerState.pillX
        y:      MediaPlayerState.isExpanded ? win.targetY : MediaPlayerState.pillY
        width:  MediaPlayerState.isExpanded ? win.targetW : MediaPlayerState.pillW
        height: MediaPlayerState.isExpanded ? win.targetH : MediaPlayerState.pillH
        radius: MediaPlayerState.isExpanded ? HyprlandConfig.rounding : MediaPlayerState.pillRadius

        readonly property real currentBgOpacity: (!win.hasCover && !MediaPlayerState.isExpanded)
            ? 1.0
            : BarStyleConfig.effectiveAppletOpacity

        color: Qt.hsva(
            Theme.surface.hsvHue,
            Math.min(1.0, Theme.surface.hsvSaturation),
            Math.min(1.0, Theme.surface.hsvValue + 0.2),
            currentBgOpacity)

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 180; easing.type: Easing.InOutQuad }
        }

        Behavior on x {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 10.8; damping: 0.7; mass: 0.9; epsilon: 0.85 }
        }
        Behavior on y {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 10.8; damping: 0.7; mass: 0.9; epsilon: 0.85 }
        }
        Behavior on width {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 10.8; damping: 0.7; mass: 0.9; epsilon: 0.85 }
        }
        Behavior on height {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 10.8; damping: 0.7; mass: 0.9; epsilon: 0.85 }
        }
        Behavior on radius {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 10.8; damping: 0.7; mass: 0.9; epsilon: 0.85 }
        }

        // Absorbe clicks sobre el card cuando está expandido, o permite reabrir si se clica mientras contrae
        MouseArea {
            anchors.fill: parent
            cursorShape: MediaPlayerState.isExpanded ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: {
                if (!MediaPlayerState.isExpanded) {
                    MediaPlayerState.open(null, MediaPlayerState.targetScreen, null)
                }
            }
        }

        // Portada como fondo (sincrónico para renderizado instantáneo en frame 0)
        Image {
            id: bgCoverImg
            anchors.fill: parent
            visible:      win.hasCover
            source:       win.stableArtUrl
            fillMode:     Image.PreserveAspectCrop
            asynchronous: false
            cache:        false
            sourceSize:   Qt.size(400, 400)
        }

        // Dim overlay
        Rectangle {
            anchors.fill: parent
            color: "#000000"
            visible: win.hasCover
            opacity: (MediaColors.adaptiveOnAccent.r
                    + MediaColors.adaptiveOnAccent.g
                    + MediaColors.adaptiveOnAccent.b) < 1.5 ? 0.35 : 0
        }

        // Viñeta
        Item {
            anchors.fill: parent
            visible: win.hasCover

            Rectangle {
                anchors { top: parent.top; left: parent.left; right: parent.right }
                height: parent.height * 0.65
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: Qt.rgba(MediaColors.accentColor.r * 0.60, MediaColors.accentColor.g * 0.60, MediaColors.accentColor.b * 0.60, 0.90) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
            Rectangle {
                anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
                height: parent.height * 0.605
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.rgba(MediaColors.accentColor.r * 0.60, MediaColors.accentColor.g * 0.60, MediaColors.accentColor.b * 0.60, 0.90) }
                }
            }
            Rectangle {
                anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
                width: parent.width * 0.30
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(MediaColors.accentColor.r * 0.60, MediaColors.accentColor.g * 0.60, MediaColors.accentColor.b * 0.60, 0.72) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
            Rectangle {
                anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                width: parent.width * 0.30
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.rgba(MediaColors.accentColor.r * 0.60, MediaColors.accentColor.g * 0.60, MediaColors.accentColor.b * 0.60, 0.72) }
                }
            }
        }

        // ── TEXTO DE PÍLDORA (visible cuando está contraído) ──────────────────
        // Replica el texto de MediaWidget para continuidad visual durante el morph.
        Item {
            id: pillTextOverlay
            anchors {
                left:           parent.left
                right:          parent.right
                verticalCenter: parent.verticalCenter
                leftMargin:     9
                rightMargin:    9
            }
            height: pillOverlayTextA.implicitHeight
            clip:   true

            opacity: MediaPlayerState.isExpanded ? 0.0 : 1.0
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: MediaPlayerState.isExpanded ? 100 : 150 }
            }

            Text {
                id: pillOverlayTextA
                text: {
                    var t = win.hasPlayer ? (win.player.trackTitle  || "") : ""
                    var a = win.hasPlayer ? (win.player.trackArtist || "") : ""
                    if (t && a) return t + ": " + a
                    return t || a
                }
                color: Theme.text
                font {
                    pixelSize: Math.max(9, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0)))
                    family: Theme.fontFamilyRounded
                }
            }
        }

        // ── CONTENIDO COMPLETO DEL REPRODUCTOR ────────────────────────────────
        Item {
            id: mediaCardContent
            width:  360
            height: 170
            anchors.centerIn: parent

            opacity: MediaPlayerState.isExpanded ? 1.0 : 0.0
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: MediaPlayerState.isExpanded ? 180 : 100 }
            }

            readonly property color adaptiveText: win.hasCover
                ? MediaColors.adaptiveOnAccent
                : MediaColors.textOn(Theme.surface)

            ColumnLayout {
                anchors.fill:    parent
                anchors.margins: 10
                spacing:         4

                // Header: icono app + nombre app
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    AppIcon {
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
                    }
                }

                // Fila: título + play/pause
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Item {
                        id: popupTitleClip
                        Layout.fillWidth: true
                        height: popupTitleA.implicitHeight
                        clip:   true

                        readonly property bool overflows: popupTitleA.implicitWidth > popupTitleClip.width
                        readonly property real gap:    48
                        readonly property real stride: popupTitleA.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: popupTitleClip.overflows && MediaPlayerState.isExpanded
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1500 }
                            NumberAnimation {
                                from: 0; to: -popupTitleClip.stride
                                duration: popupTitleClip.stride * 12
                                easing.type: Easing.Linear
                            }
                        }

                        Text {
                            id: popupTitleA
                            x:    popupTitleClip.overflows ? popupTitleClip.offset : 0
                            text: win.hasPlayer ? (win.player.trackTitle || I18n.t("common.states.untitled")) : I18n.t("gameoverlay.multimedia.no_player", "Sin reproductor activo")
                            color: Theme.text
                            font  { pixelSize: 14; bold: true; family: Theme.fontFamilyRounded }
                            onTextChanged: popupTitleClip.offset = 0
                        }
                        Text {
                            x:       popupTitleClip.overflows
                                     ? popupTitleClip.offset + popupTitleClip.stride
                                     : 0
                            visible: popupTitleClip.overflows
                            text:    popupTitleA.text
                            color:   popupTitleA.color
                            font:    popupTitleA.font
                        }
                    }

                    // PLAY / PAUSE
                    ClippingRectangle {
                        id: playPauseBtn
                        width: 38; height: 38
                        readonly property bool isPlaying: win.player && win.player.playbackState === MprisPlaybackState.Playing
                        radius: isPlaying ? 7 : 14
                        opacity: (win.hasPlayer && win.player.canTogglePlaying) ? 1.0 : (win.hasPlayer ? 0.7 : 0.4)
                        Behavior on radius {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
                        }
                        Layout.alignment: Qt.AlignVCenter
                        color: win.hasCover
                               ? MediaColors.accentColor
                               : Qt.hsva(Theme.accent.hsvHue,
                                         Theme.accent.hsvSaturation,
                                         Theme.accent.hsvValue, 0.85)
                        Behavior on color {
                            enabled: Theme.animationsEnabled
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
                            layer.enabled: win.visible
                            layer.effect: MultiEffect {
                                colorization:      1
                                colorizationColor: playPauseBtn.iconColor
                                Behavior on colorizationColor {
                                    enabled: Theme.animationsEnabled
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

                // ARTISTA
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

                // BARRA + BOTONES
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    // ANTERIOR
                    Item {
                        width: 28; height: 28
                        Layout.alignment: Qt.AlignVCenter
                        Image {
                            anchors.centerIn: parent
                            source:     Theme.iconsPath + "skip-back.svg"
                            width:      16; height: 16
                            sourceSize: Qt.size(32, 32)
                            layer.enabled: win.visible
                            layer.effect: MultiEffect {
                                colorization:      1
                                colorizationColor: Theme.text
                            }
                        }
                        MouseArea {
                            anchors.fill:    parent
                            acceptedButtons: Qt.NoButton
                            cursorShape:     Qt.PointingHandCursor
                        }
                        TapHandler {
                            onTapped: if (win.player && win.player.canGoPrevious) {
                                win.player.previous()
                                popupProgressBar.livePosition = 0
                                popupProgressBar.progress     = 0
                            }
                        }
                    }

                    // BARRA DE PROGRESO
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
                                if (!win.player || win.player.length <= 0) {
                                    livePosition = 0; progress = 0; return
                                }
                                var pos
                                if (win.player.playbackState === MprisPlaybackState.Playing) {
                                    var elapsed = (Date.now() / 1000.0) - _timeSnapshot
                                    pos = Math.max(0, Math.min(win.player.length,
                                                   _posSnapshot + elapsed))
                                } else {
                                    pos = _posSnapshot
                                }
                                livePosition = pos
                                progress     = pos / win.player.length
                            }

                            Timer {
                                id: progressTimer
                                running:  win.hasPlayer && MediaPlayerState.isExpanded
                                interval: 500
                                repeat:   true
                                onTriggered: popupProgressBar.tick()
                                onRunningChanged: if (running) Qt.callLater(function() {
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
                                        popupProgressBar.takeSnapshot()
                                        popupProgressBar.tick()
                                    })
                                }
                            }

                            Component.onCompleted: { Qt.callLater(function() { takeSnapshot(); tick() }) }
                            onVisibleChanged: if (visible) { Qt.callLater(function() { takeSnapshot(); tick() }) }
                            Connections {
                                target:  MediaPlayerState
                                function onIsExpandedChanged() {
                                    if (MediaPlayerState.isExpanded)
                                        Qt.callLater(function() { popupProgressBar.takeSnapshot(); popupProgressBar.tick() })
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
                                    enabled: Theme.animationsEnabled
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
                                    enabled: Theme.animationsEnabled
                                    NumberAnimation { duration: 120 }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled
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
                                        } else if (win.player && win.player.lengthSupported) {
                                            win.player.position =
                                                popupProgressBar.dragProgress * win.player.length
                                        }
                                    }
                                    onCentroidChanged: {
                                        if (active) {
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
                                    if (win.player && win.player.lengthSupported) {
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

                    // SIGUIENTE
                    Item {
                        width: 28; height: 28
                        Layout.alignment: Qt.AlignVCenter
                        Image {
                            anchors.centerIn: parent
                            source:     Theme.iconsPath + "skip-forward.svg"
                            width:      16; height: 16
                            sourceSize: Qt.size(32, 32)
                            layer.enabled: win.visible
                            layer.effect: MultiEffect {
                                colorization:      1
                                colorizationColor: Theme.text
                            }
                        }
                        MouseArea {
                            anchors.fill:    parent
                            acceptedButtons: Qt.NoButton
                            cursorShape:     Qt.PointingHandCursor
                        }
                        TapHandler {
                            onTapped: if (win.player && win.player.canGoNext) {
                                win.player.next()
                                popupProgressBar.livePosition = 0
                                popupProgressBar.progress     = 0
                            }
                        }
                    }

                    // SHUFFLE
                    Item {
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

                        Image {
                            anchors.centerIn: parent
                            source:     Theme.iconsPath + "shuffle.svg"
                            width:      16; height: 16
                            sourceSize: Qt.size(32, 32)
                            layer.enabled: win.visible
                            layer.effect: MultiEffect {
                                colorization:      1
                                colorizationColor: shuffleBtn.active
                                    ? shuffleBtn.activeColor : shuffleBtn.mutedColor
                                Behavior on colorizationColor {
                                    enabled: Theme.animationsEnabled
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
                            onTapped: if (win.player && win.player.shuffleSupported)
                                          win.player.shuffle = !win.player.shuffle
                        }
                    }

                    // REPEAT
                    Item {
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

                        Image {
                            anchors.centerIn: parent
                            source: repeatBtn.isTrack
                                    ? Theme.iconsPath + "repeat-one.svg"
                                    : Theme.iconsPath + "repeat.svg"
                            width:      16; height: 16
                            sourceSize: Qt.size(32, 32)
                            layer.enabled: win.visible
                            layer.effect: MultiEffect {
                                colorization:      1
                                colorizationColor: repeatBtn.active
                                    ? repeatBtn.activeColor : repeatBtn.mutedColor
                                Behavior on colorizationColor {
                                    enabled: Theme.animationsEnabled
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
                            onTapped: {
                                if (!win.player || !win.player.loopSupported) return
                                if (win.player.loopState === MprisLoopState.None)
                                    win.player.loopState = MprisLoopState.Playlist
                                else if (win.player.loopState === MprisLoopState.Playlist)
                                    win.player.loopState = MprisLoopState.Track
                                else
                                    win.player.loopState = MprisLoopState.None
                            }
                        }
                    }
                }
            }
        }
    }

    // ── CHIP OVERLAY (DESPLEGABLE SELECTOR DE REPRODUCTOR) ────────────────────
    Item {
        id: chipOverlay
        z: 10
        opacity: (MediaPlayerState.isExpanded && win.hasPlayer) ? 1.0 : 0.0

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
            chipText.implicitWidth + 20 + (showChevron ? 18 : 0), chipWMax)
        readonly property int chipWOpen: Math.min(
            Math.max(chipWClosed, listMaxW + 24), chipWMax)
        readonly property int chipW: win.selectorOpen ? chipWOpen : chipWClosed

        property real chipWAnim: chipWClosed
        onChipWChanged: chipWAnim = chipW
        Behavior on chipWAnim {
            enabled: Theme.animationsEnabled
            SpringAnimation { spring: 9.7; damping: 0.6; mass: 0.9; epsilon: 0.4 }
        }
        onChipWAnimChanged: win.mprisChipW = chipWAnim

        x: morphBg.x + morphBg.width - 10 - chipWAnim
        y: morphBg.y + 18
        width:  chipWAnim
        height: chipH + (win.selectorOpen ? listH : 0)
        clip:   true
        Behavior on height {
            enabled: Theme.animationsEnabled
            SpringAnimation { spring: 9.7; damping: 0.6; mass: 0.9; epsilon: 0.4 }
        }

        MouseArea { anchors.fill: parent }

        Rectangle {
            anchors.fill: parent; radius: 8
            color: chipOverlay.chipColor
            Behavior on color {
                enabled: Theme.animationsEnabled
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
                    width: implicitWidth
                    Behavior on color {
                        enabled: Theme.animationsEnabled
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
                        enabled: Theme.animationsEnabled
                        SpringAnimation { spring: 9.7; damping: 0.6; mass: 0.9; epsilon: 0.4 }
                    }
                    layer.enabled: win.visible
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
                enabled: Theme.animationsEnabled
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
                        enabled: Theme.animationsEnabled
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
