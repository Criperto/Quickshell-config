// ─────────────────────────────────────────────────────────────────────────────
// MediaPlayerPopup.qml  —  Popup del reproductor (estilo Android horizontal)
// Layout: ColumnLayout vertical — header (app icon + name), título+play/pause,
//         artista, barra de progreso, controles (skip / shuffle / repeat).
// Tamaño: 360×170 px.
// ─────────────────────────────────────────────────────────────────────────────

import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import ".."

Scope {
    id: root

    // ── MPRIS OVERRIDES (config file) ────────────────────────────────────────
    // Lee ~/.config/quickshell/config/mpris-overrides.conf
    // Formato: player_name = app_id
    // Ejemplo:  firefox = app.zen_browser.zen
    property var _mprisOverrides: ({})

    FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/config/mpris-overrides.conf"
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
            root._mprisOverrides = map
        }
        onFileChanged: reload()
    }

    // ── SELECCIÓN DE REPRODUCTOR ──────────────────────────────────────────────
    property MprisPlayer _overridePlayer: null
    readonly property MprisPlayer player: _overridePlayer !== null
        ? _overridePlayer
        : MediaPrefs.pick(Mpris.players.values)
    property bool selectorOpen: false

    property bool hasPlayer: player !== null
    property bool hasCover:  hasPlayer && (player.trackArtUrl || "") !== ""

    // URL de portada estable: solo se actualiza cuando la URL nueva es
    // no-vacía Y distinta a la actual, para evitar recargas innecesarias.
    property string stableArtUrl: ""
    onPlayerChanged: {
        Qt.callLater(function() { var u = hasPlayer ? (player.trackArtUrl||"") : ""; if (u && u !== stableArtUrl) stableArtUrl = u })
        _gPosSnapshot  = hasPlayer ? (player.position || 0) : 0
        _gTimeSnapshot = Date.now() / 1000.0
        _gBlockUntil   = 0
    }
    Connections {
        target:  root.player
        enabled: root.hasPlayer
        function onTrackArtUrlChanged() { var u = root.player.trackArtUrl || ""; if (u && u !== root.stableArtUrl) root.stableArtUrl = u }
    }

    // ── Snapshot global de posición ───────────────────────────────────────────
    property real _gPosSnapshot:  0
    property real _gTimeSnapshot: 0
    property real _gBlockUntil:   0

    Connections {
        target: AppletManager
        function onCurrentChanged() {
            if (!AppletManager.isOpen("mediaplayer")) {
                root._overridePlayer = null
                root.selectorOpen    = false
            } else if (root.hasPlayer) {
                root._gPosSnapshot  = root.player.position || 0
                root._gTimeSnapshot = Date.now() / 1000.0
                root._gBlockUntil   = 0
            }
        }
    }

    Connections {
        target: Mpris.players
        function onValuesChanged() {
            if (root._overridePlayer !== null
                    && Mpris.players.values.indexOf(root._overridePlayer) === -1)
                root._overridePlayer = null
        }
    }

    // Resuelve qué string pasarle a AppIcon dado un MprisPlayer.
    //
    // Forks (Zen Browser, Librewolf...) se registran igual que su padre en MPRIS
    // — no hay forma de distinguirlos automáticamente. Por eso existe el archivo
    // de overrides: ~/.config/quickshell/config/mpris-overrides.conf
    //
    // Prioridad:
    //   1. override manual (dbusCandidate → app_id del .conf)
    //   2. dbusCandidate distinto de desktopEntry y que AppService reconoce
    //   3. desktopEntry si AppService lo reconoce
    //   4. identity si AppService lo reconoce
    //   5. fallback para que AppIcon intente sus variantes
    function _mprisAppClass(player) {
        if (!player) return ""
        var de   = (player.desktopEntry || "").trim()
        var dbus = (player.dbusName     || "").trim()
        var id   = (player.identity     || "").trim()

        // Extraer player name (ej: "firefox" de "org.mpris.MediaPlayer2.firefox.instance_1_44")
        var dbusCandidate = ""
        var mprisPrefix = "org.mpris.MediaPlayer2."
        if (dbus.startsWith(mprisPrefix)) {
            dbusCandidate = dbus.slice(mprisPrefix.length)
                               .replace(/\.(instance[_\w]*|\d+)$/i, "")
        }

        // 1. Override manual: busca por dbusCandidate, desktopEntry e identity
        var overrideKeys = [
            dbusCandidate.toLowerCase(),
            de.toLowerCase(),
            id.toLowerCase()
        ]
        for (var oi = 0; oi < overrideKeys.length; oi++) {
            var ok = overrideKeys[oi]
            if (ok && root._mprisOverrides[ok])
                return root._mprisOverrides[ok]
        }

        // 2. dbusCandidate si difiere de desktopEntry y AppService lo reconoce
        if (dbusCandidate && dbusCandidate !== de && AppService.appByWindowClass(dbusCandidate))
            return dbusCandidate

        // 3. desktopEntry estándar
        if (de && AppService.appByWindowClass(de)) return de

        // 4. identity
        if (id && AppService.appByWindowClass(id)) return id

        // 5. Fallback
        return dbusCandidate || de || id
    }

    Connections {
        id:      globalPlayerConn
        target:  root.player
        enabled: root.hasPlayer

        function onPositionChanged() {
            var now = Date.now() / 1000.0
            if (now < root._gBlockUntil) return
            root._gPosSnapshot  = root.player.position
            root._gTimeSnapshot = now
        }
        function onPlaybackStateChanged() {
            var now = Date.now() / 1000.0
            if (now >= root._gBlockUntil) {
                root._gPosSnapshot  = root.player.position
                root._gTimeSnapshot = now
            }
        }
        function onTrackTitleChanged() {
            var now = Date.now() / 1000.0
            root._gPosSnapshot  = 0
            root._gTimeSnapshot = now
            root._gBlockUntil   = now + 0.60
        }
        function onTrackArtUrlChanged() {
            var now = Date.now() / 1000.0
            if (now >= root._gBlockUntil) {
                root._gPosSnapshot  = 0
                root._gTimeSnapshot = now
                root._gBlockUntil   = now + 0.3
            }
        }
    }


    // ─────────────────────────────────────────────────────────────────────────
    LazyLoader {
        active: AppletManager.current === "mediaplayer" || AppletManager.previous === "mediaplayer"

        PanelWindow {
            id: mpWindow

            screen: AppletManager.anchorScreen ?? Quickshell.screens[0]

            WlrLayershell.namespace:     "mediaplayer_applet"
            WlrLayershell.layer:         WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top:    true
            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            exclusiveZone:  0
            color:          "transparent"

            readonly property real _sideMargin: 8
            function clampX(rawX, w) {
                return Math.max(_sideMargin,
                       Math.min(width - w - _sideMargin, rawX))
            }

            readonly property real effectiveAnchorX:
                AppletManager.current === "mediaplayer"
                    ? AppletManager.anchorX
                    : AppletManager.prevAnchorX

            // ── Safety timer: evita cierre inmediato al abrir ──────────────────────────
            Timer {
                id: _proximityGuard
                interval: 300
                running: false
                repeat: false
            }
            // Reiniciar el guard cada vez que el applet se abre
            Connections {
                target: AppletManager
                function onCurrentChanged() {
                    if (AppletManager.current === "mediaplayer") _proximityGuard.restart()
                }
            }

            // ── Dismiss por proximidad ─────────────────────────────────────────────────
            MouseArea {
                anchors.fill: parent
                z: 0
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                // Margen = 10% de la dimensión menor de la pantalla, mínimo 80px
                readonly property real _marg: Math.max(80, Math.min(parent.width, parent.height) * 0.10)

                function _checkProx(mx, my) {
                    if (_proximityGuard.running) return
                    if (morphBg.width <= 0 || morphBg.height <= 0) return

                    var minX = morphBg.x - _marg
                    var maxX = morphBg.x + morphBg.width  + _marg
                    var minY = morphBg.y - _marg
                    var maxY = morphBg.y + morphBg.height + _marg

                    // Corredor seguro hacia el MainPanel (barra superior o inferior)
                    if (AppletManager.barAtBottom) maxY = parent.height
                    else                           minY = 0

                    var inZone = mx >= minX && mx <= maxX && my >= minY && my <= maxY
                    if (!inZone) AppletManager.close()
                }

                onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
                onClicked: AppletManager.close()
            }

            // ── FONDO MORFABLE ────────────────────────────────────────────────
            ClippingRectangle {
                id: morphBg

                anchors.top:          AppletManager.barAtBottom ? undefined : parent.top
                anchors.bottom:       AppletManager.barAtBottom ? parent.bottom : undefined
                anchors.topMargin:    AppletManager.barAtBottom ? 0 : (mpWindow.margins.top + AppletManager.barTopOffset + 5)
                anchors.bottomMargin: AppletManager.barAtBottom ? (mpWindow.margins.bottom + AppletManager.barBottomOffset + 5) : 0

                property bool skipAnim: true
                property bool _rebound: false

                readonly property real targetX: {
                    var w = mediaCard.width
                    var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                    return AppletManager.calcX(mpWindow.effectiveAnchorX, w, screenW, mpWindow._sideMargin)
                }
                x: targetX
                Behavior on x      { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on width  { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                radius: 16

                color: root.hasCover
                    ? "transparent"
                    : BarStyleConfig.appletBgColor

                // ── Portada como fondo ────────────────────────────────────────
                Image {
                    id: bgCoverImg
                    anchors.fill: parent
                    visible:      root.hasCover
                    source:       root.stableArtUrl
                    fillMode:     Image.PreserveAspectCrop
                    asynchronous: true
                    cache:        true
                }

                // Dim overlay: baja brillo cuando texto adaptativo cae en negro (portada clara)
                Rectangle {
                    anchors.fill: parent
                    color: "#000000"
                    visible: root.hasCover
                    opacity: (MediaColors.adaptiveOnAccent.r
                            + MediaColors.adaptiveOnAccent.g
                            + MediaColors.adaptiveOnAccent.b) < 1.5 ? 0.35 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }

                // Viñeta: oscurece bordes, centro transparente
                Item {
                    anchors.fill: parent
                    visible: root.hasCover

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

                function rebindWhenReady() {
                    if (_rebound || parent.width <= 0) return
                    _rebound = true
                    var hasPrev = AppletManager.prevAnchorX > 0
                                && AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (hasPrev) {
                        skipAnim = false
                        width  = Qt.binding(function() { return mediaCard.width  })
                        height = Qt.binding(function() { return mediaCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX  })
                    } else {
                        width  = Qt.binding(function() { return mediaCard.width  })
                        height = Qt.binding(function() { return mediaCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX  })
                        skipAnim = false
                    }
                }

                Component.onCompleted: {
                    width  = AppletManager.prevCardWidth  > 0 ? AppletManager.prevCardWidth  : mediaCard.width
                    height = AppletManager.prevCardHeight > 0 ? AppletManager.prevCardHeight : mediaCard.height
                    var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (AppletManager.prevAnchorX > 0 && sameScreen) {
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = AppletManager.calcX(AppletManager.prevAnchorX, width, screenW, mpWindow._sideMargin)
                    } else {
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = parent.width > 0 ? targetX : AppletManager.calcX(AppletManager.anchorX, width, screenW, 8)
                    }
                    rebindWhenReady()
                }

                Connections {
                    target: morphBg.parent
                    function onWidthChanged() { morphBg.rebindWhenReady() }
                }

            // ── Tarjeta principal (hijo de morphBg, clippeada por él) ──────
            ClippingRectangle {
                id: mediaCard


                width:  360
                height: 170
                radius: 16
                color:  "transparent"

                Component.onCompleted: {
                    AppletManager.cardWidth  = width
                    AppletManager.cardHeight = height
                }
                onWidthChanged:  AppletManager.cardWidth  = width
                onHeightChanged: AppletManager.cardHeight = height

                // ── Color adaptivo: WCAG luminance (ver MediaColors.qml) ──────
                readonly property color adaptiveText: root.hasCover
                    ? MediaColors.adaptiveOnAccent
                    : MediaColors.textOn(Theme.surface)

                MouseArea { anchors.fill: parent; onClicked: {} }


                // ── LAYOUT VERTICAL ───────────────────────────────────────────
                ColumnLayout {
                    anchors.fill:    parent
                    anchors.margins: 10
                    spacing:         4

                    // ── Header: icono app + nombre app ────────────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Icono de la app — usa AppIcon (resuelve via cache TSV
                        // del launcher + cadena GTK theme como fallback).
                        AppIcon {
                            width: 42; height: 42
                            // Acceder explícitamente a las 3 props para que QML
                            // las trackee y recalcule si cambian durante la sesión.
                            appClass: {
                                if (!root.hasPlayer) return ""
                                var _ = root.player.desktopEntry
                                var __ = root.player.dbusName
                                var ___ = root.player.identity
                                return root._mprisAppClass(root.player)
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Placeholder: reserva espacio en layout; el chip visual
                        // vive en chipOverlay (nivel mpWindow) para escapar el clipping.
                        Item {
                            id: appNameChipAnchor
                            height: 26
                            implicitWidth: chipOverlay._chipWAnim
                        }
                    }

                    // ── Fila: título + play/pause ─────────────────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Título con marquee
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
                                running: popupTitleClip.overflows && AppletManager.isOpen("mediaplayer")
                                loops:   Animation.Infinite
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
                                text: root.hasPlayer ? (root.player.trackTitle || I18n.t("common.states.untitled")) : ""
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

                        // ── PLAY / PAUSE — cuadrado radius 7 ─────────────────
                        ClippingRectangle {
                            id: playPauseBtn
                            width: 38; height: 38; radius: 7
                            Layout.alignment: Qt.AlignVCenter
                            color: root.hasCover
                                   ? MediaColors.accentColor
                                   : Qt.hsva(Theme.accent.hsvHue,
                                             Theme.accent.hsvSaturation,
                                             Theme.accent.hsvValue, 0.85)
                            Behavior on color { ColorAnimation { duration: 300 } }

                            readonly property color iconColor: MediaColors.textOn(color)

                            Image {
                                anchors.centerIn: parent
                                source: (root.player &&
                                         root.player.playbackState === MprisPlaybackState.Playing)
                                        ? Theme.iconsPath + "pause.svg"
                                        : Theme.iconsPath + "play.svg"
                                width:      18; height: 18
                                sourceSize: Qt.size(36, 36)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1
                                    colorizationColor: playPauseBtn.iconColor
                                    Behavior on colorizationColor { ColorAnimation { duration: 200 } }
                                }
                            }
                            MouseArea {
                                anchors.fill:    parent
                                acceptedButtons: Qt.NoButton
                                cursorShape:     Qt.PointingHandCursor
                            }
                            TapHandler {
                                onTapped: if (root.player && root.player.canTogglePlaying)
                                              root.player.togglePlaying()
                            }
                        }
                    }

                    // ── ARTISTA ───────────────────────────────────────────────
                    Text {
                        Layout.fillWidth: true
                        Layout.topMargin: -6
                        text:    root.hasPlayer ? (root.player.trackArtist || "") : ""
                        color:   Theme.text
                        opacity: 0.60
                        font     { pixelSize: 12; family: Theme.fontFamilyRounded }
                        elide:   Text.ElideRight
                    }

                    Item { Layout.fillHeight: true }

                    // ── BARRA + BOTONES ───────────────────────────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        // ── ANTERIOR ──────────────────────────────────────────
                        Item {
                            width: 28; height: 28
                            Layout.alignment: Qt.AlignVCenter
                            Image {
                                anchors.centerIn: parent
                                source:     Theme.iconsPath + "skip-back.svg"
                                width:      16; height: 16
                                sourceSize: Qt.size(32, 32)
                                layer.enabled: true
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
                                onTapped: if (root.player && root.player.canGoPrevious) {
                                    root.player.previous()
                                    popupProgressBar.livePosition = 0
                                    popupProgressBar.progress     = 0
                                }
                            }
                        }

                        // ── BARRA DE PROGRESO ─────────────────────────────────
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
                                    if (!root.player || root.player.length <= 0) {
                                        _posSnapshot = 0; _timeSnapshot = 0; return
                                    }
                                    if (root._gTimeSnapshot > 0) {
                                        _posSnapshot  = root._gPosSnapshot
                                        _timeSnapshot = root._gTimeSnapshot
                                    } else {
                                        _posSnapshot  = root.player.position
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
                                    if (!root.player || root.player.length <= 0) {
                                        livePosition = 0; progress = 0; return
                                    }
                                    var pos
                                    if (root.player.playbackState === MprisPlaybackState.Playing) {
                                        var elapsed = (Date.now() / 1000.0) - _timeSnapshot
                                        pos = Math.max(0, Math.min(root.player.length,
                                                       _posSnapshot + elapsed))
                                    } else {
                                        pos = _posSnapshot
                                    }
                                    livePosition = pos
                                    progress     = pos / root.player.length
                                }

                                Timer {
                                    id: progressTimer
                                    running:  root.hasPlayer && AppletManager.isOpen("mediaplayer")
                                    interval: 500
                                    repeat:   true
                                    onTriggered: popupProgressBar.tick()
                                    onRunningChanged: if (running) Qt.callLater(function() {
                                        popupProgressBar.takeSnapshot()
                                        popupProgressBar.tick()
                                    })
                                }

                                Connections {
                                    target:  root.player
                                    enabled: root.hasPlayer
                                    function onPositionChanged()      { popupProgressBar.takeSnapshot(); popupProgressBar.tick() }
                                    function onPlaybackStateChanged() { popupProgressBar.takeSnapshot(); popupProgressBar.tick() }
                                    function onLengthChanged()        { popupProgressBar.takeSnapshot(); popupProgressBar.tick() }
                                    function onTrackTitleChanged()    { popupProgressBar.hardReset() }
                                    function onTrackArtUrlChanged()   { popupProgressBar.hardReset() }
                                }

                                Connections {
                                    target:  root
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
                                    target:  AppletManager
                                    function onCurrentChanged() {
                                        if (AppletManager.isOpen("mediaplayer"))
                                            Qt.callLater(function() { popupProgressBar.takeSnapshot(); popupProgressBar.tick() })
                                    }
                                }

                                // Pista de fondo — solo desde el final de la onda al thumb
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

                                // Porción reproducida — onda animada cuando hay play
                                WaveProgressBar {
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 14
                                    width:  Math.max(0,
                                        (popupScrubDrag.active
                                            ? popupProgressBar.dragProgress
                                            : popupProgressBar.progress
                                        ) * popupProgressBar.width - 4)
                                    color: root.hasCover
                                           ? MediaColors.accentColor
                                           : Theme.accent
                                    playing: root.player
                                        && root.player.playbackState === MprisPlaybackState.Playing
                                    dragging: popupScrubDrag.active
                                    strokeWidth: 6
                                    amplitudeMax: 2
                                    Behavior on color { ColorAnimation { duration: 300 } }
                                }

                                // Pildora vertical (scrubber)
                                ClippingRectangle {
                                    id: popupScrubDot
                                    width: 4; height: 14; radius: 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: popupScrubDrag.active
                                       ? (popupProgressBar.dragProgress * popupProgressBar.width - 2)
                                       : (popupProgressBar.progress    * popupProgressBar.width - 2)
                                    color: root.hasCover
                                           ? MediaColors.accentColor
                                           : Theme.accent
                                    visible: popupProgressBar.progress > 0
                                    scale: popupScrubDrag.active ? 1.3 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 120 } }
                                    Behavior on color { ColorAnimation { duration: 300 } }

                                    DragHandler {
                                        id: popupScrubDrag
                                        target:        null
                                        xAxis.enabled: true
                                        yAxis.enabled: false
                                        onActiveChanged: {
                                            if (active) {
                                                popupProgressBar.dragProgress = popupProgressBar.progress
                                            } else if (root.player && root.player.lengthSupported) {
                                                root.player.position =
                                                    popupProgressBar.dragProgress * root.player.length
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

                                // Click en la barra para hacer seek
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: (mouse) => {
                                        if (root.player && root.player.lengthSupported) {
                                            root.player.position =
                                                (mouse.x / popupProgressBar.width) * root.player.length
                                        }
                                    }
                                }
                            }

                            // ── TIEMPOS ────────────────────────────────────────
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
                                        if (!root.player || root.player.length <= 0) return ""
                                        var s = Math.floor(root.player.length)
                                        return Math.floor(s / 60) + ":"
                                             + (s % 60).toString().padStart(2, "0")
                                    }
                                    color:   Theme.text; opacity: 0.605
                                    font     { pixelSize: 10; family: Theme.fontFamilyRounded }
                                }
                            }
                        }

                        // ── SIGUIENTE ─────────────────────────────────────────
                        Item {
                            width: 28; height: 28
                            Layout.alignment: Qt.AlignVCenter
                            Image {
                                anchors.centerIn: parent
                                source:     Theme.iconsPath + "skip-forward.svg"
                                width:      16; height: 16
                                sourceSize: Qt.size(32, 32)
                                layer.enabled: true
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
                                onTapped: if (root.player && root.player.canGoNext) {
                                    root.player.next()
                                    popupProgressBar.livePosition = 0
                                    popupProgressBar.progress     = 0
                                }
                            }
                        }

                        // ── SHUFFLE ───────────────────────────────────────────
                        Item {
                            id: shuffleBtn
                            width: 24; height: 28
                            Layout.alignment: Qt.AlignVCenter
                            visible: root.hasPlayer && root.player.shuffleSupported

                            readonly property bool active: root.hasPlayer && root.player.shuffle
                            readonly property color activeColor: root.hasCover
                                ? MediaColors.accentColor : Theme.accent
                            readonly property color mutedColor: Qt.hsva(
                                Theme.text.hsvHue, Theme.text.hsvSaturation,
                                Theme.text.hsvValue, 0.60)

                            Image {
                                anchors.centerIn: parent
                                source:     Theme.iconsPath + "shuffle.svg"
                                width:      16; height: 16
                                sourceSize: Qt.size(32, 32)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1
                                    colorizationColor: shuffleBtn.active
                                        ? shuffleBtn.activeColor : shuffleBtn.mutedColor
                                    Behavior on colorizationColor { ColorAnimation { duration: 200 } }
                                }
                            }
                            MouseArea {
                                anchors.fill:    parent
                                acceptedButtons: Qt.NoButton
                                cursorShape:     Qt.PointingHandCursor
                            }
                            TapHandler {
                                onTapped: if (root.player && root.player.shuffleSupported)
                                              root.player.shuffle = !root.player.shuffle
                            }
                        }

                        // ── REPEAT ────────────────────────────────────────────
                        Item {
                            id: repeatBtn
                            width: 24; height: 28
                            Layout.alignment: Qt.AlignVCenter
                            visible: root.hasPlayer && root.player.loopSupported

                            readonly property bool active: root.hasPlayer &&
                                root.player.loopState !== MprisLoopState.None
                            readonly property bool isTrack: root.hasPlayer &&
                                root.player.loopState === MprisLoopState.Track
                            readonly property color activeColor: root.hasCover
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
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1
                                    colorizationColor: repeatBtn.active
                                        ? repeatBtn.activeColor : repeatBtn.mutedColor
                                    Behavior on colorizationColor { ColorAnimation { duration: 200 } }
                                }
                            }
                            MouseArea {
                                anchors.fill:    parent
                                acceptedButtons: Qt.NoButton
                                cursorShape:     Qt.PointingHandCursor
                            }
                            TapHandler {
                                onTapped: {
                                    if (!root.player || !root.player.loopSupported) return
                                    if (root.player.loopState === MprisLoopState.None)
                                        root.player.loopState = MprisLoopState.Playlist
                                    else if (root.player.loopState === MprisLoopState.Playlist)
                                        root.player.loopState = MprisLoopState.Track
                                    else
                                        root.player.loopState = MprisLoopState.None
                                }
                            }
                        }
                    }
                }

            }

            } // morphBg

            // ── Chip overlay: el fondo del nombre de app se expande hacia abajo ──
            // Vive al nivel de mpWindow para escapar el ClippingRectangle de morphBg/mediaCard.
            Item {
                id: chipOverlay
                z: 10

                readonly property bool showChevron: Mpris.players.values.length > 1
                readonly property color chipColor: root.hasCover
                    ? MediaColors.accentColor
                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation,
                              Theme.accent.hsvValue, 0.85)
                readonly property color textColor: MediaColors.textOn(chipColor)
                readonly property int chipH: 26
                readonly property int rowH: 28
                readonly property int listRows: Math.min(Mpris.players.values.length, 4)
                readonly property int listH: listRows * rowH + (listRows + 1) * 4

                // Mide nombres de players (hidden) pa ajustar ancho cuando se abre.
                Repeater {
                    id: nameMeasurer
                    model: Mpris.players.values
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

                // Max disponible: card(360) - margins(20) - appIcon(42) - spacing(8) = 290
                readonly property int chipWMax: mediaCard.width - 70
                readonly property int chipWClosed: Math.min(
                    chipText.implicitWidth + 20 + (showChevron ? 18 : 0), chipWMax)
                readonly property int chipWOpen: Math.min(
                    Math.max(chipWClosed, listMaxW + 24), chipWMax)
                readonly property int chipW: root.selectorOpen ? chipWOpen : chipWClosed

                // _chipWAnim anima chipW de forma que x y width se mueven juntos
                // → borde derecho queda fijo en morphBg.x + 350 durante toda la animación.
                property real _chipWAnim: chipWClosed
                onChipWChanged: _chipWAnim = chipW
                Behavior on _chipWAnim { NumberAnimation { duration: 220; easing.type: Easing.InOutQuad } }

                x: morphBg.x + (mediaCard.width - 10) - _chipWAnim
                y: morphBg.y + 18
                width:  _chipWAnim
                height: chipH + (root.selectorOpen ? listH : 0)
                clip:   true
                Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.InOutQuad } }

                // Absorbe todos los clicks — evita que pasen al playPauseBtn de abajo.
                MouseArea { anchors.fill: parent }

                // Fondo del chip
                Rectangle {
                    anchors.fill: parent; radius: 8
                    color: chipOverlay.chipColor
                    Behavior on color { ColorAnimation { duration: 300 } }
                }

                // ── Header del chip (primera fila: texto + chevron) ───────────
                Item {
                    width: parent.width; height: chipOverlay.chipH

                    Row {
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            id: chipText
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.hasPlayer ? (root.player.identity || "") : ""
                            color: chipOverlay.textColor
                            opacity: 0.85
                            font { pixelSize: 11; family: Theme.fontFamilyRounded }
                            elide: Text.ElideRight
                            width: implicitWidth
                            Behavior on color { ColorAnimation { duration: 200 } }
                        }

                        Image {
                            visible: chipOverlay.showChevron
                            anchors.verticalCenter: parent.verticalCenter
                            source: Theme.iconsPath + "chevron-down.svg"
                            width: 12; height: 12; sourceSize: Qt.size(24, 24)
                            rotation: root.selectorOpen ? 180 : 0
                            Behavior on rotation {
                                NumberAnimation { duration: 220; easing.type: Easing.InOutQuad }
                            }
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: chipOverlay.textColor
                            }
                        }
                    }

                    TapHandler {
                        enabled: chipOverlay.showChevron
                        onTapped: root.selectorOpen = !root.selectorOpen
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: chipOverlay.showChevron
                        acceptedButtons: Qt.NoButton
                        cursorShape: Qt.PointingHandCursor
                    }
                }

                // Separador
                Rectangle {
                    y: chipOverlay.chipH
                    width: parent.width - 16; height: 1
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: Qt.rgba(1, 1, 1, 0.18)
                    opacity: root.selectorOpen ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }

                // ── Lista de players ─────────────────────────────────────────
                Column {
                    x: 4; y: chipOverlay.chipH + 4
                    width: parent.width - 8
                    spacing: 4

                    Repeater {
                        model: Mpris.players.values
                        delegate: Rectangle {
                            required property var modelData
                            width: parent.width
                            height: chipOverlay.rowH
                            radius: 6
                            readonly property bool isCurrent: modelData === root.player
                            color: isCurrent ? Qt.rgba(1, 1, 1, 0.22) : "transparent"
                            Behavior on color { ColorAnimation { duration: 150 } }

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
                                    root._overridePlayer = modelData
                                    root.selectorOpen = false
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
