import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: multimediaMenu

    // ── Metadata para auto-descubrimiento ────────────────────────────────────
    readonly property string menuIcon:  "music-note"
    readonly property string menuLabel: "Multimedia"

    // ── Foco teclado (el padre lo sobreescribe vía Qt.binding) ───────────────
    property bool inputFocused: true

    // ── Índice de navegación ─────────────────────────────────────────────────
    // 0 = slider de progreso
    // 1 = botón anterior
    // 2 = botón play/pause
    // 3 = botón siguiente
    // 4 = shuffle   5 = repeat
    // 6 = resincronizar scroll de letras
    property int  keyIndex:     0
    property bool sliderActive: false
    property bool autoScroll:   true
    onAutoScrollChanged: {
        if (autoScroll && keyIndex === 6) {
            keyIndex = 0
        }
    }

    // ── SELECCIÓN DE REPRODUCTOR ─────────────────────────────────────────────
    property MprisPlayer mediaPlayer: MediaPrefs.pick(Mpris.players.values)

    property bool hasPlayer: mediaPlayer !== null
    property bool hasCover:  hasPlayer && (mediaPlayer.trackArtUrl || "") !== ""

    // Luminancia promedio del accent extraído → true cuando la portada es clara
    readonly property bool coverIsLight: {
        var c = MediaColors.accentColor
        return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > 0.52
    }

    // URL de portada estable: solo se actualiza cuando la URL nueva es
    // no-vacía Y distinta a la actual, para evitar recargas innecesarias.
    property string stableArtUrl: ""
    onMediaPlayerChanged: {
        // Sincrónico: stableArtUrl debe estar listo antes de que cualquier
        // Qt.callLater posterior intente usarlo.
        var u = mediaPlayer !== null ? (mediaPlayer.trackArtUrl || "") : ""
        if (u && u !== stableArtUrl) stableArtUrl = u
        _gPosSnapshot  = mediaPlayer !== null ? (mediaPlayer.position || 0) : 0
        _gTimeSnapshot = Date.now() / 1000.0
        _gBlockUntil   = 0
        autoScroll     = true
    }
    Connections {
        target:  multimediaMenu.mediaPlayer
        enabled: multimediaMenu.hasPlayer
        ignoreUnknownSignals: true
        function onTrackArtUrlChanged() {
            var u = multimediaMenu.mediaPlayer.trackArtUrl || ""
            if (u && u !== multimediaMenu.stableArtUrl) multimediaMenu.stableArtUrl = u
        }
    }

    // ── Snapshot global de posición ───────────────────────────────────────────
    property real _gPosSnapshot:  0
    property real _gTimeSnapshot: 0
    property real _gBlockUntil:   0

    // Posición / progreso para la UI
    property real livePosition: 0
    property real liveProgress: 0

    // currentLineIndex se recalcula con el tick existente (500 ms).
    readonly property int currentLineIndex: {
        var arr = LyricsService.lines
        if (!arr || arr.length === 0) return -1
        var t = livePosition
        for (var i = arr.length - 1; i >= 0; i--)
            if (arr[i].t <= t) return i
        return -1
    }

    // ── Connections del player ────────────────────────────────────────────────
    Connections {
        id:      globalPlayerConn
        target:  multimediaMenu.mediaPlayer
        enabled: multimediaMenu.hasPlayer

        function onPositionChanged() {
            var now = Date.now() / 1000.0
            if (now < multimediaMenu._gBlockUntil) return
            multimediaMenu._gPosSnapshot  = multimediaMenu.mediaPlayer.position
            multimediaMenu._gTimeSnapshot = now
        }
        function onPlaybackStateChanged() {
            var now = Date.now() / 1000.0
            if (now >= multimediaMenu._gBlockUntil) {
                multimediaMenu._gPosSnapshot  = multimediaMenu.mediaPlayer.position
                multimediaMenu._gTimeSnapshot = now
            }
            multimediaMenu.tick()
        }
        function onTrackTitleChanged() {
            var now = Date.now() / 1000.0
            multimediaMenu._gPosSnapshot  = 0
            multimediaMenu._gTimeSnapshot = now
            multimediaMenu._gBlockUntil   = now + 0.60
            multimediaMenu.autoScroll     = true
            multimediaMenu.tick()
        }
        function onTrackArtUrlChanged() {
            var now = Date.now() / 1000.0
            if (now >= multimediaMenu._gBlockUntil) {
                multimediaMenu._gPosSnapshot  = 0
                multimediaMenu._gTimeSnapshot = now
                multimediaMenu._gBlockUntil   = now + 0.3
            }
        }
        function onLengthChanged() {
            var now = Date.now() / 1000.0
            multimediaMenu._gPosSnapshot  = multimediaMenu.mediaPlayer.position || 0
            multimediaMenu._gTimeSnapshot = now
            multimediaMenu.tick()
        }
    }

    // ── Tomar snapshot de posición ────────────────────────────────────────────
    // Relee siempre la posición actual del player. Quickshell extrapola position
    // en vivo (last-known + elapsed), así que mediaPlayer.position es fresco.
    function takeSnapshot() {
        if (!hasPlayer || !mediaPlayer.lengthSupported || mediaPlayer.length <= 0) {
            _gPosSnapshot = 0; _gTimeSnapshot = Date.now() / 1000.0; return
        }
        _gPosSnapshot  = mediaPlayer.position || 0
        _gTimeSnapshot = Date.now() / 1000.0
    }

    // ── Calcular posición/progreso interpolados ───────────────────────────────
    function tick() {
        if (!hasPlayer || !mediaPlayer.lengthSupported || mediaPlayer.length <= 0) {
            livePosition = 0; liveProgress = 0; return
        }
        var pos
        if (mediaPlayer.playbackState === MprisPlaybackState.Playing) {
            var elapsed = (Date.now() / 1000.0) - _gTimeSnapshot
            pos = Math.max(0, Math.min(mediaPlayer.length, _gPosSnapshot + elapsed))
        } else {
            pos = _gPosSnapshot
        }
        livePosition = pos
        liveProgress = pos / mediaPlayer.length
    }

    // ── Timer: actualiza posición cada 500 ms ─────────────────────────────────
    // Mientras el menú esté visible, resincronizar snapshot cada segundo para
    // evitar drift acumulado y reflejar cambios externos (seek por Media keys,
    // cambios de playback no reportados por el bus, etc.).
    Timer {
        id: tickTimer
        interval: 500
        repeat:   true
        // Sólo corre cuando hay player Y este menú está visible — evita gastar
        // cycles de tick() mientras GameOverlay esté en otro sub-menú.
        running:  multimediaMenu.hasPlayer && multimediaMenu.menuActive
        property int _resyncCounter: 0
        onTriggered: {
            if (multimediaMenu.menuActive) {
                _resyncCounter++
                if (_resyncCounter >= 2) {
                    _resyncCounter = 0
                    multimediaMenu.takeSnapshot()
                }
            }
            multimediaMenu.tick()
        }
        onRunningChanged: if (running) Qt.callLater(function() {
            multimediaMenu.takeSnapshot()
            multimediaMenu.tick()
        })
    }

    onHasPlayerChanged: {
        if (!hasPlayer && keyIndex >= 1) {
            keyIndex     = 0
            sliderActive = false
        }
    }

    readonly property bool menuActive: parent ? parent.visible : false
    onMenuActiveChanged: {
        if (menuActive) {
            // Releer posición al instante sin bloqueo, para que la barra no
            // empiece en 0 al abrir el menú con una canción ya en curso.
            multimediaMenu._gBlockUntil = 0
            autoScroll = true
            Qt.callLater(function() {
                if (hasPlayer) {
                    var u = mediaPlayer.trackArtUrl || ""
                    if (u && u !== stableArtUrl) stableArtUrl = u
                }
                takeSnapshot()
                tick()
            })
        }
    }
    Component.onCompleted: {
        if (hasPlayer) {
            var u = mediaPlayer.trackArtUrl || ""
            if (u) stableArtUrl = u
        }
        if (menuActive) Qt.callLater(function() {
            takeSnapshot(); tick()
        })
    }

    // Re-sync cuando llega un player nuevo al bus (arranque con música pausada)
    Connections {
        target: Mpris.players
        function onValuesChanged() {
            Qt.callLater(function() {
                if (!multimediaMenu.hasPlayer) return
                var u = multimediaMenu.mediaPlayer.trackArtUrl || ""
                if (u && u !== multimediaMenu.stableArtUrl) multimediaMenu.stableArtUrl = u
                multimediaMenu.takeSnapshot()
                multimediaMenu.tick()
            })
        }
    }

    // Extractor de color movido a GameOverlay.qml (mediaColorSource) — el Canvas
    // no puede pintar si vive dentro de un Loader con visible:false precargado.

    // ── Shuffle / Loop ────────────────────────────────────────────────────────
    // Proceso reutilizable para bypass DBus cuando Quickshell no reconoce
    // shuffleSupported/loopSupported (ej. Tidal): gdbus Set directo.
    Process {
        id: mprisSetProc
        running: false
    }

    function _dbusSetShuffle(val) {
        if (!hasPlayer || !mediaPlayer.dbusName) return
        mprisSetProc.running = false
        mprisSetProc.command = [
            "gdbus", "call", "--session",
            "--dest", mediaPlayer.dbusName,
            "--object-path", "/org/mpris/MediaPlayer2",
            "--method", "org.freedesktop.DBus.Properties.Set",
            "org.mpris.MediaPlayer2.Player", "Shuffle", "<" + (val ? "true" : "false") + ">"
        ]
        mprisSetProc.running = true
    }

    function _dbusSetLoop(str) {
        if (!hasPlayer || !mediaPlayer.dbusName) return
        mprisSetProc.running = false
        mprisSetProc.command = [
            "gdbus", "call", "--session",
            "--dest", mediaPlayer.dbusName,
            "--object-path", "/org/mpris/MediaPlayer2",
            "--method", "org.freedesktop.DBus.Properties.Set",
            "org.mpris.MediaPlayer2.Player", "LoopStatus", "<'" + str + "'>"
        ]
        mprisSetProc.running = true
    }

    function toggleShuffle() {
        if (!hasPlayer) return
        if (mediaPlayer.shuffleSupported) {
            mediaPlayer.shuffle = !mediaPlayer.shuffle
        } else if (mediaPlayer.canControl) {
            _dbusSetShuffle(!mediaPlayer.shuffle)
        }
    }

    function cycleLoop() {
        if (!hasPlayer) return
        var next
        if      (mediaPlayer.loopState === MprisLoopState.None)     next = MprisLoopState.Playlist
        else if (mediaPlayer.loopState === MprisLoopState.Playlist) next = MprisLoopState.Track
        else                                                         next = MprisLoopState.None

        if (mediaPlayer.loopSupported) {
            mediaPlayer.loopState = next
        } else if (mediaPlayer.canControl) {
            var s = next === MprisLoopState.Playlist ? "Playlist"
                  : next === MprisLoopState.Track    ? "Track"
                  : "None"
            _dbusSetLoop(s)
        }
    }

    // ── Mover slider de progreso con teclado (±5%) ───────────────────────────
    function stepSlider(delta) {
        if (keyIndex === 0
            && multimediaMenu.hasPlayer
            && multimediaMenu.mediaPlayer.lengthSupported
            && multimediaMenu.mediaPlayer.length > 0) {
            var p = Math.max(0, Math.min(1.0, multimediaMenu.liveProgress + delta * 0.05))
            multimediaMenu.mediaPlayer.position = p * multimediaMenu.mediaPlayer.length
            multimediaMenu._gPosSnapshot  = p * multimediaMenu.mediaPlayer.length
            multimediaMenu._gTimeSnapshot = Date.now() / 1000.0
            multimediaMenu.livePosition   = multimediaMenu._gPosSnapshot
            multimediaMenu.liveProgress   = p
        }
    }

    // ── Teclado ──────────────────────────────────────────────────────────────
    Keys.onPressed: event => {

        if (multimediaMenu.sliderActive) {
            if (event.key === Qt.Key_Left) {
                multimediaMenu.stepSlider(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                multimediaMenu.stepSlider(1)
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
                multimediaMenu.sliderActive = false
                event.accepted = true
            } else if (event.key === Qt.Key_Down) {
                multimediaMenu.sliderActive = false
                multimediaMenu.keyIndex = 1
                event.accepted = true
            } else if (event.key === Qt.Key_Up) {
                multimediaMenu.sliderActive = false
                event.accepted = true
            }
            return
        }

        if (event.key === Qt.Key_Down) {
            // Saltos diagonales entre filas:
            //   [prev=1] [play=2] [next=3]
            //      [shuffle=4]  [repeat=5]
            if      (multimediaMenu.keyIndex === 1) multimediaMenu.keyIndex = 4  // prev   → shuffle
            else if (multimediaMenu.keyIndex === 2) multimediaMenu.keyIndex = 4  // play   → shuffle
            else if (multimediaMenu.keyIndex === 3) multimediaMenu.keyIndex = 5  // next   → repeat
            else if (multimediaMenu.keyIndex === 4) {
                multimediaMenu.keyIndex = syncScrollBtn.visible ? 6 : 0          // shuffle → sync or slider
            } else if (multimediaMenu.keyIndex === 5) {
                multimediaMenu.keyIndex = syncScrollBtn.visible ? 6 : 0          // repeat  → sync or slider
            } else if (multimediaMenu.keyIndex === 6) {
                multimediaMenu.keyIndex = 0                                      // sync    → slider
            } else {
                multimediaMenu.keyIndex = 1                                      // slider  → prev
            }
            event.accepted = true

        } else if (event.key === Qt.Key_Up) {
            if      (multimediaMenu.keyIndex === 0) {
                multimediaMenu.keyIndex = syncScrollBtn.visible ? 6 : (multimediaMenu.hasPlayer ? 5 : 3)
            } else if (multimediaMenu.keyIndex === 1) multimediaMenu.keyIndex = 0  // prev  → slider
            else if (multimediaMenu.keyIndex === 2) multimediaMenu.keyIndex = 0  // play  → slider
            else if (multimediaMenu.keyIndex === 3) multimediaMenu.keyIndex = 0  // next  → slider
            else if (multimediaMenu.keyIndex === 4) multimediaMenu.keyIndex = 1  // shuffle → prev
            else if (multimediaMenu.keyIndex === 5) multimediaMenu.keyIndex = 3  // repeat  → next
            else if (multimediaMenu.keyIndex === 6) {
                multimediaMenu.keyIndex = 5                                      // sync    → repeat
            }
            event.accepted = true

        } else if (event.key === Qt.Key_Right) {
            if ((multimediaMenu.keyIndex >= 1 && multimediaMenu.keyIndex < 3) ||
                 multimediaMenu.keyIndex === 4) {
                multimediaMenu.keyIndex++
                event.accepted = true
            }

        } else if (event.key === Qt.Key_Left) {
            if (multimediaMenu.keyIndex === 2 || multimediaMenu.keyIndex === 3 ||
                multimediaMenu.keyIndex === 5) {
                multimediaMenu.keyIndex--
                event.accepted = true
            }
            // keyIndex 1 o 4 o 6: Left no aceptado → el padre cierra el panel

        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
            if (multimediaMenu.keyIndex === 0) {
                multimediaMenu.sliderActive = true
            } else if (multimediaMenu.keyIndex === 1) {
                if (multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.canGoPrevious) {
                    multimediaMenu.mediaPlayer.previous()
                    multimediaMenu._gPosSnapshot  = 0
                    multimediaMenu._gTimeSnapshot = Date.now() / 1000.0
                    multimediaMenu.livePosition   = 0
                    multimediaMenu.liveProgress   = 0
                }
            } else if (multimediaMenu.keyIndex === 2) {
                if (multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.canTogglePlaying)
                    multimediaMenu.mediaPlayer.togglePlaying()
            } else if (multimediaMenu.keyIndex === 3) {
                if (multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.canGoNext) {
                    multimediaMenu.mediaPlayer.next()
                    multimediaMenu._gPosSnapshot  = 0
                    multimediaMenu._gTimeSnapshot = Date.now() / 1000.0
                    multimediaMenu.livePosition   = 0
                    multimediaMenu.liveProgress   = 0
                }
            } else if (multimediaMenu.keyIndex === 4) {
                multimediaMenu.toggleShuffle()
            } else if (multimediaMenu.keyIndex === 5) {
                multimediaMenu.cycleLoop()
            } else if (multimediaMenu.keyIndex === 6) {
                multimediaMenu.autoScroll = true
                multimediaMenu.scrollToCurrentLine()
            }
            event.accepted = true
        }
        // Escape: NO se acepta → el padre cierra el overlay
    }

    // ── UI ───────────────────────────────────────────────────────────────────
    // Cabecera fija (no scrollea): título + tarjeta + filas de botones + header letras
    Column {
        id: topFixed
        anchors {
            top:   parent.top
            left:  parent.left
            right: parent.right
            topMargin: 32
        }
        spacing: 0

            // ─── Título del panel ────────────────────────────────────────────
            Text {
                width:          parent.width - 40
                x:              20
                text:           I18n.t("gameoverlay.multimedia.title", "Multimedia")
                color:          Theme.foreground
                font.family:    Theme.fontFamily
                font.pointSize: 14
                font.weight:    Font.DemiBold
                bottomPadding:  12
            }

            // ═══════════════════ SIN REPRODUCTOR ═════════════════════════════
            Item {
                width:   parent.width
                height:  multimediaMenu.hasPlayer ? 0 : noPlayerLabel.implicitHeight + 24
                visible: !multimediaMenu.hasPlayer
                clip:    true
                Behavior on height {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                Text {
                    id: noPlayerLabel
                    anchors.centerIn: parent
                    text:           I18n.t("gameoverlay.multimedia.no_player", "Sin reproductor activo")
                    color:          Theme.muted
                    font.family:    Theme.fontFamily
                    font.pointSize: 10
                }
            }

            // ═══════════════════ REPRODUCTOR MULTIMEDIA ══════════════════════
            Item {
                id: mediaCardWrap
                width:   parent.width
                height:  multimediaMenu.hasPlayer ? mediaCardCol.implicitHeight : 0
                visible: multimediaMenu.hasPlayer
                clip:    true
                Behavior on height {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                Column {
                    id: mediaCardCol
                    width:   parent.width
                    spacing: 10

                    // ── Tarjeta con info y slider ────────────────────────────
                    ClippingRectangle {
                        id: mediaCard
                        width:  parent.width - 24
                        height: 118
                        anchors.horizontalCenter: parent.horizontalCenter
                        radius: 12
                        color: multimediaMenu.hasCover
                            ? "#181818"
                            : Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.05)

                        // Cover como fondo
                        Image {
                            anchors.fill: parent
                            visible:      multimediaMenu.hasCover
                            source:       multimediaMenu.stableArtUrl
                            fillMode:     Image.PreserveAspectCrop
                            asynchronous: true
                            cache:        false
                            sourceSize:   Qt.size(400, 400)
                        }
                        // Viñeta: oscurece bordes, centro transparente
                        Item {
                            anchors.fill: parent
                            visible: multimediaMenu.hasCover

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

                        Column {
                            anchors.fill:    parent
                            anchors.margins: 14
                            spacing: 2


                            // Título con marquee
                            Item {
                                id: mpTitleClip
                                width:  parent.width
                                height: mpTitleText.implicitHeight
                                clip:   true

                                readonly property bool overflows: mpTitleText.implicitWidth > mpTitleClip.width
                                readonly property real gap:    48
                                readonly property real stride: mpTitleText.implicitWidth + gap
                                property real offset: 0

                                SequentialAnimation on offset {
                                    running: mpTitleClip.overflows && multimediaMenu.hasPlayer && multimediaMenu.visible && Theme.animationsEnabled
                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                    PauseAnimation { duration: 1500 }
                                    NumberAnimation {
                                        from: 0; to: -mpTitleClip.stride
                                        duration: mpTitleClip.stride * 12
                                        easing.type: Easing.Linear
                                    }
                                    onRunningChanged: {
                                        if (!running) mpTitleClip.offset = 0
                                    }
                                }

                                Text {
                                    id: mpTitleText
                                    x: mpTitleClip.overflows ? mpTitleClip.offset : 0
                                    text: multimediaMenu.hasPlayer
                                          ? (multimediaMenu.mediaPlayer.trackTitle || I18n.t("common.states.untitled", "Sin título"))
                                          : ""
                                    color:          Theme.foreground
                                    font.family:    Theme.fontFamily
                                    font.pointSize: 13
                                    font.weight:    Font.DemiBold
                                    onTextChanged: mpTitleClip.offset = 0
                                }
                                Text {
                                    x: mpTitleClip.overflows
                                       ? mpTitleClip.offset + mpTitleClip.stride
                                       : 0
                                    visible: mpTitleClip.overflows
                                    text:    mpTitleText.text
                                    color:   mpTitleText.color
                                    font:    mpTitleText.font
                                }
                            }

                            // Artista
                            Text {
                                width: parent.width
                                text: multimediaMenu.hasPlayer
                                      ? (multimediaMenu.mediaPlayer.trackArtist || "")
                                      : ""
                                color:          Theme.foreground
                                opacity:        0.60
                                font.family:    Theme.fontFamily
                                font.pointSize: 10
                                elide:          Text.ElideRight
                            }

                            Item { width: parent.width; height: 8 }

                            // Slider de progreso
                            Item {
                                id: mpSliderTrack
                                width:  parent.width
                                height: 20

                                readonly property bool kbFocused:
                                    multimediaMenu.inputFocused && multimediaMenu.keyIndex === 0

                                property real dragProgress: 0
                                readonly property bool dragging: mpScrubDrag.active
                                readonly property real prog:
                                    dragging ? dragProgress : multimediaMenu.liveProgress

                                // Riel de fondo — solo desde el final de la onda al thumb
                                Rectangle {
                                    x: mpSliderTrack.prog * mpSliderTrack.width
                                    width: Math.max(0, mpSliderTrack.width - x)
                                    height: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    radius: 3
                                    color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.20)
                                }
                                // Riel de progreso — onda animada cuando hay play
                                WaveProgressBar {
                                    width: Math.max(6, mpSliderTrack.prog * mpSliderTrack.width)
                                    height: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: multimediaMenu.hasCover
                                        ? MediaColors.accentColor : Theme.accent
                                    playing: multimediaMenu.hasPlayer
                                        && multimediaMenu.mediaPlayer.playbackState === MprisPlaybackState.Playing
                                    dragging: mpScrubDrag.active || multimediaMenu.sliderActive
                                    strokeWidth: 6
                                    amplitudeMax: 2.5
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                         ColorAnimation { duration: 300 } }
                                }
                                // Thumb
                                Rectangle {
                                    id: mpThumb
                                    width: 6; height: 20; radius: 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: mpSliderTrack.prog * mpSliderTrack.width - 3
                                    // Activo (modo edit slider) mantiene Theme.color2 pa
                                    // feedback claro. Resto: usa color de portada si hay.
                                    color: {
                                        if (mpSliderTrack.kbFocused && multimediaMenu.sliderActive)
                                            return Theme.color2
                                        if (multimediaMenu.hasCover)
                                            return MediaColors.accentColor
                                        return mpSliderTrack.kbFocused ? Theme.accent : Theme.color2
                                    }
                                    scale: mpScrubDrag.active ? 1.25 : 1
                                    Behavior on scale {
                                        enabled: Theme.animationsEnabled
                                         NumberAnimation { duration: 100 } }
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                         ColorAnimation { duration: 120 } }

                                    DragHandler {
                                        id: mpScrubDrag
                                        target: null
                                        xAxis.enabled: true; yAxis.enabled: false
                                        onActiveChanged: {
                                            if (active) {
                                                mpSliderTrack.dragProgress = multimediaMenu.liveProgress
                                            } else if (multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.lengthSupported) {
                                                multimediaMenu.mediaPlayer.position =
                                                    mpSliderTrack.dragProgress * multimediaMenu.mediaPlayer.length
                                            }
                                        }
                                        onCentroidChanged: {
                                            if (active) {
                                                var tx = centroid.position.x + mpThumb.x + 3
                                                mpSliderTrack.dragProgress =
                                                    Math.max(0, Math.min(1, tx / mpSliderTrack.width))
                                            }
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: Qt.SizeHorCursor
                                    }
                                }
                                // Clic directo en el riel → seek
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: (mouse) => {
                                        multimediaMenu.keyIndex = 0
                                        if (multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.lengthSupported) {
                                            multimediaMenu.mediaPlayer.position =
                                                Math.max(0, Math.min(1, mouse.x / mpSliderTrack.width))
                                                * multimediaMenu.mediaPlayer.length
                                        }
                                    }
                                }
                            }

                            Item { width: parent.width; height: 4 }

                            // Tiempos: posición / duración
                            Item {
                                width:  parent.width
                                height: 12

                                Text {
                                    anchors.left:           parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: {
                                        var s = Math.floor(multimediaMenu.livePosition)
                                        return Math.floor(s / 60) + ":"
                                             + (s % 60).toString().padStart(2, "0")
                                    }
                                    color:          Theme.foreground
                                    opacity:        0.55
                                    font.family:    Theme.fontFamily
                                    font.pointSize: 8
                                }
                                Text {
                                    anchors.right:          parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: {
                                        if (!multimediaMenu.hasPlayer || !multimediaMenu.mediaPlayer.lengthSupported) return ""
                                        var s = Math.floor(multimediaMenu.mediaPlayer.length)
                                        return Math.floor(s / 60) + ":"
                                             + (s % 60).toString().padStart(2, "0")
                                    }
                                    color:          Theme.foreground
                                    opacity:        0.55
                                    font.family:    Theme.fontFamily
                                    font.pointSize: 8
                                }
                            }
                        }
                    }

                    // ── Fila de 3 botones: [prev] [play/pause] [next] ─────────
                    Row {
                        id: mpButtonsRow
                        width:   parent.width - 24
                        height:  56
                        spacing: 8
                        anchors.horizontalCenter: parent.horizontalCenter

                        property color accent: multimediaMenu.hasCover ? MediaColors.accentColor : Theme.accent
                        property color inactiveColor:  Qt.rgba(accent.r, accent.g, accent.b, 0.14)
                        property color inactiveBorder: Qt.rgba(accent.r, accent.g, accent.b, 0.35)
                        Behavior on accent {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 300 } }

                        // ── Anterior ─────────────────────────────────────────
                        Rectangle {
                            id: mpPrevBtn
                            width:  (parent.width - parent.spacing * 2) / 3
                            height: parent.height
                            radius: 12

                            readonly property bool kbFocused:
                                multimediaMenu.inputFocused && multimediaMenu.keyIndex === 1
                            readonly property bool canGo:
                                multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.canGoPrevious

                            color: mpButtonsRow.inactiveColor
                            border.color: kbFocused ? mpButtonsRow.accent : mpButtonsRow.inactiveBorder
                            border.width: kbFocused ? 2 : 1.5
                            opacity: canGo ? 1.0 : 0.45
                            Behavior on color        {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 180 } }
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 130 } }

                            Image {
                                id: mpPrevIcon
                                anchors.centerIn: parent
                                source:     Theme.iconsPath + "skip-back.svg"
                                sourceSize: Qt.size(24, 24)
                                smooth:     true
                                visible:    false
                            }
                            MultiEffect {
                                source:            mpPrevIcon
                                anchors.fill:      mpPrevIcon
                                colorization:      1.0
                                colorizationColor: mpButtonsRow.accent
                                Behavior on colorizationColor {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 300 } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                hoverEnabled: true
                                enabled:      mpPrevBtn.canGo
                                onEntered:    multimediaMenu.keyIndex = 1
                                onClicked: {
                                    multimediaMenu.mediaPlayer.previous()
                                    multimediaMenu._gPosSnapshot  = 0
                                    multimediaMenu._gTimeSnapshot = Date.now() / 1000.0
                                    multimediaMenu.livePosition   = 0
                                    multimediaMenu.liveProgress   = 0
                                }
                            }
                        }

                        // ── Play / Pause ─────────────────────────────────────
                        Rectangle {
                            id: mpPlayPauseBtn
                            width:  (parent.width - parent.spacing * 2) / 3
                            height: parent.height
                            radius: 12

                            readonly property bool kbFocused:
                                multimediaMenu.inputFocused && multimediaMenu.keyIndex === 2
                            readonly property bool playing:
                                multimediaMenu.hasPlayer &&
                                multimediaMenu.mediaPlayer.playbackState === MprisPlaybackState.Playing

                            color: playing ? mpButtonsRow.accent : mpButtonsRow.inactiveColor
                            border.color: kbFocused
                                ? mpButtonsRow.accent
                                : (playing ? mpButtonsRow.accent : mpButtonsRow.inactiveBorder)
                            border.width: kbFocused ? 2 : 1.5
                            Behavior on color        {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 180 } }
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 130 } }

                            Image {
                                id: mpPlayIcon
                                anchors.centerIn: parent
                                source: mpPlayPauseBtn.playing
                                    ? Theme.iconsPath + "pause.svg"
                                    : Theme.iconsPath + "play.svg"
                                sourceSize: Qt.size(26, 26)
                                smooth:     true
                                visible:    false
                            }
                            MultiEffect {
                                source:            mpPlayIcon
                                anchors.fill:      mpPlayIcon
                                colorization:      1.0
                                colorizationColor: mpPlayPauseBtn.playing
                                    ? MediaColors.textOn(mpButtonsRow.accent)
                                    : mpButtonsRow.accent
                                Behavior on colorizationColor {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 300 } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                hoverEnabled: true
                                onEntered:    multimediaMenu.keyIndex = 2
                                onClicked: {
                                    if (multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.canTogglePlaying)
                                        multimediaMenu.mediaPlayer.togglePlaying()
                                }
                            }
                        }

                        // ── Siguiente ────────────────────────────────────────
                        Rectangle {
                            id: mpNextBtn
                            width:  (parent.width - parent.spacing * 2) / 3
                            height: parent.height
                            radius: 12

                            readonly property bool kbFocused:
                                multimediaMenu.inputFocused && multimediaMenu.keyIndex === 3
                            readonly property bool canGo:
                                multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.canGoNext

                            color: mpButtonsRow.inactiveColor
                            border.color: kbFocused ? mpButtonsRow.accent : mpButtonsRow.inactiveBorder
                            border.width: kbFocused ? 2 : 1.5
                            opacity: canGo ? 1.0 : 0.45
                            Behavior on color        {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 180 } }
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 130 } }

                            Image {
                                id: mpNextIcon
                                anchors.centerIn: parent
                                source:     Theme.iconsPath + "skip-forward.svg"
                                sourceSize: Qt.size(24, 24)
                                smooth:     true
                                visible:    false
                            }
                            MultiEffect {
                                source:            mpNextIcon
                                anchors.fill:      mpNextIcon
                                colorization:      1.0
                                colorizationColor: mpButtonsRow.accent
                                Behavior on colorizationColor {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 300 } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                hoverEnabled: true
                                enabled:      mpNextBtn.canGo
                                onEntered:    multimediaMenu.keyIndex = 3
                                onClicked: {
                                    multimediaMenu.mediaPlayer.next()
                                    multimediaMenu._gPosSnapshot  = 0
                                    multimediaMenu._gTimeSnapshot = Date.now() / 1000.0
                                    multimediaMenu.livePosition   = 0
                                    multimediaMenu.liveProgress   = 0
                                }
                            }
                        }
                    }

                    // ── Fila shuffle + repeat ─────────────────────────────────
                    Row {
                        id: mpSecondaryRow
                        width:   parent.width - 24
                        height:  56
                        spacing: 8
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: multimediaMenu.hasPlayer

                        property color accent: multimediaMenu.hasCover ? MediaColors.accentColor : Theme.accent
                        property color inactiveColor:  Qt.rgba(accent.r, accent.g, accent.b, 0.14)
                        property color inactiveBorder: Qt.rgba(accent.r, accent.g, accent.b, 0.35)
                        Behavior on accent {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 300 } }

                        // ── Shuffle ───────────────────────────────────────────
                        Rectangle {
                            id: shuffleBtn
                            width:  (parent.width - parent.spacing) / 2
                            height: parent.height
                            radius: 12

                            readonly property bool active:
                                multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.shuffle
                            // Nativo: marca real de Quickshell. Controla la opacidad visual.
                            readonly property bool nativeSupported:
                                multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.shuffleSupported
                            // Fallback: algunos players (Tidal) exponen Shuffle en DBus pero
                            // Quickshell no marca shuffleSupported=true. Confiar en canControl
                            // sólo para habilitar el click, no para la opacidad.
                            readonly property bool supported:
                                multimediaMenu.hasPlayer && (
                                    multimediaMenu.mediaPlayer.shuffleSupported ||
                                    multimediaMenu.mediaPlayer.canControl
                                )
                            readonly property bool kbFocused: multimediaMenu.inputFocused && multimediaMenu.keyIndex === 4

                            opacity: nativeSupported ? 1.0 : 0.45
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 180 } }

                            color: active ? mpSecondaryRow.accent : mpSecondaryRow.inactiveColor
                            border.color: kbFocused ? mpSecondaryRow.accent
                                : (active ? mpSecondaryRow.accent : mpSecondaryRow.inactiveBorder)
                            border.width: kbFocused ? 2 : 1.5
                            Behavior on color        {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 180 } }
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 130 } }

                            Image {
                                id: shuffleIcon
                                anchors.centerIn: parent
                                source:     Theme.iconsPath + "shuffle.svg"
                                sourceSize: Qt.size(24, 24)
                                smooth:     true
                                visible:    false
                            }
                            MultiEffect {
                                source:            shuffleIcon
                                anchors.fill:      shuffleIcon
                                colorization:      1.0
                                colorizationColor: shuffleBtn.active ? MediaColors.textOn(mpSecondaryRow.accent) : mpSecondaryRow.accent
                                Behavior on colorizationColor {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 180 } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled:      shuffleBtn.supported
                                cursorShape:  shuffleBtn.supported ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked:    multimediaMenu.toggleShuffle()
                            }
                        }

                        // ── Repeat ────────────────────────────────────────────
                        Rectangle {
                            id: repeatBtn
                            width:  (parent.width - parent.spacing) / 2
                            height: parent.height
                            radius: 12

                            readonly property bool active:
                                multimediaMenu.hasPlayer
                                && multimediaMenu.mediaPlayer.loopState !== MprisLoopState.None
                            readonly property bool isTrack:
                                multimediaMenu.hasPlayer
                                && multimediaMenu.mediaPlayer.loopState === MprisLoopState.Track
                            // Nativo: marca real de Quickshell. Controla la opacidad visual.
                            readonly property bool nativeSupported:
                                multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.loopSupported
                            // Fallback: algunos players (Tidal) exponen LoopStatus en DBus pero
                            // Quickshell no marca loopSupported=true. Confiar en canControl
                            // sólo para habilitar el click, no para la opacidad.
                            readonly property bool supported:
                                multimediaMenu.hasPlayer && (
                                    multimediaMenu.mediaPlayer.loopSupported ||
                                    multimediaMenu.mediaPlayer.canControl
                                )
                            readonly property bool kbFocused: multimediaMenu.inputFocused && multimediaMenu.keyIndex === 5

                            opacity: nativeSupported ? 1.0 : 0.45
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 180 } }

                            color: active ? mpSecondaryRow.accent : mpSecondaryRow.inactiveColor
                            border.color: kbFocused ? mpSecondaryRow.accent
                                : (active ? mpSecondaryRow.accent : mpSecondaryRow.inactiveBorder)
                            border.width: kbFocused ? 2 : 1.5
                            Behavior on color        {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 180 } }
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 130 } }

                            Image {
                                id: repeatIcon
                                anchors.centerIn: parent
                                source: repeatBtn.isTrack
                                        ? Theme.iconsPath + "repeat-one.svg"
                                        : Theme.iconsPath + "repeat.svg"
                                sourceSize: Qt.size(24, 24)
                                smooth:     true
                                visible:    false
                            }
                            MultiEffect {
                                source:            repeatIcon
                                anchors.fill:      repeatIcon
                                colorization:      1.0
                                colorizationColor: repeatBtn.active ? MediaColors.textOn(mpSecondaryRow.accent) : mpSecondaryRow.accent
                                Behavior on colorizationColor {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 180 } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled:      repeatBtn.supported
                                cursorShape:  repeatBtn.supported ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked:    multimediaMenu.cycleLoop()
                            }
                        }
                    }

                    Item { width: parent.width; height: 8 }
                }
            }

        // ── Header letras (último hijo del topFixed, scrollea con NADA) ──
        Item {
            width:   parent.width - 24
            anchors.horizontalCenter: parent.horizontalCenter
            visible: multimediaMenu.hasPlayer && LyricsService.state !== "idle"
            height:  visible ? lyricsHeaderText.implicitHeight + 12 : 0
            Behavior on height {
                enabled: Theme.animationsEnabled
                 NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Text {
                id: lyricsHeaderText
                width:  parent.width
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                text: {
                    var s = LyricsService.state
                    if (s === "disabled") return I18n.t("gameoverlay.lyrics.disabled", "Letras desactivadas")
                    if (s === "loading")  return I18n.t("gameoverlay.lyrics.loading", "Buscando letras…")
                    if (s === "notfound") return I18n.t("gameoverlay.lyrics.notfound", "Sin letras disponibles")
                    return I18n.t("gameoverlay.lyrics.header", "Letras")
                }
                color:          Theme.muted
                font.family:    Theme.fontFamily
                font.pointSize: 9
                font.weight:    Font.DemiBold
            }
        }
    }

    // ── Letras (único elemento scrolleable) ──────────────────────────────────
    Flickable {
        id: lyricsFlick
        anchors {
            top:    topFixed.bottom
            left:   parent.left
            right:  parent.right
            bottom: parent.bottom
            bottomMargin: sliderHint.visible ? 34 : 4
            leftMargin:  12
            rightMargin: 12
        }
        clip: true
        contentHeight: lyricsRepCol.implicitHeight
        boundsMovement: Flickable.StopAtBounds
        visible: multimediaMenu.hasPlayer && LyricsService.state === "ok"

        onMovementStarted: {
            multimediaMenu.autoScroll = false
            lyricsScrollAnim.stop()
        }

        Column {
            id: lyricsRepCol
            width:   lyricsFlick.width
            spacing: 6
            topPadding: 4
            bottomPadding: 16

            Repeater {
                id: lyricsRepeater
                model: LyricsService.state === "ok" ? LyricsService.lines : []

                delegate: Item {
                    id: lyricLineItem
                    required property int index
                    required property var modelData

                    readonly property bool isCurrent: index === multimediaMenu.currentLineIndex
                    readonly property bool isPast:    index < multimediaMenu.currentLineIndex
                    readonly property bool isNote:    !modelData || !modelData.text || modelData.text === "♪"

                    width: lyricsRepCol.width
                    height: isNote ? 28 : lyricText.implicitHeight

                    Text {
                        id: lyricText
                        visible: !isNote
                        width: parent.width
                        text: (modelData && modelData.text) ? modelData.text : ""
                        wrapMode: Text.WordWrap
                        font.family: Theme.fontFamily
                        font.pointSize: isCurrent ? 15 : 13
                        font.weight:    Font.Bold
                        color: isCurrent
                            ? (multimediaMenu.hasCover ? MediaColors.accentColor : Theme.accent)
                            : Theme.foreground
                        opacity: isCurrent ? 1.0 : (isPast ? 0.30 : 0.55)
                        Behavior on opacity         {
                            enabled: Theme.animationsEnabled
                             NumberAnimation { duration: 200 } }
                        Behavior on font.pointSize  {
                            enabled: Theme.animationsEnabled
                             NumberAnimation { duration: 150 } }
                        Behavior on color           {
                            enabled: Theme.animationsEnabled
                             ColorAnimation  { duration: 200 } }
                    }

                    Image {
                        id: noteIcon
                        visible: false
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        source: Theme.iconsPath + "music-note.svg"
                        sourceSize: Qt.size(20, 20)
                        smooth: true
                        scale: isCurrent ? 1.25 : 1.0
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                             NumberAnimation { duration: 150 } }
                    }

                    MultiEffect {
                        source: noteIcon
                        anchors.fill: noteIcon
                        visible: isNote
                        colorization: 1.0
                        colorizationColor: isCurrent
                            ? (multimediaMenu.hasCover ? MediaColors.accentColor : Theme.accent)
                            : Theme.foreground
                        opacity: isCurrent ? 1.0 : (isPast ? 0.30 : 0.55)
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled
                             NumberAnimation { duration: 200 } }
                        Behavior on colorizationColor {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 200 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        enabled: multimediaMenu.hasPlayer && multimediaMenu.mediaPlayer.lengthSupported
                        onClicked: {
                            var t = modelData.t
                            multimediaMenu.mediaPlayer.position = t
                            multimediaMenu._gPosSnapshot  = t
                            multimediaMenu._gTimeSnapshot = Date.now() / 1000.0
                            multimediaMenu.livePosition   = t
                            multimediaMenu.liveProgress   = t / multimediaMenu.mediaPlayer.length
                        }
                    }
                }
            }
        }
    }

    // ── Auto-scroll del Flickable de letras con física de resorte ─────────────
    SpringAnimation {
        id: lyricsScrollAnim
        target: lyricsFlick
        property: "contentY"
        spring: 6.0
        damping: 0.85
        mass: 1.0
        epsilon: 0.25
    }

    function scrollToCurrentLine() {
        if (currentLineIndex < 0) return
        if (LyricsService.state !== "ok") return
        var item = lyricsRepeater.itemAt(multimediaMenu.currentLineIndex)
        if (!item) return
        var pos = item.mapToItem(lyricsRepCol, 0, 0)
        var target = pos.y - lyricsFlick.height * 0.4
        var maxY = Math.max(0, lyricsFlick.contentHeight - lyricsFlick.height)
        target = Math.max(0, Math.min(maxY, target))

        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            lyricsScrollAnim.stop()
            lyricsFlick.contentY = target
            return
        }

        lyricsScrollAnim.stop()
        lyricsScrollAnim.from = lyricsFlick.contentY
        lyricsScrollAnim.to = target
        lyricsScrollAnim.start()
    }

    onCurrentLineIndexChanged: {
        if (autoScroll) {
            Qt.callLater(scrollToCurrentLine)
        }
    }

    // ── Botón de resincronización de scroll ──────────────────────────────────
    Rectangle {
        id: syncScrollBtn
        width: 42
        height: 42
        radius: 12

        readonly property bool shouldBeVisible: !multimediaMenu.autoScroll && multimediaMenu.hasPlayer && LyricsService.state === "ok"
        visible: opacity > 0
        opacity: shouldBeVisible ? 1.0 : 0.0
        scale: shouldBeVisible ? ((kbFocused || syncMouseArea.containsMouse) ? 1.12 : 1.0) : 0.8

        anchors {
            right: lyricsFlick.right
            bottom: lyricsFlick.bottom
            rightMargin: 12
            bottomMargin: 12
        }

        readonly property bool kbFocused: multimediaMenu.inputFocused && multimediaMenu.keyIndex === 6
        readonly property color accent: multimediaMenu.hasCover ? MediaColors.accentColor : Theme.accent

        color: accent
        border.color: kbFocused ? Theme.foreground : accent
        border.width: kbFocused ? 2 : 1.5

        Behavior on opacity {
            enabled: Theme.animationsEnabled
             NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale {
            enabled: Theme.animationsEnabled
             NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
        Behavior on color {
            enabled: Theme.animationsEnabled
             ColorAnimation { duration: 150 } }
        Behavior on border.color {
            enabled: Theme.animationsEnabled
             ColorAnimation { duration: 150 } }

        Image {
            id: syncScrollIcon
            anchors.centerIn: parent
            source: Theme.iconsPath + "shuffle.svg"
            sourceSize: Qt.size(20, 20)
            smooth: true
            visible: false
        }

        MultiEffect {
            source: syncScrollIcon
            anchors.fill: syncScrollIcon
            colorization: 1.0
            colorizationColor: MediaColors.textOn(syncScrollBtn.accent)
            Behavior on colorizationColor {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 150 } }
        }

        MouseArea {
            id: syncMouseArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: {
                multimediaMenu.autoScroll = true
                multimediaMenu.scrollToCurrentLine()
            }
        }

        onVisibleChanged: {
            if (!visible && kbFocused) {
                multimediaMenu.keyIndex = 0
            }
        }
    }

    // ── Hint: ↵ para modo slider (solo cuando slider de progreso está enfocado) ─
    Rectangle {
        id: sliderHint
        visible: multimediaMenu.inputFocused
            && !multimediaMenu.sliderActive
            && multimediaMenu.keyIndex === 0
            && multimediaMenu.hasPlayer
        anchors {
            bottom:           parent.bottom
            horizontalCenter: parent.horizontalCenter
            bottomMargin:     8
        }
        width:  parent.width - 24
        height: 24
        radius: 6
        color:  Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)

        Text {
            anchors.centerIn: parent
            text:           I18n.t("gameoverlay.common.adjust_hint", "↵ ajustar con ←→")
            color:          Theme.muted
            font.family:    Theme.fontFamily
            font.pointSize: 9
        }
    }
}
