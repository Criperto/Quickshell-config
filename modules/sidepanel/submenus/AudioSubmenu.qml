import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import "../../.."

Item {
    id: root
    property var panelRoot: null
    property var morphingCard: null
    readonly property color activeVolColor: (panelRoot && panelRoot.activeVolColor !== undefined) ? panelRoot.activeVolColor : Theme.surface
    readonly property color contentTextColor: Theme.accent

    // ── Mantener nodos PipeWire vivos ──────────────────────────────────────
    PwObjectTracker { objects: [ Pipewire.defaultAudioSink, Pipewire.defaultAudioSource ] }
    PwObjectTracker { objects: Pipewire.nodes.values }

    // Tracker de streams de audio conectados al sink por defecto
    PwNodeLinkTracker {
        id: appLinkTracker
        node: Pipewire.defaultAudioSink
    }

    // Lista filtrada de salidas de audio físicas (Sinks)
    readonly property var sinkList: Pipewire.nodes.values.filter(
        n => n && n.properties && n.properties["media.class"] === "Audio/Sink" && !n.isVirtual
    )

    property bool sinkMenuOpen: false
    property var activeSinkItemRef: null

    // ── Procesos pactl e IPC ───────────────────────────────────────────────
    Process {
        id: setDefaultSinkProc
        property string sinkName: ""
        command: ["pactl", "set-default-sink", sinkName]
        running: false
        Component.onDestruction: running = false
    }

    Process {
        id: openConfigAudioProc
        command: ["/usr/bin/qs", "ipc", "call", "configApp", "select", "audio"]
        running: false
        Component.onDestruction: running = false
    }

    // ── Función de resolución inteligente de íconos de salida ─────────────
    function getSinkIcon(node) {
        if (!node) return Theme.iconsPath + "speaker.svg"
        var props = node.properties || {}
        var bus = (props["device.bus"] || "").toLowerCase()
        var iconName = (props["device.icon.name"] || props["icon-name"] || "").toLowerCase()
        var name = (node.name || "").toLowerCase()
        var desc = (node.description || "").toLowerCase()

        if (bus === "bluetooth" || iconName.includes("headset") || iconName.includes("headphones")
            || desc.includes("bose") || desc.includes("airpods") || desc.includes("sony") || desc.includes("wh-")
            || desc.includes("freebuds") || desc.includes("headphone") || desc.includes("headset")) {
            return Theme.iconsPath + "headphones.svg"
        }
        if (iconName.includes("display") || iconName.includes("monitor")
            || name.includes("hdmi") || desc.includes("hdmi") || name.includes("displayport") || desc.includes("displayport")) {
            return Theme.iconsPath + "monitor.svg"
        }
        return Theme.iconsPath + "speaker.svg"
    }

    function nodeLabel(node) {
        if (!node) return ""
        var d = node.description
        return (d && d !== "") ? d : node.name
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // ── ENCABEZADO: [chevron-left.svg] [Ícono + Título] ────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                width: 32; height: 32; radius: 8
                clip: true
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                Image {
                    anchors.centerIn: parent
                    width: 18; height: 18
                    source: Theme.iconsPath + "chevron-left.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (panelRoot) panelRoot.closeVolMenu()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Image {
                    width: 20; height: 20
                    source: Theme.iconsPath + "audio-volume-high.svg"
                    sourceSize: Qt.size(20, 20)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }

                Text {
                    text: I18n.t("applets.volume.title", "Audio")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 15; bold: true }
                }
            }
        }

        // ── SELECTOR DE SALIDA DE AUDIO CON HIGHLIGHT ANIMADO ──────────────
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            // Botón Caja del Selector Activo
            Rectangle {
                id: sinkSelectorBtn
                Layout.fillWidth: true
                height: 48
                radius: 12
                clip: true
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)

                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 10

                    Image {
                        width: 20; height: 20
                        source: root.getSinkIcon(Pipewire.defaultAudioSink)
                        sourceSize: Qt.size(20, 20)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    // Título con animación de marquesina (Marquee) si es largo
                    Item {
                        id: sinkBoxClip
                        Layout.fillWidth: true
                        height: 20
                        clip: true

                        readonly property string sinkBoxText: root.nodeLabel(Pipewire.defaultAudioSink)
                        readonly property bool overflows: sinkBoxTextA.implicitWidth > sinkBoxClip.width
                        readonly property real gap: 36
                        readonly property real stride: sinkBoxTextA.implicitWidth + gap
                        property real offset: 0

                        onSinkBoxTextChanged: offset = 0
                        onWidthChanged: if (!overflows) offset = 0

                        SequentialAnimation on offset {
                            running: sinkBoxClip.overflows && Theme.animationsEnabled && root.visible
                            loops: Animation.Infinite
                            PauseAnimation { duration: 1500 }
                            NumberAnimation {
                                from: 0; to: -sinkBoxClip.stride
                                duration: Math.max(2000, sinkBoxClip.stride * 14)
                                easing.type: Easing.Linear
                            }
                        }

                        Text {
                            id: sinkBoxTextA
                            x: sinkBoxClip.overflows ? sinkBoxClip.offset : 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: sinkBoxClip.sinkBoxText
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                        }

                        Text {
                            x: sinkBoxClip.overflows ? sinkBoxClip.offset + sinkBoxClip.stride : 0
                            anchors.verticalCenter: parent.verticalCenter
                            visible: sinkBoxClip.overflows
                            text: sinkBoxTextA.text
                            color: sinkBoxTextA.color
                            font: sinkBoxTextA.font
                        }
                    }

                    Image {
                        width: 14; height: 14
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(14, 14)
                        rotation: root.sinkMenuOpen ? 180 : 0
                        Behavior on rotation {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
                        }
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.sinkMenuOpen = !root.sinkMenuOpen
                }
            }

            // Menú Desplegable con Highlight Desplazable Animado
            Rectangle {
                id: sinkListDropdown
                visible: root.sinkMenuOpen
                Layout.fillWidth: true
                clip: true
                Layout.preferredHeight: root.sinkMenuOpen ? Math.min(180, sinkItemsCol.implicitHeight + 8) : 0
                Behavior on Layout.preferredHeight {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.05), 0.95)

                Item {
                    id: highlightContainer
                    anchors.fill: parent
                    anchors.margins: 4

                    // Pastilla de highlight deslizante animada (estilo ConfigApp)
                    Rectangle {
                        id: sinkHighlight
                        z: 0
                        width: parent.width
                        height: root.activeSinkItemRef ? root.activeSinkItemRef.height : 0
                        radius: 10
                        color: Theme.accent
                        visible: root.activeSinkItemRef !== null

                        y: root.activeSinkItemRef ? (root.activeSinkItemRef.y + sinkItemsCol.y) : 0

                        Behavior on y {
                            enabled: Theme.animationsEnabled && root.sinkMenuOpen
                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                        }
                        Behavior on height {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                        }
                    }

                    ColumnLayout {
                        id: sinkItemsCol
                        width: parent.width
                        spacing: 4

                        Repeater {
                            model: root.sinkList

                            delegate: Rectangle {
                                id: sinkItemDel
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                height: 40
                                radius: 10
                                clip: true
                                color: "transparent"

                                readonly property bool isCurrent: Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.name === modelData.name

                                Component.onCompleted: {
                                    if (isCurrent) root.activeSinkItemRef = sinkItemDel
                                }
                                onIsCurrentChanged: {
                                    if (isCurrent) root.activeSinkItemRef = sinkItemDel
                                }

                                RowLayout {
                                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                    spacing: 8
                                    z: 1

                                    Image {
                                        width: 16; height: 16
                                        source: root.getSinkIcon(modelData)
                                        sourceSize: Qt.size(16, 16)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: sinkItemDel.isCurrent ? Theme.textOn(Theme.accent) : Theme.accent
                                        }
                                    }

                                    // Título del item desplegable con Marquesina
                                    Item {
                                        id: sinkItemClip
                                        Layout.fillWidth: true
                                        height: 20
                                        clip: true

                                        readonly property string itemText: root.nodeLabel(modelData)
                                        readonly property bool overflows: itemTextA.implicitWidth > sinkItemClip.width
                                        readonly property real gap: 36
                                        readonly property real stride: itemTextA.implicitWidth + gap
                                        property real offset: 0

                                        onItemTextChanged: offset = 0
                                        onWidthChanged: if (!overflows) offset = 0

                                        SequentialAnimation on offset {
                                            running: sinkItemClip.overflows && Theme.animationsEnabled && root.sinkMenuOpen
                                            loops: Animation.Infinite
                                            PauseAnimation { duration: 1500 }
                                            NumberAnimation {
                                                from: 0; to: -sinkItemClip.stride
                                                duration: Math.max(2000, sinkItemClip.stride * 14)
                                                easing.type: Easing.Linear
                                            }
                                        }

                                        Text {
                                            id: itemTextA
                                            x: sinkItemClip.overflows ? sinkItemClip.offset : 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: sinkItemClip.itemText
                                            color: sinkItemDel.isCurrent ? Theme.textOn(Theme.accent) : Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 12; bold: sinkItemDel.isCurrent }
                                        }

                                        Text {
                                            x: sinkItemClip.overflows ? sinkItemClip.offset + sinkItemClip.stride : 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: sinkItemClip.overflows
                                            text: itemTextA.text
                                            color: itemTextA.color
                                            font: itemTextA.font
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!sinkItemDel.isCurrent) {
                                            setDefaultSinkProc.sinkName = modelData.name
                                            setDefaultSinkProc.running = false
                                            setDefaultSinkProc.running = true
                                        }
                                        root.sinkMenuOpen = false
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── CONTROL MÁSTER DE VOLUMEN (Basado en VolumeApplet.qml) ────────
        Rectangle {
            Layout.fillWidth: true
            height: 48
            radius: 12
            clip: true
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)

            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                spacing: 10

                Text {
                    text: Math.round(((Pipewire.defaultAudioSink?.audio?.volume) || 0) * 100) + "%"
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                    Layout.preferredWidth: 40
                }

                Item {
                    id: masterSliderTrack
                    Layout.fillWidth: true
                    height: 20
                    Layout.alignment: Qt.AlignVCenter

                    property real dragVol: 0.0
                    readonly property real vol: masterDrag.active ? dragVol : (Pipewire.defaultAudioSink?.audio?.volume || 0)

                    WheelHandler {
                        onWheel: event => {
                            var sink = Pipewire.defaultAudioSink
                            if (!sink?.audio) return
                            var delta = event.angleDelta.y > 0 ? 1 : -1
                            var newVol = AudioConfig.clampVolume(sink.audio.volume + delta * AudioConfig.scrollStep / 100)
                            if (AudioConfig.unmuteOnVolumeChange && newVol > 0 && sink.audio.muted)
                                sink.audio.muted = false
                            sink.audio.volume = newVol
                        }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width; height: 6; radius: 3
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 0
                        width: Math.max(height, masterSliderTrack.vol * masterSliderTrack.width)
                        height: 6; radius: 3
                        color: (Pipewire.defaultAudioSink?.audio?.muted)
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
                            : Theme.accent
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 150 }
                        }
                    }

                    Rectangle {
                        id: masterThumb
                        z: 2
                        width: 6; height: 20; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        x: masterSliderTrack.vol * masterSliderTrack.width - 3
                        color: Theme.color2
                        scale: masterDrag.active ? 1.25 : 1
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 100 }
                        }

                        DragHandler {
                            id: masterDrag
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onActiveChanged: {
                                if (active && Pipewire.defaultAudioSink?.audio) {
                                    masterSliderTrack.dragVol = AudioConfig.clampVolume(Pipewire.defaultAudioSink.audio.volume)
                                }
                            }
                            onCentroidChanged: {
                                if (active && Pipewire.defaultAudioSink?.audio) {
                                    var localX = masterSliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                                    var rawVol = localX / masterSliderTrack.width
                                    var steppedVol = AudioConfig.clampVolume(rawVol)
                                    if (masterSliderTrack.dragVol !== steppedVol) {
                                        masterSliderTrack.dragVol = steppedVol
                                        if (AudioConfig.unmuteOnVolumeChange && steppedVol > 0 && Pipewire.defaultAudioSink.audio.muted)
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

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (mouse) => {
                            if (Pipewire.defaultAudioSink?.audio) {
                                var newVol = AudioConfig.clampVolume(mouse.x / masterSliderTrack.width)
                                if (AudioConfig.unmuteOnVolumeChange && newVol > 0 && Pipewire.defaultAudioSink.audio.muted)
                                    Pipewire.defaultAudioSink.audio.muted = false
                                Pipewire.defaultAudioSink.audio.volume = newVol
                            }
                        }
                    }
                }

                // Botón Mute Máster
                Rectangle {
                    width: 30; height: 30; radius: 7
                    clip: true
                    color: (Pipewire.defaultAudioSink?.audio?.muted)
                        ? Theme.accent
                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 150 }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 15; height: 15
                        source: Theme.iconsPath + (Pipewire.defaultAudioSink?.audio?.muted ? "audio-volume-muted.svg" : "audio-volume-high.svg")
                        sourceSize: Qt.size(15, 15)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: (Pipewire.defaultAudioSink?.audio?.muted) ? Theme.textOn(Theme.accent) : Theme.accent
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (Pipewire.defaultAudioSink?.audio) {
                                Pipewire.defaultAudioSink.audio.muted = !Pipewire.defaultAudioSink.audio.muted
                            }
                        }
                    }
                }
            }
        }

        // ── LISTA DE MEZCLAS POR APLICACIÓN (Reutilizando MixerEntry) ───────
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: appItemsCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: appItemsCol
                width: parent.width
                spacing: 8

                Repeater {
                    model: appLinkTracker.links

                    delegate: MixerEntry {
                        Layout.fillWidth: true
                        node: modelData.target
                        maxVol: AudioConfig.maxAppBoost
                        scrollStep: AudioConfig.scrollStep
                        applyUnmute: AudioConfig.unmuteOnVolumeChange
                        textColor: Theme.accent
                    }
                }
            }
        }

        // ── BOTÓN INFERIOR: [Gestionar volumen] ─────────────────────────────
        Rectangle {
            id: gestionBtn
            Layout.fillWidth: true
            height: 42
            radius: 12
            clip: true

            readonly property color btnBaseBg: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
            readonly property color btnContentColor: Theme.accent

            color: gestionMa.pressed
                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                : (gestionHov.containsMouse
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.25)
                    : btnBaseBg)

            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 120 }
            }

            RowLayout {
                anchors.centerIn: parent
                spacing: 6

                Image {
                    width: 14; height: 14
                    source: Theme.iconsPath + "settings.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: gestionBtn.btnContentColor
                    }
                }

                Text {
                    text: I18n.t("applets.volume.manage", "Gestionar volumen")
                    color: gestionBtn.btnContentColor
                    font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                }
            }

            HoverHandler { id: gestionHov }
            MouseArea {
                id: gestionMa
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    openConfigAudioProc.running = false
                    openConfigAudioProc.running = true
                }
            }
        }
    }
}
