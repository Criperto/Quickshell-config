import "."
import quickshell 1.0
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
    readonly property color contentTextColor: (panelRoot && panelRoot.contentTextColor !== undefined) ? panelRoot.contentTextColor : Theme.text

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
                color: Qt.rgba(1, 1, 1, 0.12)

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
                        colorizationColor: root.contentTextColor
                    }
                }

                Text {
                    text: I18n.t("applets.volume.title", "Audio")
                    color: root.contentTextColor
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
                color: Qt.rgba(1, 1, 1, 0.12)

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
                            colorizationColor: root.contentTextColor
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.nodeLabel(Pipewire.defaultAudioSink)
                        color: root.contentTextColor
                        font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                        elide: Text.ElideRight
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
                color: Qt.rgba(0, 0, 0, 0.20)

                Item {
                    id: highlightContainer
                    anchors.fill: parent
                    anchors.margins: 4

                    // pastilla de highlight deslizante animada
                    Rectangle {
                        id: sinkHighlight
                        z: 0
                        width: parent.width
                        height: root.activeSinkItemRef ? root.activeSinkItemRef.height : 0
                        radius: 10
                        color: root.contentTextColor
                        visible: root.activeSinkItemRef !== null

                        y: {
                            if (!root.activeSinkItemRef) return 0
                            var pt = root.activeSinkItemRef.mapToItem(highlightContainer, 0, 0)
                            return pt ? pt.y : 0
                        }

                        Behavior on y {
                            enabled: Theme.animationsEnabled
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
                                            colorizationColor: sinkItemDel.isCurrent ? root.activeVolColor : root.contentTextColor
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.nodeLabel(modelData)
                                        color: sinkItemDel.isCurrent ? root.activeVolColor : root.contentTextColor
                                        font { family: Theme.fontFamily; pixelSize: 12; bold: sinkItemDel.isCurrent }
                                        elide: Text.ElideRight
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

        // ── CONTROL MÁSTER DE VOLUMEN ──────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            height: 48
            radius: 12
            clip: true
            color: Qt.rgba(1, 1, 1, 0.10)

            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                spacing: 10

                Text {
                    text: Math.round(((Pipewire.defaultAudioSink?.audio?.volume) || 0) * 100) + "%"
                    color: root.contentTextColor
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

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width; height: 6; radius: 3
                        color: Qt.rgba(1, 1, 1, 0.20)
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 0
                        width: Math.max(6, masterSliderTrack.vol * masterSliderTrack.width)
                        height: 6; radius: 3
                        color: root.contentTextColor
                    }

                    Rectangle {
                        id: masterThumb
                        z: 2
                        width: 14; height: 14; radius: 7
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(masterSliderTrack.width - width, masterSliderTrack.vol * masterSliderTrack.width - 7))
                        color: root.contentTextColor

                        DragHandler {
                            id: masterDrag
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onActiveChanged: {
                                if (active && Pipewire.defaultAudioSink?.audio) {
                                    masterSliderTrack.dragVol = Pipewire.defaultAudioSink.audio.volume
                                }
                            }
                            onCentroidChanged: {
                                if (active && Pipewire.defaultAudioSink?.audio) {
                                    var localX = masterSliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                                    var newVol = AudioConfig.clampVolume(localX / masterSliderTrack.width)
                                    masterSliderTrack.dragVol = newVol
                                    if (AudioConfig.unmuteOnVolumeChange && newVol > 0 && Pipewire.defaultAudioSink.audio.muted) {
                                        Pipewire.defaultAudioSink.audio.muted = false
                                    }
                                    Pipewire.defaultAudioSink.audio.volume = newVol
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (mouse) => {
                            if (Pipewire.defaultAudioSink?.audio) {
                                var newVol = AudioConfig.clampVolume(mouse.x / masterSliderTrack.width)
                                if (AudioConfig.unmuteOnVolumeChange && newVol > 0 && Pipewire.defaultAudioSink.audio.muted) {
                                    Pipewire.defaultAudioSink.audio.muted = false
                                }
                                Pipewire.defaultAudioSink.audio.volume = newVol
                            }
                        }
                    }
                }

                // Botón Mute Máster
                Rectangle {
                    width: 32; height: 32; radius: 8
                    clip: true
                    color: Pipewire.defaultAudioSink?.audio?.muted ? root.contentTextColor : Qt.rgba(1, 1, 1, 0.14)

                    Image {
                        anchors.centerIn: parent
                        width: 16; height: 16
                        source: Theme.iconsPath + (Pipewire.defaultAudioSink?.audio?.muted ? "audio-volume-muted.svg" : "audio-volume-high.svg")
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Pipewire.defaultAudioSink?.audio?.muted ? root.activeVolColor : root.contentTextColor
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

        // ── LISTA DE MEZCLAS POR APLICACIÓN ────────────────────────────────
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

                    delegate: Rectangle {
                        required property var modelData
                        readonly property var appNode: modelData.target
                        visible: appNode !== null && appNode.audio !== undefined
                        Layout.fillWidth: true
                        height: visible ? 52 : 0
                        radius: 12
                        clip: true
                        color: Qt.rgba(1, 1, 1, 0.08)

                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Item {
                                    id: appNameClip
                                    Layout.fillWidth: true
                                    height: 16
                                    clip: true

                                    readonly property string appTitle: {
                                        if (!appNode) return ""
                                        const app = appNode.properties["application.name"] || appNode.description || appNode.name
                                        const media = appNode.properties["media.name"]
                                        return media ? (app + " - " + media) : app
                                    }

                                    readonly property bool overflows: appTitleText.implicitWidth > width
                                    readonly property real stride: appTitleText.implicitWidth + 32
                                    property real offset: 0

                                    SequentialAnimation on offset {
                                        running: appNameClip.overflows
                                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                        PauseAnimation { duration: 1500 }
                                        NumberAnimation { from: 0; to: -appNameClip.stride; duration: appNameClip.stride * 14; easing.type: Easing.Linear }
                                    }

                                    Text {
                                        id: appTitleText
                                        x: appNameClip.offset
                                        text: appNameClip.appTitle
                                        color: root.contentTextColor
                                        font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                                    }

                                    Text {
                                        x: appNameClip.offset + appNameClip.stride
                                        visible: appNameClip.overflows
                                        text: appTitleText.text
                                        color: appTitleText.color
                                        font: appTitleText.font
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: Math.round(((appNode?.audio?.volume) || 0) * 100) + "%"
                                        color: root.contentTextColor
                                        opacity: 0.7
                                        font { family: Theme.fontFamily; pixelSize: 11 }
                                        Layout.preferredWidth: 32
                                    }

                                    Item {
                                        id: appSliderTrack
                                        Layout.fillWidth: true
                                        height: 16
                                        Layout.alignment: Qt.AlignVCenter

                                        property real dragVol: 0.0
                                        readonly property real vol: appDrag.active ? dragVol : (appNode?.audio?.volume || 0)

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: parent.width; height: 4; radius: 2
                                            color: Qt.rgba(1, 1, 1, 0.16)
                                        }

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: 0
                                            width: Math.max(4, appSliderTrack.vol * appSliderTrack.width)
                                            height: 4; radius: 2
                                            color: root.contentTextColor
                                        }

                                        Rectangle {
                                            id: appThumb
                                            z: 2
                                            width: 10; height: 10; radius: 5
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: Math.max(0, Math.min(appSliderTrack.width - width, appSliderTrack.vol * appSliderTrack.width - 5))
                                            color: root.contentTextColor

                                            DragHandler {
                                                id: appDrag
                                                target: null
                                                xAxis.enabled: true; yAxis.enabled: false
                                                onActiveChanged: {
                                                    if (active && appNode?.audio) {
                                                        appSliderTrack.dragVol = appNode.audio.volume
                                                    }
                                                }
                                                onCentroidChanged: {
                                                    if (active && appNode?.audio) {
                                                        var localX = appSliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                                                        var newVol = AudioConfig.clampVolume(localX / appSliderTrack.width)
                                                        appSliderTrack.dragVol = newVol
                                                        if (AudioConfig.unmuteOnVolumeChange && newVol > 0 && appNode.audio.muted) {
                                                            appNode.audio.muted = false
                                                        }
                                                        appNode.audio.volume = newVol
                                                    }
                                                }
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: (mouse) => {
                                                if (appNode?.audio) {
                                                    var newVol = AudioConfig.clampVolume(mouse.x / appSliderTrack.width)
                                                    if (AudioConfig.unmuteOnVolumeChange && newVol > 0 && appNode.audio.muted) {
                                                        appNode.audio.muted = false
                                                    }
                                                    appNode.audio.volume = newVol
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Botón Mute por App
                            Rectangle {
                                width: 28; height: 28; radius: 7
                                clip: true
                                color: appNode?.audio?.muted ? root.contentTextColor : Qt.rgba(1, 1, 1, 0.12)

                                Image {
                                    anchors.centerIn: parent
                                    width: 14; height: 14
                                    source: Theme.iconsPath + (appNode?.audio?.muted ? "audio-volume-muted.svg" : "audio-volume-high.svg")
                                    sourceSize: Qt.size(14, 14)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: appNode?.audio?.muted ? root.activeVolColor : root.contentTextColor
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (appNode?.audio) {
                                            appNode.audio.muted = !appNode.audio.muted
                                        }
                                    }
                                }
                            }
                        }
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

            readonly property color btnBaseBg: root.contentTextColor
            readonly property color btnContentColor: root.activeVolColor

            color: gestionMa.pressed
                ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.max(0, btnBaseBg.hsvValue - 0.1), 0.95)
                : (gestionHov.containsMouse
                    ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.min(1, btnBaseBg.hsvValue + 0.08), 0.9)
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
