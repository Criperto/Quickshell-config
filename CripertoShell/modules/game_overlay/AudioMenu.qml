import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
// import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: audioMenu

    // Metadata para auto-descubrimiento
    readonly property string menuIcon:  "audio-volume-high"
    readonly property string menuLabel: "audio"

    // Foco teclado (el padre lo sobreescribe vía Qt.binding)
    property bool inputFocused: true

    // Índice de navegación
    // 0 = selector de sink
    // 1 = slider volumen sink (PipeWire)
    // 2 = mute sink
    // 3 = selector de mic
    // 4 = slider volumen mic (PipeWire)
    // 5 = mute mic
    // 6 = sliders de apps (appKeyIdx indica cuál app está enfocada)
    // 7 = slider progreso multimedia (DESACTIVADO — pendiente submenu propio)
    // 8 = botón anterior (DESACTIVADO — pendiente submenu propio)
    // 9 = botón play/pause (DESACTIVADO — pendiente submenu propio)
    // 10 = botón siguiente (DESACTIVADO — pendiente submenu propio)
    property int  keyIndex:     0
    property int  appKeyIdx:    0    // índice del app enfocada cuando keyIndex === 6
    property bool sliderActive: false   // true → ←/→ mueven el slider enfocado

    // Dropdowns de dispositivos
    property bool sinkMenuOpen:   false
    property int  sinkMenuCursor: 0
    property bool micMenuOpen:    false
    property int  micMenuCursor:  0

    // Config leída desde el singleton AudioConfig
    readonly property int  scrollStep:           AudioConfig.scrollStep
    readonly property real maxAppBoost:          AudioConfig.maxAppBoost
    readonly property bool showAppSliders:       AudioConfig.showAppSliders
    readonly property bool unmuteOnVolumeChange: AudioConfig.unmuteOnVolumeChange

    // Listas de dispositivos (reactivas a cambios en el grafo PipeWire)
    readonly property var sinkList: Pipewire.nodes.values.filter(
        n => n.properties && n.properties["media.class"] === "Audio/Sink")
    readonly property var micList:  Pipewire.nodes.values.filter(
        n => n.properties && n.properties["media.class"] === "Audio/Source")

    // Mantener vivos los nodos PipeWire
    PwObjectTracker {
        objects: Pipewire.nodes.values
    }

    // Tracker de apps conectadas al sink por defecto
    PwNodeLinkTracker {
        id: appLinkTracker
        node: Pipewire.defaultAudioSink
    }

    // Helper: label legible para un nodo
    function nodeLabel(node) {
        if (!node) return "—"
        var d = node.description
        return (d && d !== "") ? d : node.name
    }

    // Mover un slider con teclado (±5 %)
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
    }

    // Helpers de navegación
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

    // Teclado
    Keys.onPressed: event => {

        // Modo dropdown de sinks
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
                if (s) { Quickshell.execDetached(["pactl", "set-default-sink", s.name]) }
                audioMenu.sinkMenuOpen = false
                event.accepted = true
            } else if (event.key === Qt.Key_Left) {
                audioMenu.sinkMenuOpen = false
                event.accepted = true
            }
            // Escape no se acepta → el padre cierra el overlay
            return
        }

        // Modo dropdown de mics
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
                if (m) { Quickshell.execDetached(["pactl", "set-default-source", m.name]) }
                audioMenu.micMenuOpen = false
                event.accepted = true
            } else if (event.key === Qt.Key_Left) {
                audioMenu.micMenuOpen = false
                event.accepted = true
            }
            return
        }

        // Modo slider activo: ←/→ ajustan el nivel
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

        // Navegación normal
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

    // UI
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

            // Título del panel
            Text {
                width:          parent.width - 40
                x:              20
                text:           I18n.t("gameoverlay.audio.title", "Audio")
                color:          Theme.foreground
                font.family:    Theme.fontFamily
                font.pixelSize: Math.round(19 * Theme.fontSizeScale)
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

            // Altavoces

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
                        layer.enabled: visible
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
                        font.pixelSize:  Theme.fontSizeBodySecondary
                        font.weight:     Font.Medium
                        font.letterSpacing: 1.4
                    }
                }
            }

            // Selector de sink
            DeviceSelector {
                id: sinkSelector
                width: parent.width - 24
                anchors.horizontalCenter: parent.horizontalCenter
                model: audioMenu.sinkList
                currentNode: Pipewire.defaultAudioSink
                menuOpen: audioMenu.sinkMenuOpen
                headerKbFocused: audioMenu.inputFocused && audioMenu.keyIndex === 0
                inputFocused: audioMenu.inputFocused
                menuCursor: audioMenu.sinkMenuCursor
                pactlCommand: "set-default-sink"
                labelFormatter: audioMenu.nodeLabel
                onHeaderClicked: {
                    audioMenu.keyIndex = 0
                    audioMenu.sinkMenuOpen = !audioMenu.sinkMenuOpen
                }
                onDeviceSelected: audioMenu.sinkMenuOpen = false
            }

            Item { width: parent.width; height: 8 }

            // Slider de volumen sink + botón mute
            // Slider PipeWire sink + botón mute
            Item {
                id: sinkVolumeRow
                width: parent.width - 24
                height: 44
                anchors.horizontalCenter: parent.horizontalCenter

                readonly property bool kbFocused:
                    audioMenu.inputFocused && audioMenu.keyIndex === 1

                VolumeSliderRow {
                    anchors.fill: parent
                    node: Pipewire.defaultAudioSink
                    unmuteOnChange: audioMenu.unmuteOnVolumeChange
                    unmuteOnlyOnIncrease: true
                    percentageWidth: 36
                    percentageOpacity: 0.55
                    percentagePixelSize: Theme.fontSizeSubheading
                    percentageBold: false
                    thumbColor: sinkVolumeRow.kbFocused
                        ? (audioMenu.sliderActive ? Theme.color2 : Theme.accent)
                        : Theme.color2
                    animateThumbColor: true
                    showMuteButton: true
                    muteKbFocused: audioMenu.inputFocused && audioMenu.keyIndex === 2
                    muteBorderWidth: 1.5
                    onSliderInteracted: audioMenu.keyIndex = 1
                    onMuteHovered: audioMenu.keyIndex = 2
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

            // Micrófono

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
                        layer.enabled: visible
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
                        font.pixelSize:     Theme.fontSizeBodySecondary
                        font.weight:        Font.Medium
                        font.letterSpacing: 1.4
                    }
                }
            }

            // Selector de mic
            DeviceSelector {
                id: micSelector
                width: parent.width - 24
                anchors.horizontalCenter: parent.horizontalCenter
                model: audioMenu.micList
                currentNode: Pipewire.defaultAudioSource
                menuOpen: audioMenu.micMenuOpen
                headerKbFocused: audioMenu.inputFocused && audioMenu.keyIndex === 3
                inputFocused: audioMenu.inputFocused
                menuCursor: audioMenu.micMenuCursor
                pactlCommand: "set-default-source"
                labelFormatter: audioMenu.nodeLabel
                onHeaderClicked: {
                    audioMenu.keyIndex = 3
                    audioMenu.micMenuOpen = !audioMenu.micMenuOpen
                }
                onDeviceSelected: audioMenu.micMenuOpen = false
            }

            Item { width: parent.width; height: 8 }

            // Slider PipeWire mic + botón mute
            Item {
                id: micVolumeRow
                width: parent.width - 24
                height: 44
                anchors.horizontalCenter: parent.horizontalCenter

                readonly property bool kbFocused:
                    audioMenu.inputFocused && audioMenu.keyIndex === 4

                VolumeSliderRow {
                    anchors.fill: parent
                    node: Pipewire.defaultAudioSource
                    unmuteOnChange: false
                    percentageWidth: 36
                    percentageOpacity: 0.55
                    percentagePixelSize: Theme.fontSizeSubheading
                    percentageBold: false
                    mutedProgressColor: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.12)
                    thumbColor: micVolumeRow.kbFocused
                        ? (audioMenu.sliderActive ? Theme.color2 : Theme.accent)
                        : Theme.color2
                    animateThumbColor: true
                    showMuteButton: true
                    unmutedIcon: "microphone.svg"
                    mutedIcon: "microphone-off.svg"
                    muteKbFocused: audioMenu.inputFocused && audioMenu.keyIndex === 5
                    muteBorderWidth: 1.5
                    onSliderInteracted: audioMenu.keyIndex = 4
                    onMuteHovered: audioMenu.keyIndex = 5
                }
            }

            Item { width: parent.width; height: 16 }

            // Separador Apps (solo visible si hay apps reproduciendo)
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
                    font.pixelSize:     Theme.fontSizeBodySecondary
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
                    readonly property bool   kbFocused: audioMenu.inputFocused
                                                        && audioMenu.keyIndex  === 6
                                                        && audioMenu.appKeyIdx === index

                    width:  parent.width
                    // nombre (20px) + slider (44px) + hueco inferior entre apps (6px)
                    height: 70

                    PwObjectTracker { objects: [ appNode ] }

                    // Label con nombre de la app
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
                            font.pixelSize:     Theme.fontSizeBodySecondary
                            font.weight:        Font.Medium
                            font.letterSpacing: 0.8
                            elide:              Text.ElideRight
                            width:              parent.width - 40
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 150 } }
                        }
                    }

                    // Slider de volumen (idéntico a sinkVolumeRow/micVolumeRow)
                    Item {
                        id: appVolumeRow
                        width: parent.width - 24
                        height: 44
                        anchors {
                            top: appNameRow.bottom
                            horizontalCenter: parent.horizontalCenter
                        }

                        VolumeSliderRow {
                            anchors.fill: parent
                            node: appNode
                            maxVolume: audioMenu.maxAppBoost
                            unmuteOnChange: false
                            percentageWidth: 36
                            percentageOpacity: 0.55
                            percentagePixelSize: Theme.fontSizeSubheading
                            percentageBold: false
                            thumbColor: kbFocused
                                ? (audioMenu.sliderActive ? Theme.color2 : Theme.accent)
                                : Theme.color2
                            animateThumbColor: true
                            showMuteButton: true
                            muteBorderWidth: 1.5
                            onSliderInteracted: {
                                audioMenu.keyIndex = 6
                                audioMenu.appKeyIdx = index
                            }
                            onMuteHovered: {
                                audioMenu.keyIndex = 6
                                audioMenu.appKeyIdx = index
                            }
                        }
                    }
                }
            }

            Item { width: parent.width; height: 16 }
        }
    }

    // Hint: ↵ para modo slider (solo cuando hay un slider enfocado y quieto)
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
            font.pixelSize: Theme.fontSizeBody
        }
    }
}
