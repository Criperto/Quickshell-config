import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
// import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: audioMenu

    // ── Metadata para auto-descubrimiento ────────────────────────────────────
    readonly property string menuIcon:  "audio-volume-high"
    readonly property string menuLabel: "audio"

    // ── Foco teclado (el padre lo sobreescribe vía Qt.binding) ───────────────
    property bool inputFocused: true

    // ── Índice de navegación ─────────────────────────────────────────────────
    // 0  = selector de sink
    // 1  = slider volumen sink (PipeWire)
    // 2  = mute sink
    // 3  = selector de mic
    // 4  = slider volumen mic  (PipeWire)
    // 5  = mute mic
    // 6  = sliders de apps  (appKeyIdx indica cuál app está enfocada)
    // 7  = slider progreso multimedia  (DESACTIVADO — pendiente submenu propio)
    // 8  = botón anterior              (DESACTIVADO — pendiente submenu propio)
    // 9  = botón play/pause            (DESACTIVADO — pendiente submenu propio)
    // 10 = botón siguiente             (DESACTIVADO — pendiente submenu propio)
    property int  keyIndex:     0
    property int  appKeyIdx:    0    // índice del app enfocada cuando keyIndex === 6
    property bool sliderActive: false   // true → ←/→ mueven el slider enfocado

    // ── Dropdowns de dispositivos ────────────────────────────────────────────
    property bool sinkMenuOpen:   false
    property int  sinkMenuCursor: 0
    property bool micMenuOpen:    false
    property int  micMenuCursor:  0

    // ── Config desde audio.conf (proceso separado — sin acceso al singleton) ─
    property real scrollStep:           5
    property real maxAppBoost:          1.0
    property bool showAppSliders:       true
    property bool unmuteOnVolumeChange: true

    FileView {
        id: audioConfFile
        path: Quickshell.shellDir.toString().replace("file://", "") + "/config/audio.conf"
        preload: true
        watchChanges: true
        printErrors: true
        blockLoading: true

        function parseConf() {
            var lines = text().split("\n")
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim()
                if (line.startsWith(";") || line.startsWith("#") || line === "") continue
                var eq = line.indexOf("=")
                if (eq < 0) continue
                var k = line.substring(0, eq).trim()
                var v = line.substring(eq + 1).trim()
                if (k === "scrollStep")           { var n = parseInt(v);   if (!isNaN(n)) audioMenu.scrollStep  = n }
                if (k === "maxAppBoost")          { var f = parseFloat(v); if (!isNaN(f)) audioMenu.maxAppBoost = f }
                if (k === "showAppSliders")       audioMenu.showAppSliders       = (v === "true")
                if (k === "unmuteOnVolumeChange") audioMenu.unmuteOnVolumeChange = (v === "true")
            }
            console.log("[AudioMenu] audio.conf cargado: scrollStep=" + audioMenu.scrollStep
                + " maxAppBoost=" + audioMenu.maxAppBoost
                + " showAppSliders=" + audioMenu.showAppSliders
                + " unmuteOnVolumeChange=" + audioMenu.unmuteOnVolumeChange)
        }

        onLoaded: parseConf()
        onFileChanged: { reload(); parseConf() }
    }

    // ── Listas de dispositivos (reactivas a cambios en el grafo PipeWire) ────
    readonly property var sinkList: Pipewire.nodes.values.filter(
        n => n.properties && n.properties["media.class"] === "Audio/Sink")
    readonly property var micList:  Pipewire.nodes.values.filter(
        n => n.properties && n.properties["media.class"] === "Audio/Source")

    // ── Nivel capture ALSA (0.0–1.0) ────────────────────────────────────────
    property real amixerCapture: 0.0

    // Bloque MPRIS removido — la lógica de reproductor vive ahora en
    // MultimediaMenu.qml (submenu propio dedicado a música).

    // ── Mantener vivos los nodos PipeWire ────────────────────────────────────
    PwObjectTracker {
        objects: Pipewire.nodes.values
    }

    // ── Tracker de apps conectadas al sink por defecto ───────────────────────
    PwNodeLinkTracker {
        id: appLinkTracker
        node: Pipewire.defaultAudioSink
    }

    // ── Helper: label legible para un nodo ───────────────────────────────────
    function nodeLabel(node) {
        if (!node) return "—"
        var d = node.description
        return (d && d !== "") ? d : node.name
    }

    // ── Mover un slider con teclado (±5 %) ───────────────────────────────────
    function stepSlider(delta) {
        var step = audioMenu.scrollStep / 100
        if (keyIndex === 1) {
            var sink = Pipewire.defaultAudioSink
            if (sink && sink.audio) {
                var newVol = AudioConfig.clampVolume(sink.audio.volume + delta * step)
                if (audioMenu.unmuteOnVolumeChange && delta > 0 && sink.audio.muted)
                    sink.audio.muted = false
                sink.audio.volume = newVol
            }
        } else if (keyIndex === 4) {
            var src = Pipewire.defaultAudioSource
            if (src && src.audio)
                src.audio.volume = AudioConfig.clampVolume(src.audio.volume + delta * step)
        } else if (keyIndex === 6) {
            var groups = appLinkTracker.linkGroups
            if (audioMenu.appKeyIdx < groups.length) {
                var appNode = groups[audioMenu.appKeyIdx].source
                if (appNode && appNode.audio)
                    appNode.audio.volume = AudioConfig.clampVolume(appNode.audio.volume + delta * step, audioMenu.maxAppBoost)
            }
        }
        // keyIndex === 7 (seek multimedia) — DESACTIVADO, pendiente submenu propio
    }

    // ── Helpers de navegación ────────────────────────────────────────────────
    function nextIdx(k) {
        var appCount = appLinkTracker.linkGroups.length
        // index 5 (mic mute) → 6 si hay apps, si no vuelve a sink
        var baseNext = [1, 3, 3, 4, 6, appCount > 0 ? 6 : 0, 0]
        if (k >= 0 && k <= 6) return baseNext[k]
        return 0
    }
    function prevIdx(k) {
        var appCount = appLinkTracker.linkGroups.length
        // index 0 (sink) ← desde apps o mic mute
        var basePrev = [appCount > 0 ? 6 : 5, 0, 1, 1, 3, 4, 4]
        if (k >= 0 && k <= 6) return basePrev[k]
        return 5
    }

    // onHasPlayerChanged — DESACTIVADO (pendiente submenu propio)
    // onHasPlayerChanged: {
    //     if (!hasPlayer && keyIndex >= 7 && keyIndex <= 10) {
    //         keyIndex     = 0
    //         sliderActive = false
    //     }
    // }

    // Si desaparecen apps mientras keyIndex === 6, reclampar o volver a mic mute.
    Connections {
        target: appLinkTracker
        function onLinkGroupsChanged() {
            var n = appLinkTracker.linkGroups.length
            if (audioMenu.keyIndex === 6) {
                if (n === 0) {
                    audioMenu.keyIndex     = 5
                    audioMenu.sliderActive = false
                } else {
                    audioMenu.appKeyIdx = Math.min(audioMenu.appKeyIdx, n - 1)
                }
            }
        }
    }

    // ── Procesos: PipeWire defaults ──────────────────────────────────────────
    Process {
        id: setDefaultSinkProc
        property string sinkName: ""
        command: ["pactl", "set-default-sink", sinkName]
        running: false
    }

    Process {
        id: setDefaultSourceProc
        property string sourceName: ""
        command: ["pactl", "set-default-source", sourceName]
        running: false
    }

    // ── Procesos: amixer ─────────────────────────────────────────────────────
    Process {
        id: amixerGetProc
        command: ["bash", "-c",
            "amixer get Capture 2>/dev/null | grep -o '[0-9]*%' | head -1 | tr -d '%'"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var v = parseInt(line.trim())
                if (!isNaN(v)) audioMenu.amixerCapture = v / 100.0
            }
        }
    }

    Process {
        id: amixerSetProc
        command: ["bash", "-c",
            "amixer set Capture " + Math.round(audioMenu.amixerCapture * 100) + "% cap 2>/dev/null"]
        running: false
        onRunningChanged: if (!running) amixerGetProc.running = true
    }

    // Debounce: evita llamar amixer en cada frame del drag
    Timer {
        id: amixerDebounce
        interval: 150
        repeat:   false
        onTriggered: if (!amixerSetProc.running) amixerSetProc.running = true
    }

    // ── Teclado ──────────────────────────────────────────────────────────────
    Keys.onPressed: event => {

        // ── Modo dropdown de sinks ───────────────────────────────────────────
        if (audioMenu.sinkMenuOpen) {
            var sn = audioMenu.sinkList.length
            if (event.key === Qt.Key_Down) {
                if (audioMenu.sinkMenuCursor < sn - 1) {
                    audioMenu.sinkMenuCursor++
                } else {
                    audioMenu.sinkMenuOpen = false   // salir por abajo → cierra
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Up) {
                if (audioMenu.sinkMenuCursor > 0) {
                    audioMenu.sinkMenuCursor--
                } else {
                    audioMenu.sinkMenuOpen = false   // salir por arriba → cierra
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
                var s = audioMenu.sinkList[audioMenu.sinkMenuCursor]
                if (s) { setDefaultSinkProc.sinkName = s.name; setDefaultSinkProc.running = true }
                audioMenu.sinkMenuOpen = false
                event.accepted = true
            } else if (event.key === Qt.Key_Left) {
                audioMenu.sinkMenuOpen = false
                event.accepted = true
            }
            // Escape no se acepta → el padre cierra el overlay
            return
        }

        // ── Modo dropdown de mics ────────────────────────────────────────────
        if (audioMenu.micMenuOpen) {
            var mn = audioMenu.micList.length
            if (event.key === Qt.Key_Down) {
                if (audioMenu.micMenuCursor < mn - 1) {
                    audioMenu.micMenuCursor++
                } else {
                    audioMenu.micMenuOpen = false    // salir por abajo → cierra
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Up) {
                if (audioMenu.micMenuCursor > 0) {
                    audioMenu.micMenuCursor--
                } else {
                    audioMenu.micMenuOpen = false    // salir por arriba → cierra
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
                var m = audioMenu.micList[audioMenu.micMenuCursor]
                if (m) { setDefaultSourceProc.sourceName = m.name; setDefaultSourceProc.running = true }
                audioMenu.micMenuOpen = false
                event.accepted = true
            } else if (event.key === Qt.Key_Left) {
                audioMenu.micMenuOpen = false
                event.accepted = true
            }
            return
        }

        // ── Modo slider activo: ←/→ ajustan el nivel ─────────────────────────
        if (audioMenu.sliderActive) {
            if (event.key === Qt.Key_Left) {
                audioMenu.stepSlider(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                audioMenu.stepSlider(1)
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
                audioMenu.sliderActive = false
                event.accepted = true
            } else if (event.key === Qt.Key_Down) {
                audioMenu.sliderActive = false
                audioMenu.keyIndex = audioMenu.nextIdx(audioMenu.keyIndex)
                event.accepted = true
            } else if (event.key === Qt.Key_Up) {
                audioMenu.sliderActive = false
                audioMenu.keyIndex = audioMenu.prevIdx(audioMenu.keyIndex)
                event.accepted = true
            }
            return
        }

        // ── Navegación normal ────────────────────────────────────────────────
        if (event.key === Qt.Key_Down) {
            if (audioMenu.keyIndex === 6) {
                // Dentro de la sección apps: avanzar app o volver a sink
                if (audioMenu.appKeyIdx < appLinkTracker.linkGroups.length - 1) {
                    audioMenu.appKeyIdx++
                } else {
                    audioMenu.keyIndex = 0
                }
            } else if (audioMenu.keyIndex === 5 && appLinkTracker.linkGroups.length > 0) {
                // Mic mute → primera app
                audioMenu.keyIndex  = 6
                audioMenu.appKeyIdx = 0
            } else {
                audioMenu.keyIndex = audioMenu.nextIdx(audioMenu.keyIndex)
            }
            event.accepted = true

        } else if (event.key === Qt.Key_Up) {
            if (audioMenu.keyIndex === 6) {
                // Dentro de la sección apps: retroceder app o salir hacia slider mic
                if (audioMenu.appKeyIdx > 0) {
                    audioMenu.appKeyIdx--
                } else {
                    audioMenu.keyIndex = 4
                }
            } else if (audioMenu.keyIndex === 0 && appLinkTracker.linkGroups.length > 0) {
                // Sink ← última app
                audioMenu.keyIndex  = 6
                audioMenu.appKeyIdx = appLinkTracker.linkGroups.length - 1
            } else {
                audioMenu.keyIndex = audioMenu.prevIdx(audioMenu.keyIndex)
            }
            event.accepted = true

        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
            if (audioMenu.keyIndex === 0) {
                audioMenu.sinkMenuOpen = !audioMenu.sinkMenuOpen
                if (audioMenu.sinkMenuOpen) {
                    for (var i = 0; i < audioMenu.sinkList.length; i++) {
                        if (Pipewire.defaultAudioSink &&
                            audioMenu.sinkList[i].name === Pipewire.defaultAudioSink.name) {
                            audioMenu.sinkMenuCursor = i; break
                        }
                    }
                }
            } else if (audioMenu.keyIndex === 1 || audioMenu.keyIndex === 4
                    || audioMenu.keyIndex === 6) {
                audioMenu.sliderActive = true
            } else if (audioMenu.keyIndex === 2) {
                var sk = Pipewire.defaultAudioSink
                if (sk && sk.audio) sk.audio.muted = !sk.audio.muted
            } else if (audioMenu.keyIndex === 3) {
                audioMenu.micMenuOpen = !audioMenu.micMenuOpen
                if (audioMenu.micMenuOpen) {
                    for (var j = 0; j < audioMenu.micList.length; j++) {
                        if (Pipewire.defaultAudioSource &&
                            audioMenu.micList[j].name === Pipewire.defaultAudioSource.name) {
                            audioMenu.micMenuCursor = j; break
                        }
                    }
                }
            } else if (audioMenu.keyIndex === 5) {
                var src = Pipewire.defaultAudioSource
                if (src && src.audio) src.audio.muted = !src.audio.muted
            }
            // keyIndex 8/9/10 (controles multimedia) — DESACTIVADO, pendiente submenu propio
            event.accepted = true

        } else if (event.key === Qt.Key_Right) {
            // Slider → botón mute adyacente
            if      (audioMenu.keyIndex === 1) { audioMenu.keyIndex = 2;  event.accepted = true }
            else if (audioMenu.keyIndex === 4) { audioMenu.keyIndex = 5;  event.accepted = true }
            // keyIndex 8/9 (fila botones multimedia) — DESACTIVADO
            // Resto: no aceptar → el padre maneja (abre el panel)

        } else if (event.key === Qt.Key_Left) {
            // Botón mute → slider adyacente
            if      (audioMenu.keyIndex === 2)  { audioMenu.keyIndex = 1; event.accepted = true }
            else if (audioMenu.keyIndex === 5)  { audioMenu.keyIndex = 4; event.accepted = true }
            // keyIndex 9/10 (fila botones multimedia) — DESACTIVADO
            // Resto: no aceptar → el padre cierra el panel
        }
        // Escape: NO se acepta → el padre cierra el overlay
    }

    // ── UI ───────────────────────────────────────────────────────────────────
    Flickable {
        id: flick
        anchors {
            fill:         parent
            topMargin:    32
            bottomMargin: sliderHint.visible ? 34 : 0
        }
        contentHeight: mainCol.implicitHeight
        clip:           true
        boundsMovement: Flickable.StopAtBounds

        Column {
            id: mainCol
            width:   flick.width
            spacing: 0

            // ─── Título del panel ────────────────────────────────────────────
            Text {
                width:          parent.width - 40
                x:              20
                text:           I18n.t("gameoverlay.audio.title", "Audio")
                color:          Theme.foreground
                font.family:    Theme.fontFamily
                font.pointSize: 14
                font.weight:    Font.DemiBold
                bottomPadding:  6
            }

            /* ═══════════════════ REPRODUCTOR MULTIMEDIA ═══════════════════════
             * DESACTIVADO — pendiente de submenu propio dedicado a música.
             *
             * Item {
             *     id: mediaCardWrap
             *     width:   parent.width
             *     height:  audioMenu.hasPlayer ? mediaCardCol.implicitHeight : 0
             *     visible: audioMenu.hasPlayer
             *     clip:    true
             *     Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
             *     ... (tarjeta con cover, título, artista, slider progreso,
             *          tiempos, y fila de botones prev/play/next)
             * }
             * Item  { height: audioMenu.hasPlayer ? 16 : 0; visible: audioMenu.hasPlayer }
             * Rectangle { visible: audioMenu.hasPlayer; ... }
             * Item  { height: audioMenu.hasPlayer ? 14 : 0; visible: audioMenu.hasPlayer }
             ═══════════════════════════════════════════════════════════════════ */

            // ═══════════════════ ALTAVOCES ═══════════════════════════════════

            // Label de sección
            Item {
                width:  parent.width
                height: 26

                Row {
                    anchors {
                        left:           parent.left
                        verticalCenter: parent.verticalCenter
                        leftMargin:     20
                    }
                    spacing: 6

                    Image {
                        id: spkLabelIcon
                        width: 13; height: 13
                        anchors.verticalCenter: parent.verticalCenter
                        source:     Theme.iconsPath + "audio-volume-high.svg"
                        sourceSize: Qt.size(13, 13)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization:      1.0
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text:            I18n.t("gameoverlay.audio.speakers_label", "ALTAVOCES")
                        color:           Theme.muted
                        font.family:     Theme.fontFamily
                        font.pointSize:  8
                        font.weight:     Font.Medium
                        font.letterSpacing: 1.4
                    }
                }
            }

            // Selector de sink
            Rectangle {
                id: sinkSelector
                width:  parent.width - 24
                height: 36
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 8

                readonly property bool kbFocused:
                    audioMenu.inputFocused && audioMenu.keyIndex === 0

                color: kbFocused
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
                    : (sinkSelHov.containsMouse
                        ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.08)
                        : Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.05))
                border.color: kbFocused ? Theme.accent : "transparent"
                border.width: 1.5
                Behavior on color       {
                    enabled: Theme.animationsEnabled
                     ColorAnimation { duration: 120 } }
                Behavior on border.color{
                    enabled: Theme.animationsEnabled
                     ColorAnimation { duration: 120 } }

                HoverHandler { id: sinkSelHov }

                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text:           audioMenu.nodeLabel(Pipewire.defaultAudioSink)
                        color:          Theme.foreground
                        font.family:    Theme.fontFamily
                        font.pointSize: 11
                        elide:          Text.ElideRight
                    }
                    Image {
                        width: 12; height: 12
                        sourceSize: Qt.size(12, 12)
                        source: Theme.iconsPath + "chevron-down.svg"
                        rotation: audioMenu.sinkMenuOpen ? 180 : 0
                        Behavior on rotation {
                            enabled: Theme.animationsEnabled
                            
                            NumberAnimation { duration: 220; easing.type: Easing.InOutQuad }
                        }
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.muted
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: {
                        audioMenu.keyIndex = 0
                        audioMenu.sinkMenuOpen = !audioMenu.sinkMenuOpen
                    }
                }
            }

            // Dropdown de sinks
            Rectangle {
                id: sinkDropdownClip
                width:  parent.width - 24
                anchors.horizontalCenter: parent.horizontalCenter
                clip:   true
                z: 10
                radius: 8
                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Theme.surface.hsvSaturation,
                    Math.max(0.0, Math.min(1.0, Theme.surface.hsvValue + (Theme.isDark ? 0.04 : -0.04))),
                    0.97
                )
                border.color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.10)
                border.width: 1
                height: audioMenu.sinkMenuOpen ? sinkDropdownInner.implicitHeight : 0
                Behavior on height {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                Column {
                    id: sinkDropdownInner
                    width:         parent.width
                    spacing:       2
                    topPadding:    4
                    bottomPadding: 2

                    Repeater {
                        model: audioMenu.sinkList

                        delegate: Rectangle {
                            required property var modelData
                            required property int index

                            width:  parent.width
                            height: 30
                            radius: 6

                            readonly property bool isCurrent:
                                Pipewire.defaultAudioSink !== null &&
                                modelData.name === Pipewire.defaultAudioSink.name
                            readonly property bool kbFocused:
                                audioMenu.inputFocused && audioMenu.sinkMenuOpen &&
                                audioMenu.sinkMenuCursor === index

                            color: kbFocused
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                : (isCurrent
                                    ? Qt.rgba(Theme.color2.r, Theme.color2.g, Theme.color2.b, 0.12)
                                    : (sinkItemHov.containsMouse
                                        ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.07)
                                        : "transparent"))
                            border.color: kbFocused ? Theme.accent : "transparent"
                            border.width: 1.5
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 100 } }

                            HoverHandler { id: sinkItemHov }

                            RowLayout {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                                spacing: 8

                                Rectangle {
                                    width:  6; height: 6; radius: 3
                                    color:        isCurrent ? Theme.color2 : "transparent"
                                    border.color: isCurrent ? "transparent"
                                        : Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.3)
                                    border.width: 1
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text:           audioMenu.nodeLabel(modelData)
                                    color:          isCurrent ? Theme.color2 : Theme.foreground
                                    font.family:    Theme.fontFamily
                                    font.pointSize: 10
                                    font.bold:      isCurrent
                                    elide:          Text.ElideRight
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: {
                                    if (!isCurrent) {
                                        setDefaultSinkProc.sinkName = modelData.name
                                        setDefaultSinkProc.running  = true
                                    }
                                    audioMenu.sinkMenuOpen = false
                                }
                            }
                        }
                    }
                }
            }

            Item { width: parent.width; height: 8 }

            // Slider de volumen sink + botón mute
            Item {
                id: sinkVolumeRow
                width:  parent.width - 24
                height: 44
                anchors.horizontalCenter: parent.horizontalCenter

                readonly property bool kbFocused:
                    audioMenu.inputFocused && audioMenu.keyIndex === 1

                RowLayout {
                    anchors.fill: parent
                    spacing: 8

                    // Porcentaje
                    Text {
                        text: (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio)
                            ? Math.round(Pipewire.defaultAudioSink.audio.volume * 100) + "%"
                            : "0%"
                        color:           Theme.foreground
                        opacity:         0.55
                        font.family:     Theme.fontFamily
                        font.pointSize:  10
                        Layout.preferredWidth: 36
                    }

                    // Track del slider
                    Item {
                        id: sinkSliderTrack
                        Layout.fillWidth:    true
                        height:              20
                        Layout.alignment:    Qt.AlignVCenter

                        property real dragVol: 0.0
                        readonly property real vol:
                            sinkDrag.active ? dragVol : ((Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) ? Pipewire.defaultAudioSink.audio.volume : 0)
                        readonly property bool muted:
                            (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio)
                            && Pipewire.defaultAudioSink.audio.muted

                        // Riel de fondo
                        Rectangle {
                            width: parent.width; height: 6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.12)
                        }
                        // Riel de progreso
                        Rectangle {
                            width: Math.max(6, sinkSliderTrack.vol * sinkSliderTrack.width)
                            height: 6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color: sinkSliderTrack.muted
                                ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.3)
                                : Theme.accent
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 150 } }
                        }
                        // Thumb
                        Rectangle {
                            id: sinkThumb
                            width: 6; height: 20; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            x: sinkSliderTrack.vol * sinkSliderTrack.width - 3
                            color: sinkVolumeRow.kbFocused
                                ? (audioMenu.sliderActive ? Theme.color2 : Theme.accent)
                                : Theme.color2
                            scale: sinkDrag.active ? 1.25 : 1
                            Behavior on scale {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 100 } }
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 120 } }

                            DragHandler {
                                id: sinkDrag
                                target: null
                                xAxis.enabled: true; yAxis.enabled: false
                                onActiveChanged: {
                                    if (active) {
                                        sinkSliderTrack.dragVol = (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) ? AudioConfig.clampVolume(Pipewire.defaultAudioSink.audio.volume) : 0
                                    }
                                }
                                onCentroidChanged: {
                                    if (active && Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) {
                                        var localX = sinkSliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                                        var rawVol = localX / sinkSliderTrack.width
                                        var steppedVol = AudioConfig.clampVolume(rawVol)
                                        if (sinkSliderTrack.dragVol !== steppedVol) {
                                            sinkSliderTrack.dragVol = steppedVol
                                            if (audioMenu.unmuteOnVolumeChange
                                                    && steppedVol > Pipewire.defaultAudioSink.audio.volume
                                                    && Pipewire.defaultAudioSink.audio.muted)
                                                Pipewire.defaultAudioSink.audio.muted = false
                                            if (Pipewire.defaultAudioSink.audio.volume !== steppedVol)
                                                Pipewire.defaultAudioSink.audio.volume = steppedVol
                                        }
                                    }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                cursorShape: Qt.SizeHorCursor
                            }
                        }
                        // Clic directo en el riel
                        MouseArea {
                            anchors.fill: parent
                            onClicked: (mouse) => {
                                audioMenu.keyIndex = 1
                                if (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) {
                                    var newVol = AudioConfig.clampVolume(mouse.x / sinkSliderTrack.width)
                                    if (audioMenu.unmuteOnVolumeChange
                                            && newVol > Pipewire.defaultAudioSink.audio.volume
                                            && Pipewire.defaultAudioSink.audio.muted)
                                        Pipewire.defaultAudioSink.audio.muted = false
                                    Pipewire.defaultAudioSink.audio.volume = newVol
                                }
                            }
                        }
                    }

                    // Botón mute sink
                    Rectangle {
                        id: sinkMuteBtn
                        width: 32; height: 32; radius: 8
                        Layout.alignment: Qt.AlignVCenter

                        readonly property bool kbFocused:
                            audioMenu.inputFocused && audioMenu.keyIndex === 2
                        readonly property bool muted:
                            Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio &&
                            Pipewire.defaultAudioSink.audio.muted

                        color: muted
                            ? Theme.color2
                            : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                        border.color: kbFocused
                            ? Theme.accent
                            : (muted
                                ? Theme.color2
                                : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35))
                        border.width: kbFocused ? 2 : 1.5
                        Behavior on color       {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 180 } }
                        Behavior on border.color{
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 130 } }

                        Image {
                            anchors.centerIn: parent
                            source: sinkMuteBtn.muted
                                ? Theme.iconsPath + "audio-volume-muted.svg"
                                : Theme.iconsPath + "audio-volume-medium.svg"
                            width: 16; height: 16
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: Theme.foreground
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            hoverEnabled: true
                            onEntered: audioMenu.keyIndex = 2
                            onClicked: {
                                var sk = Pipewire.defaultAudioSink
                                if (sk && sk.audio) sk.audio.muted = !sk.audio.muted
                            }
                        }
                    }
                }
            }

            Item { width: parent.width; height: 20 }

            // Separador
            Rectangle {
                width:  parent.width - 32
                height: 1
                anchors.horizontalCenter: parent.horizontalCenter
                color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.10)
            }

            Item { width: parent.width; height: 20 }

            // ═══════════════════ MICRÓFONO ════════════════════════════════════

            // Label de sección
            Item {
                width:  parent.width
                height: 26

                Row {
                    anchors {
                        left:           parent.left
                        verticalCenter: parent.verticalCenter
                        leftMargin:     20
                    }
                    spacing: 6

                    Image {
                        width: 13; height: 13
                        anchors.verticalCenter: parent.verticalCenter
                        source:     Theme.iconsPath + "microphone.svg"
                        sourceSize: Qt.size(13, 13)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization:      1.0
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text:               I18n.t("gameoverlay.audio.mic_label", "MICRÓFONO")
                        color:              Theme.muted
                        font.family:        Theme.fontFamily
                        font.pointSize:     8
                        font.weight:        Font.Medium
                        font.letterSpacing: 1.4
                    }
                }
            }

            // Selector de mic
            Rectangle {
                id: micSelector
                width:  parent.width - 24
                height: 36
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 8

                readonly property bool kbFocused:
                    audioMenu.inputFocused && audioMenu.keyIndex === 3

                color: kbFocused
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
                    : (micSelHov.containsMouse
                        ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.08)
                        : Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.05))
                border.color: kbFocused ? Theme.accent : "transparent"
                border.width: 1.5
                Behavior on color       {
                    enabled: Theme.animationsEnabled
                     ColorAnimation { duration: 120 } }
                Behavior on border.color{
                    enabled: Theme.animationsEnabled
                     ColorAnimation { duration: 120 } }

                HoverHandler { id: micSelHov }

                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text:           audioMenu.nodeLabel(Pipewire.defaultAudioSource)
                        color:          Theme.foreground
                        font.family:    Theme.fontFamily
                        font.pointSize: 11
                        elide:          Text.ElideRight
                    }
                    Image {
                        width: 12; height: 12
                        sourceSize: Qt.size(12, 12)
                        source: Theme.iconsPath + "chevron-down.svg"
                        rotation: audioMenu.micMenuOpen ? 180 : 0
                        Behavior on rotation {
                            enabled: Theme.animationsEnabled
                            
                            NumberAnimation { duration: 220; easing.type: Easing.InOutQuad }
                        }
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.muted
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: {
                        audioMenu.keyIndex = 3
                        audioMenu.micMenuOpen = !audioMenu.micMenuOpen
                    }
                }
            }

            // Dropdown de mics
            Rectangle {
                id: micDropdownClip
                width:  parent.width - 24
                anchors.horizontalCenter: parent.horizontalCenter
                clip:   true
                z: 10
                radius: 8
                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Theme.surface.hsvSaturation,
                    Math.max(0.0, Math.min(1.0, Theme.surface.hsvValue + (Theme.isDark ? 0.04 : -0.04))),
                    0.97
                )
                border.color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.10)
                border.width: 1
                height: audioMenu.micMenuOpen ? micDropdownInner.implicitHeight : 0
                Behavior on height {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                Column {
                    id: micDropdownInner
                    width:         parent.width
                    spacing:       2
                    topPadding:    4
                    bottomPadding: 2

                    Repeater {
                        model: audioMenu.micList

                        delegate: Rectangle {
                            required property var modelData
                            required property int index

                            width:  parent.width
                            height: 30
                            radius: 6

                            readonly property bool isCurrent:
                                Pipewire.defaultAudioSource !== null &&
                                modelData.name === Pipewire.defaultAudioSource.name
                            readonly property bool kbFocused:
                                audioMenu.inputFocused && audioMenu.micMenuOpen &&
                                audioMenu.micMenuCursor === index

                            color: kbFocused
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                : (isCurrent
                                    ? Qt.rgba(Theme.color2.r, Theme.color2.g, Theme.color2.b, 0.12)
                                    : (micItemHov.containsMouse
                                        ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.07)
                                        : "transparent"))
                            border.color: kbFocused ? Theme.accent : "transparent"
                            border.width: 1.5
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 100 } }

                            HoverHandler { id: micItemHov }

                            RowLayout {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                                spacing: 8

                                Rectangle {
                                    width:  6; height: 6; radius: 3
                                    color:        isCurrent ? Theme.color2 : "transparent"
                                    border.color: isCurrent ? "transparent"
                                        : Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.3)
                                    border.width: 1
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text:           audioMenu.nodeLabel(modelData)
                                    color:          isCurrent ? Theme.color2 : Theme.foreground
                                    font.family:    Theme.fontFamily
                                    font.pointSize: 10
                                    font.bold:      isCurrent
                                    elide:          Text.ElideRight
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: {
                                    if (!isCurrent) {
                                        setDefaultSourceProc.sourceName = modelData.name
                                        setDefaultSourceProc.running    = true
                                    }
                                    audioMenu.micMenuOpen = false
                                }
                            }
                        }
                    }
                }
            }

            Item { width: parent.width; height: 8 }

            // Slider PipeWire mic + botón mute
            Item {
                id: micVolumeRow
                width:  parent.width - 24
                height: 44
                anchors.horizontalCenter: parent.horizontalCenter

                readonly property bool kbFocused:
                    audioMenu.inputFocused && audioMenu.keyIndex === 4

                RowLayout {
                    anchors.fill: parent
                    spacing: 8

                    Text {
                        text: (Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio)
                            ? Math.round(Pipewire.defaultAudioSource.audio.volume * 100) + "%"
                            : "0%"
                        color:           Theme.foreground
                        opacity:         0.55
                        font.family:     Theme.fontFamily
                        font.pointSize:  10
                        Layout.preferredWidth: 36
                    }

                    Item {
                        id: micSliderTrack
                        Layout.fillWidth:  true
                        height:            20
                        Layout.alignment:  Qt.AlignVCenter

                        property real dragVol: 0.0
                        readonly property real vol:
                            micDrag.active ? dragVol : ((Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio) ? Pipewire.defaultAudioSource.audio.volume : 0)
                        readonly property bool muted:
                            (Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio)
                            && Pipewire.defaultAudioSource.audio.muted

                        Rectangle {
                            width: parent.width; height: 6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.12)
                        }
                        Rectangle {
                            width: Math.max(6, micSliderTrack.vol * micSliderTrack.width)
                            height: 6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color: micSliderTrack.muted
                                ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.12)
                                : Theme.accent
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 150 } }
                        }
                        Rectangle {
                            id: micThumb
                            width: 6; height: 20; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            x: micSliderTrack.vol * micSliderTrack.width - 3
                            color: micVolumeRow.kbFocused
                                ? (audioMenu.sliderActive ? Theme.color2 : Theme.accent)
                                : Theme.color2
                            scale: micDrag.active ? 1.25 : 1
                            Behavior on scale {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 100 } }
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 120 } }

                            DragHandler {
                                id: micDrag
                                target: null
                                xAxis.enabled: true; yAxis.enabled: false
                                onActiveChanged: {
                                    if (active) {
                                        micSliderTrack.dragVol = (Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio) ? AudioConfig.clampVolume(Pipewire.defaultAudioSource.audio.volume) : 0
                                    }
                                }
                                onCentroidChanged: {
                                    if (active && Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio) {
                                        var localX = micSliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                                        var rawVol = localX / micSliderTrack.width
                                        var steppedVol = AudioConfig.clampVolume(rawVol)
                                        if (micSliderTrack.dragVol !== steppedVol) {
                                            micSliderTrack.dragVol = steppedVol
                                            if (Pipewire.defaultAudioSource.audio.volume !== steppedVol)
                                                Pipewire.defaultAudioSource.audio.volume = steppedVol
                                        }
                                    }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                cursorShape: Qt.SizeHorCursor
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: (mouse) => {
                                audioMenu.keyIndex = 4
                                if (Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio)
                                    Pipewire.defaultAudioSource.audio.volume =
                                        AudioConfig.clampVolume(mouse.x / micSliderTrack.width)
                            }
                        }
                    }

                    // Botón mute mic
                    Rectangle {
                        id: micMuteBtn
                        width: 32; height: 32; radius: 8
                        Layout.alignment: Qt.AlignVCenter

                        readonly property bool kbFocused:
                            audioMenu.inputFocused && audioMenu.keyIndex === 5
                        readonly property bool muted:
                            Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio &&
                            Pipewire.defaultAudioSource.audio.muted

                        color: muted
                            ? Theme.color2
                            : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                        border.color: kbFocused
                            ? Theme.accent
                            : (muted
                                ? Theme.color2
                                : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35))
                        border.width: kbFocused ? 2 : 1.5
                        Behavior on color       {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 180 } }
                        Behavior on border.color{
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 130 } }

                        Image {
                            anchors.centerIn: parent
                            source: micMuteBtn.muted
                                ? Theme.iconsPath + "microphone-off.svg"
                                : Theme.iconsPath + "microphone.svg"
                            width: 16; height: 16
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: Theme.foreground
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            hoverEnabled: true
                            onEntered: audioMenu.keyIndex = 5
                            onClicked: {
                                var src = Pipewire.defaultAudioSource
                                if (src && src.audio) src.audio.muted = !src.audio.muted
                            }
                        }
                    }
                }
            }

            Item { width: parent.width; height: 16 }

            // // Separador ALSA
            // Rectangle {
            //     width:  parent.width - 32
            //     height: 1
            //     anchors.horizontalCenter: parent.horizontalCenter
            //     color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.08)
            // }

            // Item { width: parent.width; height: 14 }

            // // Label ALSA capture
            // Item {
            //     width:  parent.width
            //     height: 22
            //     Text {
            //         anchors {
            //             left:           parent.left
            //             verticalCenter: parent.verticalCenter
            //             leftMargin:     20
            //         }
            //         text:               "CAPTURE ALSA"
            //         color:              Theme.muted
            //         font.family:        Theme.fontFamily
            //         font.pointSize:     8
            //         font.weight:        Font.Medium
            //         font.letterSpacing: 1.4
            //     }
            // }

            // // Slider amixer capture
            // Item {
            //     id: amixerVolumeRow
            //     width:  parent.width - 24
            //     height: 44
            //     anchors.horizontalCenter: parent.horizontalCenter
            //     readonly property bool kbFocused:
            //         audioMenu.inputFocused && audioMenu.keyIndex === 6
            //     RowLayout {
            //         anchors.fill: parent
            //         spacing: 8
            //         Text {
            //             text:           Math.round(audioMenu.amixerCapture * 100) + "%"
            //             color:          Theme.foreground
            //             opacity:        0.55
            //             font.family:    Theme.fontFamily
            //             font.pointSize: 10
            //             Layout.preferredWidth: 36
            //         }
            //         Item {
            //             id: amixerSliderTrack
            //             Layout.fillWidth:  true
            //             height:            20
            //             Layout.alignment:  Qt.AlignVCenter
            //             Rectangle {
            //                 width: parent.width; height: 6
            //                 anchors.verticalCenter: parent.verticalCenter
            //                 radius: 3
            //                 color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.12)
            //             }
            //             Rectangle {
            //                 width: Math.max(6, audioMenu.amixerCapture * amixerSliderTrack.width)
            //                 height: 6
            //                 anchors.verticalCenter: parent.verticalCenter
            //                 radius: 3
            //                 color: Theme.accent
            //             }
            //             Rectangle {
            //                 id: amixerThumb
            //                 width: 6; height: 20; radius: 3
            //                 anchors.verticalCenter: parent.verticalCenter
            //                 x: audioMenu.amixerCapture * amixerSliderTrack.width - 3
            //                 color: amixerVolumeRow.kbFocused
            //                     ? (audioMenu.sliderActive ? Theme.color2 : Theme.accent)
            //                     : Theme.foreground
            //                 scale: amixerDrag.active ? 1.25 : 1
            //                 DragHandler {
            //                     id: amixerDrag
            //                     target: null
            //                     xAxis.enabled: true; yAxis.enabled: false
            //                     onCentroidChanged: {
            //                         if (active) {
            //                             var tx = centroid.position.x + amixerThumb.x
            //                             audioMenu.amixerCapture =
            //                                 Math.max(0, Math.min(1.0, tx / amixerSliderTrack.width))
            //                         }
            //                     }
            //                     onActiveChanged: {
            //                         if (!active) amixerDebounce.restart()
            //                     }
            //                 }
            //                 MouseArea {
            //                     anchors.fill: parent
            //                     acceptedButtons: Qt.NoButton
            //                     cursorShape: Qt.SizeHorCursor
            //                 }
            //             }
            //             MouseArea {
            //                 anchors.fill: parent
            //                 onClicked: (mouse) => {
            //                     audioMenu.keyIndex = 6
            //                     audioMenu.amixerCapture = mouse.x / amixerSliderTrack.width
            //                     amixerDebounce.restart()
            //                 }
            //             }
            //         }
            //         Item { width: 32; height: 32 }
            //     }
            // }

            // ── Separador Apps (solo visible si hay apps reproduciendo) ──────
            Rectangle {
                width:   parent.width - 32
                height:  1
                visible: audioMenu.showAppSliders && appLinkTracker.linkGroups.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.08)
            }

            Item {
                width:  parent.width
                height: (audioMenu.showAppSliders && appLinkTracker.linkGroups.length > 0) ? 14 : 0
            }

            // Label Apps
            Item {
                width:   parent.width
                height:  (audioMenu.showAppSliders && appLinkTracker.linkGroups.length > 0) ? 22 : 0
                visible: audioMenu.showAppSliders && appLinkTracker.linkGroups.length > 0

                Text {
                    anchors {
                        left:           parent.left
                        verticalCenter: parent.verticalCenter
                        leftMargin:     20
                    }
                    text:               I18n.t("gameoverlay.audio.apps_label", "APLICACIONES")
                    color:              Theme.muted
                    font.family:        Theme.fontFamily
                    font.pointSize:     8
                    font.weight:        Font.Medium
                    font.letterSpacing: 1.4
                }
            }

            // Sliders dinámicos por app — diseño idéntico al de sink/mic
            Repeater {
                model: audioMenu.showAppSliders ? appLinkTracker.linkGroups : []

                delegate: Item {
                    required property PwLinkGroup modelData
                    required property int         index

                    readonly property PwNode appNode:  modelData.source
                    readonly property bool   appMuted: appNode && appNode.audio
                                                       ? appNode.audio.muted  : false
                    property real dragVol: 0.0
                    readonly property real   appVol:   appDrag.active ? dragVol : (appNode && appNode.audio ? appNode.audio.volume : 0)
                    readonly property bool   kbFocused: audioMenu.inputFocused
                                                        && audioMenu.keyIndex  === 6
                                                        && audioMenu.appKeyIdx === index

                    width:  parent.width
                    // nombre (20px) + slider (44px) + hueco inferior entre apps (6px)
                    height: 70

                    PwObjectTracker { objects: [ appNode ] }

                    // ── Label con nombre de la app ───────────────────────────
                    Item {
                        id: appNameRow
                        width:  parent.width
                        height: 20

                        Text {
                            anchors {
                                left:           parent.left
                                verticalCenter: parent.verticalCenter
                                leftMargin:     20
                            }
                            text: {
                                if (!appNode) return ""
                                var n = appNode.properties["application.name"]
                                if (!n || n === "undefined")
                                    n = appNode.description !== "" ? appNode.description : appNode.name
                                return n || ""
                            }
                            color:              Theme.foreground
                            opacity:            appMuted ? 0.3 : 0.6
                            font.family:        Theme.fontFamily
                            font.pointSize:     8
                            font.weight:        Font.Medium
                            font.letterSpacing: 0.8
                            elide:              Text.ElideRight
                            width:              parent.width - 40
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 150 } }
                        }
                    }

                    // ── Slider de volumen (idéntico a sinkVolumeRow/micVolumeRow) ─
                    Item {
                        id: appVolumeRow
                        width:  parent.width - 24
                        height: 44
                        anchors {
                            top:              appNameRow.bottom
                            horizontalCenter: parent.horizontalCenter
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 8

                            // Porcentaje
                            Text {
                                text:           Math.round(appVol * 100) + "%"
                                color:          Theme.foreground
                                opacity:        0.55
                                font.family:    Theme.fontFamily
                                font.pointSize: 10
                                Layout.preferredWidth: 36
                            }

                            // Track del slider
                            Item {
                                id: appSliderTrack
                                Layout.fillWidth: true
                                height:           20
                                Layout.alignment: Qt.AlignVCenter

                                // Riel fondo
                                Rectangle {
                                    width: parent.width; height: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    radius: 3
                                    color: Qt.rgba(Theme.foreground.r, Theme.foreground.g,
                                                   Theme.foreground.b, 0.12)
                                }
                                // Riel progreso
                                Rectangle {
                                    width: Math.max(6, (appVol / audioMenu.maxAppBoost) * appSliderTrack.width)
                                    height: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    radius: 3
                                    color: appMuted
                                        ? Qt.rgba(Theme.foreground.r, Theme.foreground.g,
                                                  Theme.foreground.b, 0.3)
                                        : Theme.accent
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                         ColorAnimation { duration: 150 } }
                                }
                                // Thumb — color idéntico al de sink/mic según kbFocused
                                Rectangle {
                                    id: appThumb
                                    width: 6; height: 20; radius: 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: (appVol / audioMenu.maxAppBoost) * appSliderTrack.width - 3
                                    color: kbFocused
                                        ? (audioMenu.sliderActive ? Theme.color2 : Theme.accent)
                                        : Theme.color2
                                    scale: appDrag.active ? 1.25 : 1
                                    Behavior on scale {
                                        enabled: Theme.animationsEnabled
                                         NumberAnimation { duration: 100 } }
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                         ColorAnimation { duration: 120 } }

                                    DragHandler {
                                        id: appDrag
                                        target: null
                                        xAxis.enabled: true; yAxis.enabled: false
                                        onCentroidChanged: {
                                            if (active && appNode && appNode.audio) {
                                                var localX = appSliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                                                var rawVol = (localX / appSliderTrack.width) * audioMenu.maxAppBoost
                                                appNode.audio.volume = AudioConfig.clampVolume(rawVol, audioMenu.maxAppBoost)
                                            }
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: Qt.SizeHorCursor
                                    }
                                }
                                // Clic directo en el riel
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: (mouse) => {
                                        audioMenu.keyIndex  = 6
                                        audioMenu.appKeyIdx = index
                                        if (appNode && appNode.audio) {
                                            var rawVol = (mouse.x / appSliderTrack.width) * audioMenu.maxAppBoost
                                            appNode.audio.volume = AudioConfig.clampVolume(rawVol, audioMenu.maxAppBoost)
                                        }
                                    }
                                }
                            }

                            // Botón mute — mismo estilo que sinkMuteBtn/micMuteBtn
                            Rectangle {
                                width: 32; height: 32; radius: 8
                                Layout.alignment: Qt.AlignVCenter

                                color: appMuted
                                    ? Theme.color2
                                    : Qt.rgba(Theme.accent.r, Theme.accent.g,
                                              Theme.accent.b, 0.14)
                                border.color: appMuted
                                    ? Theme.color2
                                    : Qt.rgba(Theme.accent.r, Theme.accent.g,
                                              Theme.accent.b, 0.35)
                                border.width: 1.5
                                Behavior on color       {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 180 } }
                                Behavior on border.color{
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 130 } }

                                Image {
                                    anchors.centerIn: parent
                                    source: appMuted
                                        ? Theme.iconsPath + "audio-volume-muted.svg"
                                        : Theme.iconsPath + "audio-volume-medium.svg"
                                    width: 16; height: 16
                                    sourceSize: Qt.size(16, 16)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization:      1.0
                                        colorizationColor: Theme.foreground
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape:  Qt.PointingHandCursor
                                    hoverEnabled: true
                                    onEntered: {
                                        audioMenu.keyIndex  = 6
                                        audioMenu.appKeyIdx = index
                                    }
                                    onClicked: {
                                        if (appNode && appNode.audio)
                                            appNode.audio.muted = !appNode.audio.muted
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item { width: parent.width; height: 16 }
        }
    }

    // ── Hint: ↵ para modo slider (solo cuando hay un slider enfocado y quieto) ─
    Rectangle {
        id: sliderHint
        visible: audioMenu.inputFocused
            && !audioMenu.sliderActive
            && (audioMenu.keyIndex === 1 || audioMenu.keyIndex === 4
                || audioMenu.keyIndex === 6)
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
