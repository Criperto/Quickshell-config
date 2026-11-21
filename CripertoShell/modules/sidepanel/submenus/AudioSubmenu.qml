import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Pipewire

Item {
    id: root
    property var panelRoot: null
    property var morphingCard: null
    readonly property color activeVolColor: (panelRoot && panelRoot.activeVolColor !== undefined) ? panelRoot.activeVolColor : Theme.surface
    readonly property color contentTextColor: morphingCard ? morphingCard.contentTextColor : Theme.textOn(activeVolColor)
    readonly property color contentMutedColor: Qt.rgba(contentTextColor.r, contentTextColor.g, contentTextColor.b, 0.72)
    readonly property color accentReadableColor: Theme.readableOn(Theme.accent, activeVolColor, 4.0)

    // Mantener nodos PipeWire vivos
    PwObjectTracker { objects: [ Pipewire.defaultAudioSink, Pipewire.defaultAudioSource ] }
    PwObjectTracker { objects: Pipewire.nodes.values }

    // Tracker de grupos de streams de audio conectados al sink por defecto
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

    // Función de resolución inteligente de íconos de salida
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

    // COMPONENTE DE MEZCLA DE AUDIO POR APLICACIÓN (MixerEntry embebido)
    component AudioMixerEntry: Item {
        id: mixerRoot
        required property PwNode node

        PwObjectTracker { objects: [ mixerRoot.node ] }

        PwNodePeakMonitor {
            id: peakMonitor
            node: mixerRoot.node
            enabled: root.visible
        }

        Layout.fillWidth: true
        implicitHeight: mixerRow.implicitHeight + 28

        Rectangle {
            anchors.fill: parent
            radius: 14
            clip: true
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
        }

        RowLayout {
            id: mixerRow
            anchors { fill: parent; leftMargin: 14; rightMargin: 14; topMargin: 14; bottomMargin: 14 }
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                // Nombre de la App / Media con Marquesina
                Item {
                    id: nameClip
                    Layout.fillWidth: true
                    implicitHeight: nameTextA.implicitHeight
                    clip: true

                    readonly property string nameText: {
                        if (!mixerRoot.node) return ""
                        const app = mixerRoot.node.properties["application.name"]
                            ?? (mixerRoot.node.description !== "" ? mixerRoot.node.description : mixerRoot.node.name)
                        const media = mixerRoot.node.properties["media.name"]
                        return (media !== undefined && media !== null) ? `${app} — ${media}` : (app ?? "")
                    }

                    readonly property bool overflows: nameTextA.implicitWidth > width
                    readonly property real gap: 32
                    readonly property real stride: nameTextA.implicitWidth + gap
                    property real offset: 0

                    onNameTextChanged: offset = 0
                    onWidthChanged: if (!overflows) offset = 0

                    SequentialAnimation on offset {
                        running: nameClip.overflows && Theme.animationsEnabled && root.visible
                        loops: Animation.Infinite
                        PauseAnimation { duration: 1500 }
                        NumberAnimation {
                            from: 0; to: -nameClip.stride
                            duration: nameClip.stride * 12
                            easing.type: Easing.Linear
                        }
                    }

                    Text {
                        id: nameTextA
                        x: nameClip.offset
                        text: nameClip.nameText
                        color: root.contentTextColor
                        font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily; bold: true }
                        opacity: (mixerRoot.node && mixerRoot.node.audio) ? (mixerRoot.node.audio.muted ? 0.45 : 1.0) : 1.0
                    }

                    Text {
                        x: nameClip.offset + nameClip.stride
                        visible: nameClip.overflows
                        text: nameTextA.text
                        color: nameTextA.color
                        font: nameTextA.font
                        opacity: nameTextA.opacity
                    }
                }

                // Subtítulo de ventana / nick
                Text {
                    id: windowTitleText
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: {
                        if (!mixerRoot.node) return ""
                        const nick = mixerRoot.node.properties["node.nick"]
                        const app  = mixerRoot.node.properties["application.name"] ?? mixerRoot.node.name
                        return (nick && nick !== "" && nick !== app) ? `— ${nick}` : ""
                    }
                    color: root.contentMutedColor
                    opacity: (mixerRoot.node && mixerRoot.node.audio && mixerRoot.node.audio.muted) ? 0.45 : 1.0
                    font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily }
                    elide: Text.ElideRight
                }

                // Slider y Porcentaje
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: (mixerRoot.node && mixerRoot.node.audio) ? `${Math.round(mixerRoot.node.audio.volume * 100)}%` : "0%"
                        color: root.contentMutedColor
                        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily; bold: true }
                        Layout.preferredWidth: 34
                    }

                    Item {
                        id: sliderTrack
                        Layout.fillWidth: true
                        height: 6
                        Layout.alignment: Qt.AlignVCenter

                        property real dragVol: 0.0
                        readonly property real vol: dragHandler.active ? dragVol : ((mixerRoot.node && mixerRoot.node.audio) ? mixerRoot.node.audio.volume : 0)
                        readonly property real displayRatio: Math.min(1, vol / Math.max(0.001, AudioConfig.maxAppBoost))

                        WheelHandler {
                            onWheel: event => {
                                if (!mixerRoot.node || !mixerRoot.node.audio) { event.accepted = false; return }
                                var delta = event.angleDelta.y > 0 ? 1 : -1
                                var newVol = AudioConfig.clampVolume(mixerRoot.node.audio.volume + delta * AudioConfig.scrollStep / 100, AudioConfig.maxAppBoost)
                                if (AudioConfig.unmuteOnVolumeChange && delta > 0 && mixerRoot.node.audio.muted)
                                    mixerRoot.node.audio.muted = false
                                mixerRoot.node.audio.volume = newVol
                            }
                        }

                        Rectangle {
                            anchors.fill: parent; radius: 3
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.2)
                        }

                        Rectangle {
                            id: volLimitBar
                            width: Math.max(height, sliderTrack.displayRatio * sliderTrack.width)
                            height: parent.height; radius: 3
                            color: (mixerRoot.node && mixerRoot.node.audio && mixerRoot.node.audio.muted)
                                   ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
                                   : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                ColorAnimation { duration: 150 }
                            }
                        }

                        Rectangle {
                            id: activityBar
                            width: {
                                if (!mixerRoot.node || !mixerRoot.node.audio || mixerRoot.node.audio.muted) return 0
                                return Math.min(volLimitBar.width, peakMonitor.peak * volLimitBar.width)
                            }
                            height: parent.height; radius: 3
                            color: Theme.accent
                            visible: mixerRoot.node.audio && !mixerRoot.node.audio.muted && peakMonitor.peak > 0.001

                            Behavior on width {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 80; easing.type: Easing.OutQuad }
                            }
                        }

                        Rectangle {
                            id: thumb
                            z: 1
                            width: 6; height: 18; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            x: sliderTrack.displayRatio * sliderTrack.width - 3
                            color: Theme.color2
                            scale: dragHandler.active ? 1.25 : 1

                            DragHandler {
                                id: dragHandler
                                target: null
                                xAxis.enabled: true; yAxis.enabled: false
                                onActiveChanged: {
                                    if (active && mixerRoot.node && mixerRoot.node.audio) {
                                        sliderTrack.dragVol = AudioConfig.clampVolume(mixerRoot.node.audio.volume, AudioConfig.maxAppBoost)
                                    }
                                }
                                onCentroidChanged: {
                                    if (active && mixerRoot.node && mixerRoot.node.audio) {
                                        var localX = sliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                                        var rawVol = (localX / sliderTrack.width) * AudioConfig.maxAppBoost
                                        var steppedVol = AudioConfig.clampVolume(rawVol, AudioConfig.maxAppBoost)
                                        if (sliderTrack.dragVol !== steppedVol) {
                                            sliderTrack.dragVol = steppedVol
                                            if (AudioConfig.unmuteOnVolumeChange && steppedVol > mixerRoot.node.audio.volume && mixerRoot.node.audio.muted)
                                                mixerRoot.node.audio.muted = false
                                            mixerRoot.node.audio.volume = steppedVol
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent; acceptedButtons: Qt.NoButton
                                cursorShape: Qt.SizeHorCursor
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (!mixerRoot.node || !mixerRoot.node.audio) return
                                var rawVol = (mouse.x / sliderTrack.width) * AudioConfig.maxAppBoost
                                var newVol = AudioConfig.clampVolume(rawVol, AudioConfig.maxAppBoost)
                                if (AudioConfig.unmuteOnVolumeChange && newVol > mixerRoot.node.audio.volume && mixerRoot.node.audio.muted)
                                    mixerRoot.node.audio.muted = false
                                mixerRoot.node.audio.volume = newVol
                            }
                        }
                    }
                }
            }

            // Botón Mute App
            Rectangle {
                width: 30; height: 30; radius: 7
                Layout.alignment: Qt.AlignVCenter
                clip: true
                color: (mixerRoot.node && mixerRoot.node.audio && mixerRoot.node.audio.muted)
                       ? Theme.accent
                       : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                Image {
                    anchors.centerIn: parent
                    source: (mixerRoot.node && mixerRoot.node.audio && mixerRoot.node.audio.muted)
                            ? Theme.iconsPath + "audio-volume-muted.svg"
                            : Theme.iconsPath + "audio-volume-medium.svg"
                    width: 15; height: 15
                    sourceSize: Qt.size(15, 15)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: (mixerRoot.node && mixerRoot.node.audio && mixerRoot.node.audio.muted) ? Theme.textOn(Theme.accent) : root.accentReadableColor
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (mixerRoot.node && mixerRoot.node.audio)
                            mixerRoot.node.audio.muted = !mixerRoot.node.audio.muted
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // ENCABEZADO: [chevron-left.svg] [Ícono + Título]
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                width: 32; height: 32; radius: 8
                clip: true
                color: Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.12)

                Image {
                    anchors.centerIn: parent
                    width: 18; height: 18
                    source: Theme.iconsPath + "chevron-left.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.contentTextColor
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
                        colorizationColor: root.accentReadableColor
                    }
                }

                Text {
                    text: I18n.t("applets.volume.title", "Audio")
                    color: root.contentTextColor
                    font { family: Theme.fontFamily; pixelSize: Math.round(15 * Theme.fontSizeScale); bold: true }
                }
            }
        }

        // SELECTOR DE SALIDA DE AUDIO UNIFICADO (Card Expandible)
        Rectangle {
            id: sinkSelectorCard
            Layout.fillWidth: true
            radius: 14
            clip: true
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)

            readonly property real collapsedHeight: 48
            readonly property real expandedHeight: 48 + 8 + sinkItemsCol.implicitHeight + 8

            implicitHeight: root.sinkMenuOpen ? expandedHeight : collapsedHeight

            Behavior on implicitHeight {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Encabezado (siempre visible, height 48)
                Item {
                    Layout.fillWidth: true
                    height: 48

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
                                colorizationColor: root.accentReadableColor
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
                                color: root.contentTextColor
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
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
                                colorizationColor: root.contentTextColor
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.sinkMenuOpen = !root.sinkMenuOpen
                    }
                }

                // Sección desplegable de opciones (dentro del mismo contenedor)
                Item {
                    id: dropdownContent
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    visible: opacity > 0
                    opacity: root.sinkMenuOpen ? 1 : 0

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 180 }
                    }

                    Item {
                        id: highlightContainer
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        anchors.bottomMargin: 6

                        // Pastilla de highlight deslizante animada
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
                                    height: 38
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
                                                colorizationColor: sinkItemDel.isCurrent ? Theme.textOn(Theme.accent) : root.contentTextColor
                                            }
                                        }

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
                                                color: sinkItemDel.isCurrent ? Theme.textOn(Theme.accent) : root.contentTextColor
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: sinkItemDel.isCurrent }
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
                                                Quickshell.execDetached(["pactl", "set-default-sink", modelData.name])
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
        }

        PwNodePeakMonitor {
            id: masterPeakMonitor
            node: Pipewire.defaultAudioSink
            enabled: root.visible
        }

        // CONTROL MÁSTER DE VOLUMEN (Basado en VolumeApplet.qml)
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
                    text: Math.round(((Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio ? Pipewire.defaultAudioSink.audio.volume : 0) || 0) * 100) + "%"
                    color: root.contentTextColor
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
                    Layout.preferredWidth: 40
                }

                Item {
                    id: masterSliderTrack
                    Layout.fillWidth: true
                    height: 20
                    Layout.alignment: Qt.AlignVCenter

                    property real dragVol: 0.0
                    readonly property real vol: masterDrag.active ? dragVol : (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio ? Pipewire.defaultAudioSink.audio.volume || 0 : 0)

                    WheelHandler {
                        onWheel: event => {
                            var sink = Pipewire.defaultAudioSink
                            if (!sink || !sink.audio) { event.accepted = false; return }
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
                        id: masterVolLimitBar
                        anchors.verticalCenter: parent.verticalCenter
                        x: 0
                        width: Math.max(height, masterSliderTrack.vol * masterSliderTrack.width)
                        height: 6; radius: 3
                        color: (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted)
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 150 }
                        }
                    }

                    Rectangle {
                        id: masterActivityBar
                        width: {
                            if (!Pipewire.defaultAudioSink || !Pipewire.defaultAudioSink.audio || Pipewire.defaultAudioSink.audio.muted) return 0
                            return Math.min(masterVolLimitBar.width, masterPeakMonitor.peak * masterVolLimitBar.width)
                        }
                        height: 6; anchors.verticalCenter: parent.verticalCenter; radius: 3
                        color: Theme.accent
                        visible: Boolean(Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && !Pipewire.defaultAudioSink.audio.muted && masterPeakMonitor.peak > 0.001)

                        Behavior on width {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 80; easing.type: Easing.OutQuad }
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
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 100 }
                        }

                        DragHandler {
                            id: masterDrag
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onActiveChanged: {
                                if (active && Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) {
                                    masterSliderTrack.dragVol = AudioConfig.clampVolume(Pipewire.defaultAudioSink.audio.volume)
                                }
                            }
                            onCentroidChanged: {
                                if (active && Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) {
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
                            if (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) {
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
                    color: (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted)
                        ? Theme.accent
                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 15; height: 15
                        source: Theme.iconsPath + ((Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted) ? "audio-volume-muted.svg" : "audio-volume-high.svg")
                        sourceSize: Qt.size(15, 15)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted) ? Theme.textOn(Theme.accent) : root.accentReadableColor
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) {
                                Pipewire.defaultAudioSink.audio.muted = !Pipewire.defaultAudioSink.audio.muted
                            }
                        }
                    }
                }
            }
        }

        // LISTA DE MEZCLAS POR APLICACIÓN (appLinkTracker.linkGroups)
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 6
            clip: true
            contentHeight: appItemsCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: appItemsCol
                width: parent.width
                spacing: 8

                Repeater {
                    model: appLinkTracker.linkGroups

                    delegate: AudioMixerEntry {
                        required property var modelData
                        node: modelData.source
                    }
                }
            }
        }

        // BOTÓN INFERIOR: [Gestionar volumen]
        Rectangle {
            id: gestionBtn
            Layout.fillWidth: true
            height: 42
            radius: 12
            clip: true

            readonly property color btnBaseBg: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
            readonly property color btnContentColor: Theme.readableOn(Theme.accent, root.activeVolColor, 4.5)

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
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
                }
            }

            HoverHandler { id: gestionHov }
            MouseArea {
                id: gestionMa
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    ConfigAppState.select("audio")
                }
            }
        }
    }
}
