// AudioManager.qml — Vista de control de audio para la Config App.
// Sección live (Pipewire): sink/source selectors, sliders, mute, apps.
// Sección prefs (AudioConfig): comportamiento, visibilidad, dispositivos.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import CripertoShell 1.0

Item {
    id: root

    property bool _destroyed: false
    Component.onDestruction: _destroyed = true

    // Mantener nodos PipeWire vivos
    PwObjectTracker {
        objects: Pipewire.nodes.values
    }

    // Tracker de apps conectadas al sink por defecto
    PwNodeLinkTracker {
        id: appLinkTracker
        node: Pipewire.defaultAudioSink
    }

    // Perfiles de tarjeta
    Process {
        id: listCardsProc
        command: ["pactl", "-f", "json", "list", "cards"]
        running: false
        property string _buf: ""
        stdout: SplitParser { onRead: line => listCardsProc._buf += line }
        onRunningChanged: {
            if (!running && _buf !== "") { root.parseCardsJson(_buf); _buf = "" }
        }
        Component.onDestruction: running = false
    }

    Process {
        id: setCardProfileProc
        property string cardName:    ""
        property string profileName: ""
        command: ["pactl", "set-card-profile", cardName, profileName]
        running: false
        onExited: (code) => {
            if (!root._destroyed && code === 0) {
                listCardsProc._buf = ""
                listCardsProc.running = true
            }
        }
        Component.onDestruction: running = false
    }

    // Listas de dispositivos
    readonly property var sinkList: Pipewire.nodes.values.filter(
        n => n.properties && n.properties["media.class"] === "Audio/Sink")
    readonly property var micList: Pipewire.nodes.values.filter(
        n => n.properties && n.properties["media.class"] === "Audio/Source")

    // Estado de dropdowns
    property bool sinkMenuOpen: false
    property bool micMenuOpen:  false

    // Estado perfiles de dispositivo
    property var allCards:      []
    property int openCardIndex: -1

    onSinkListChanged: {
        listCardsProc._buf = ""
        if (!listCardsProc.running) listCardsProc.running = true
    }

    Component.onCompleted: {
        listCardsProc.running = true
        if (ConfigAppState.autoScrollTo === "apps") autoScrollTimer.restart()
    }

    Timer {
        id: autoScrollTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (ConfigAppState.autoScrollTo !== "apps") return
            ConfigAppState.autoScrollTo = ""
            var target = appsSectionAnchor.y - 10
            if (target < 0) target = 0
            var maxY = Math.max(0, audioFlickable.contentHeight - audioFlickable.height)
            if (target > maxY) target = maxY
            if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                scrollToTarget.to = target
                scrollToTarget.restart()
            } else {
                scrollToTarget.stop()
                audioFlickable.contentY = target
            }
        }
    }

    NumberAnimation {
        id: scrollToTarget
        target: audioFlickable
        property: "contentY"
        duration: 250
        easing.type: Easing.OutCubic
    }

    function nodeLabel(node) {
        if (!node) return "—"
        var d = node.description
        return (d && d !== "") ? d : node.name
    }

    function parseCardsJson(jsonStr) {
        try {
            var cards = JSON.parse(jsonStr)
            var result = []
            for (var i = 0; i < cards.length; i++) {
                var c = cards[i]
                var keys = Object.keys(c.profiles || {})
                keys.sort(function(a, b) {
                    return (c.profiles[b].priority || 0) - (c.profiles[a].priority || 0)
                })
                var profiles = []
                for (var j = 0; j < keys.length; j++) {
                    var pid = keys[j]; var p = c.profiles[pid]
                    if (p.available === false || p.available === "no") continue
                    profiles.push({ id: pid, description: p.description || pid })
                }
                var desc = (c.properties && (c.properties["device.description"]
                            || c.properties["api.alsa.card.name"])) || c.name
                result.push({ name: c.name, description: desc,
                              activeProfile: c.active_profile, profiles: profiles })
            }
            root.allCards = result
        } catch(e) { console.log("[AudioManager] cards parse error:", e) }
    }

    // UI raíz
    Flickable {
        id: audioFlickable
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 20 - vbar.reservedSpace
            spacing: 0

            // Título
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 16
                spacing: 4
                Text {
                    text: I18n.t("config.audio.title", "Volumen")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.audio.subtitle", "Configuración de audio y mezclador")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            // Altavoces

            SettingsHeader { topSpacing: 0; bottomSpacing: 4; title: I18n.t("config.audio.speakers", "ALTAVOCES"); icon: "audio-volume-high.svg" }

            SettingsComboBox {
                currentValue: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.name : ""
                placeholder: root.nodeLabel(Pipewire.defaultAudioSink)
                options: root.sinkList.map(d => ({ value: d.name, label: root.nodeLabel(d) }))
                menuOpen: root.sinkMenuOpen
                onMenuOpenChanged: root.sinkMenuOpen = menuOpen
                onSelected: val => {
                    Quickshell.execDetached(["pactl", "set-default-sink", String(val)])
                }
            }

            Item { Layout.fillWidth: true; height: 8 }

            // Slider volumen sink + botón mute
            RowLayout {
                Layout.fillWidth: true
                height: 36; spacing: 8

                Text {
                    text: (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio)
                        ? Math.round(Pipewire.defaultAudioSink.audio.volume * 100) + "%" : "0%"
                    color: Theme.text; opacity: 0.55
                    font { pixelSize: 10; family: Theme.fontFamily }
                    Layout.preferredWidth: 32
                }

                Item {
                    id: sinkSliderTrack
                    Layout.fillWidth: true; height: 20
                    Layout.alignment: Qt.AlignVCenter

                    property real dragVol: 0.0
                    readonly property real vol:
                        sinkDrag.active ? dragVol : ((Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) ? Pipewire.defaultAudioSink.audio.volume : 0)
                    readonly property bool muted:
                        (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) ? Pipewire.defaultAudioSink.audio.muted : false

                    Rectangle {
                        width: parent.width; height: 6
                        anchors.verticalCenter: parent.verticalCenter; radius: 3
                        color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                    }
                    Rectangle {
                        width: Math.max(6, sinkSliderTrack.vol * sinkSliderTrack.width)
                        height: 6; anchors.verticalCenter: parent.verticalCenter; radius: 3
                        color: sinkSliderTrack.muted
                            ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.30)
                            : Theme.accent
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 150 } }
                    }
                    Rectangle {
                        id: sinkThumb
                        width: 8; height: 18; radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        x: sinkSliderTrack.vol * sinkSliderTrack.width - 4
                        color: Theme.color2
                        scale: sinkDrag.active ? 1.3 : (hSink.hovered ? 1.15 : 1.0)
                        Behavior on scale {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                             NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                        HoverHandler { id: hSink }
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
                                if (!active || !Pipewire.defaultAudioSink || !Pipewire.defaultAudioSink.audio) return
                                var localX = sinkSliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                                var rawVol = localX / sinkSliderTrack.width
                                var steppedVol = AudioConfig.clampVolume(rawVol)
                                if (sinkSliderTrack.dragVol !== steppedVol) {
                                    sinkSliderTrack.dragVol = steppedVol
                                    if (AudioConfig.unmuteOnVolumeChange && steppedVol > 0
                                            && Pipewire.defaultAudioSink.audio.muted)
                                        Pipewire.defaultAudioSink.audio.muted = false
                                    if (Pipewire.defaultAudioSink.audio.volume !== steppedVol)
                                        Pipewire.defaultAudioSink.audio.volume = steppedVol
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
                            if (!Pipewire.defaultAudioSink || !Pipewire.defaultAudioSink.audio) return
                            var newVol = AudioConfig.clampVolume(mouse.x / sinkSliderTrack.width)
                            if (AudioConfig.unmuteOnVolumeChange && newVol > 0
                                    && Pipewire.defaultAudioSink.audio.muted)
                                Pipewire.defaultAudioSink.audio.muted = false
                            Pipewire.defaultAudioSink.audio.volume = newVol
                        }
                    }
                }

                Rectangle {
                    width: 32; height: 32; radius: 7
                    Layout.alignment: Qt.AlignVCenter

                    readonly property bool muted:
                        (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) ? Pipewire.defaultAudioSink.audio.muted : false

                    color: muted
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                        : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                                  Math.min(1, Theme.surface.hsvValue + 0.15), 0.6)
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                         ColorAnimation { duration: 150 } }

                    Image {
                        anchors.centerIn: parent
                        width: 16; height: 16; sourceSize: Qt.size(16, 16)
                        source: parent.muted
                            ? Theme.iconsPath + "audio-volume-muted.svg"
                            : Theme.iconsPath + "audio-volume-medium.svg"
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0; colorizationColor: Theme.text
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var sk = Pipewire.defaultAudioSink
                            if (sk && sk.audio) sk.audio.muted = !sk.audio.muted
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true; height: 20 }
            SettingsHeader { lineOnly: true; lineAlpha: 0.10; topSpacing: 0; bottomSpacing: 0 }
            Item { Layout.fillWidth: true; height: 20 }

            // Micrófono

            SettingsHeader { topSpacing: 0; bottomSpacing: 4; title: I18n.t("config.audio.microphone", "MICRÓFONO"); icon: "microphone.svg" }

            SettingsComboBox {
                currentValue: Pipewire.defaultAudioSource ? Pipewire.defaultAudioSource.name : ""
                placeholder: root.nodeLabel(Pipewire.defaultAudioSource)
                options: root.micList.map(d => ({ value: d.name, label: root.nodeLabel(d) }))
                menuOpen: root.micMenuOpen
                onMenuOpenChanged: root.micMenuOpen = menuOpen
                onSelected: val => {
                    Quickshell.execDetached(["pactl", "set-default-source", String(val)])
                }
            }

            Item { Layout.fillWidth: true; height: 8 }

            // Slider volumen source + botón mute
            RowLayout {
                Layout.fillWidth: true
                height: 36; spacing: 8

                Text {
                    text: (Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio)
                        ? Math.round(Pipewire.defaultAudioSource.audio.volume * 100) + "%" : "0%"
                    color: Theme.text; opacity: 0.55
                    font { pixelSize: 10; family: Theme.fontFamily }
                    Layout.preferredWidth: 32
                }

                Item {
                    id: micSliderTrack
                    Layout.fillWidth: true; height: 20
                    Layout.alignment: Qt.AlignVCenter

                    property real dragVol: 0.0
                    readonly property real vol:
                        micDrag.active ? dragVol : ((Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio) ? Pipewire.defaultAudioSource.audio.volume : 0)
                    readonly property bool muted:
                        (Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio) ? Pipewire.defaultAudioSource.audio.muted : false

                    Rectangle {
                        width: parent.width; height: 6
                        anchors.verticalCenter: parent.verticalCenter; radius: 3
                        color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                    }
                    Rectangle {
                        width: Math.max(6, micSliderTrack.vol * micSliderTrack.width)
                        height: 6; anchors.verticalCenter: parent.verticalCenter; radius: 3
                        color: micSliderTrack.muted
                            ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.30)
                            : Theme.accent
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 150 } }
                    }
                    Rectangle {
                        id: micThumb
                        width: 8; height: 18; radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        x: micSliderTrack.vol * micSliderTrack.width - 4
                        color: Theme.color2
                        scale: micDrag.active ? 1.3 : (hMic.hovered ? 1.15 : 1.0)
                        Behavior on scale {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                             NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                        HoverHandler { id: hMic }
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
                                if (!active || !Pipewire.defaultAudioSource || !Pipewire.defaultAudioSource.audio) return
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
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: Qt.SizeHorCursor
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: (mouse) => {
                            if (Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio)
                                Pipewire.defaultAudioSource.audio.volume =
                                    AudioConfig.clampVolume(mouse.x / micSliderTrack.width)
                        }
                    }
                }

                Rectangle {
                    width: 32; height: 32; radius: 7
                    Layout.alignment: Qt.AlignVCenter

                    readonly property bool muted:
                        (Pipewire.defaultAudioSource && Pipewire.defaultAudioSource.audio) ? Pipewire.defaultAudioSource.audio.muted : false

                    color: muted
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                        : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                                  Math.min(1, Theme.surface.hsvValue + 0.15), 0.6)
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                         ColorAnimation { duration: 150 } }

                    Image {
                        anchors.centerIn: parent
                        width: 16; height: 16; sourceSize: Qt.size(16, 16)
                        source: parent.muted
                            ? Theme.iconsPath + "microphone-off.svg"
                            : Theme.iconsPath + "microphone.svg"
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0; colorizationColor: Theme.text
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var src = Pipewire.defaultAudioSource
                            if (src && src.audio) src.audio.muted = !src.audio.muted
                        }
                    }
                }
            }

            // APLICACIONES (dinámico, oculto si showAppSliders = false)

            Item {
                Layout.fillWidth: true
                height: (appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders) ? 20 : 0
            }
            SettingsHeader {
                id: appsSectionAnchor
                lineOnly: true; lineAlpha: 0.10; topSpacing: 0; bottomSpacing: 0
                visible: appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders
            }
            Item {
                Layout.fillWidth: true
                height: (appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders) ? 16 : 0
            }

            SettingsHeader {
                topSpacing: 0; bottomSpacing: 4
                title: I18n.t("config.audio.applications", "APLICACIONES"); icon: "audio-volume-medium.svg"
                visible: appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders
            }

            Repeater {
                model: AudioConfig.showAppSliders ? appLinkTracker.linkGroups : []

                delegate: Item {
                    required property PwLinkGroup modelData
                    required property int index

                    readonly property PwNode appNode: modelData.source
                    readonly property bool appMuted: (appNode && appNode.audio) ? appNode.audio.muted : false
                    property real dragVol: 0.0
                    readonly property real appVol:   appDragH.active ? dragVol : ((appNode && appNode.audio) ? appNode.audio.volume : 0)

                    Layout.fillWidth: true
                    height: 70

                    PwObjectTracker { objects: [ appNode ] }

                    PwNodePeakMonitor {
                        id: appPeakMonitor
                        node: appNode
                        enabled: root.visible && (root.Window.window ? root.Window.window.visible : false)
                    }

                    Item {
                        id: appNameClip
                        x: 0; y: 0
                        width: parent.width - 50
                        height: appNameTextA.implicitHeight
                        clip: true

                        readonly property string nameText: {
                            if (!appNode) return ""
                            var n = appNode.properties["application.name"]
                            if (!n || n === "undefined")
                                n = appNode.description !== "" ? appNode.description : appNode.name
                            var media = appNode.properties["media.name"]
                            return (media !== undefined && media !== null) ? (n + " — " + media) : (n || "")
                        }

                        readonly property bool overflows: appNameTextA.implicitWidth > width
                        readonly property real gap:    32
                        readonly property real stride: appNameTextA.implicitWidth + gap
                        property real offset: 0

                        onNameTextChanged: offset = 0
                        onWidthChanged:    if (!overflows) offset = 0

                        SequentialAnimation on offset {
                            running: appNameClip.overflows && root.visible && (root.Window.window ? root.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            loops: Animation.Infinite
                            PauseAnimation { duration: 1500 }
                            NumberAnimation {
                                from: 0; to: -appNameClip.stride
                                duration: appNameClip.stride * 12
                                easing.type: Easing.Linear
                            }
                        }

                        Text {
                            id: appNameTextA
                            x: appNameClip.offset
                            text: appNameClip.nameText
                            color: Theme.text
                            opacity: appMuted ? 0.35 : 0.65
                            font { pixelSize: 12; bold: true; family: Theme.fontFamily; letterSpacing: 0.5 }
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 150 } }
                        }

                        Text {
                            x: appNameClip.offset + appNameClip.stride
                            visible: appNameClip.overflows
                            text:    appNameTextA.text
                            color:   appNameTextA.color
                            font:    appNameTextA.font
                            opacity: appNameTextA.opacity
                        }
                    }

                    RowLayout {
                        x: 0; y: 22
                        width: parent.width; height: 36; spacing: 8

                        Text {
                            text: Math.round(appVol * 100) + "%"
                            color: Theme.text; opacity: 0.55
                            font { pixelSize: 10; family: Theme.fontFamily }
                            Layout.preferredWidth: 32
                        }

                        Item {
                            id: appSliderTrack
                            Layout.fillWidth: true; height: 20
                            Layout.alignment: Qt.AlignVCenter

                            readonly property real displayRatio: Math.min(1, appVol / Math.max(0.001, AudioConfig.maxAppBoost))

                            Rectangle {
                                width: parent.width; height: 6
                                anchors.verticalCenter: parent.verticalCenter; radius: 3
                                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                            }
                            Rectangle {
                                id: appVolLimitBar
                                width: Math.max(6, appSliderTrack.displayRatio * appSliderTrack.width)
                                height: 6; anchors.verticalCenter: parent.verticalCenter; radius: 3
                                color: appMuted
                                    ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.30)
                                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 150 } }
                            }
                            Rectangle {
                                id: appActivityBar
                                width: {
                                    if (!appNode || !appNode.audio || appMuted) return 0
                                    return Math.min(appVolLimitBar.width, appPeakMonitor.peak * appVolLimitBar.width)
                                }
                                height: 6; anchors.verticalCenter: parent.verticalCenter; radius: 3
                                color: Theme.accent
                                visible: !appMuted && appPeakMonitor.peak > 0.001

                                Behavior on width {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 80; easing.type: Easing.OutQuad }
                                }
                            }
                            Rectangle {
                                id: appThumb
                                width: 8; height: 18; radius: 4
                                anchors.verticalCenter: parent.verticalCenter
                                x: appSliderTrack.displayRatio * appSliderTrack.width - 4
                                color: Theme.color2
                                scale: appDragH.active ? 1.3 : (hApp.hovered ? 1.15 : 1.0)
                                Behavior on scale {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                     NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                                HoverHandler { id: hApp }
                                DragHandler {
                                    id: appDragH
                                    target: null
                                    xAxis.enabled: true; yAxis.enabled: false
                                    onActiveChanged: {
                                        if (active) {
                                            dragVol = (appNode && appNode.audio) ? AudioConfig.clampVolume(appNode.audio.volume, AudioConfig.maxAppBoost) : 0
                                        }
                                    }
                                    onCentroidChanged: {
                                        if (!active || !appNode || !appNode.audio) return
                                        var localX = appSliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                                        var rawVol = (localX / appSliderTrack.width) * AudioConfig.maxAppBoost
                                        var steppedVol = AudioConfig.clampVolume(rawVol, AudioConfig.maxAppBoost)
                                        if (dragVol !== steppedVol) {
                                            dragVol = steppedVol
                                            if (appNode.audio.volume !== steppedVol)
                                                appNode.audio.volume = steppedVol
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
                                    if (appNode && appNode.audio) {
                                        var rawVol = (mouse.x / appSliderTrack.width) * AudioConfig.maxAppBoost
                                        appNode.audio.volume = AudioConfig.clampVolume(rawVol, AudioConfig.maxAppBoost)
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: 32; height: 32; radius: 7
                            Layout.alignment: Qt.AlignVCenter
                            color: appMuted
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                                : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                                          Math.min(1, Theme.surface.hsvValue + 0.15), 0.6)
                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 150 } }

                            Image {
                                anchors.centerIn: parent
                                width: 16; height: 16; sourceSize: Qt.size(16, 16)
                                source: appMuted
                                    ? Theme.iconsPath + "audio-volume-muted.svg"
                                    : Theme.iconsPath + "audio-volume-medium.svg"
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0; colorizationColor: Theme.text
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (appNode && appNode.audio) appNode.audio.muted = !appNode.audio.muted
                                }
                            }
                        }
                    }
                }
            }

            // Perfiles de dispositivo

            Item { Layout.fillWidth: true; height: 20 }
            SettingsHeader { lineOnly: true; lineAlpha: 0.10; topSpacing: 0; bottomSpacing: 0 }
            Item { Layout.fillWidth: true; height: 16 }

            SettingsHeader { topSpacing: 0; bottomSpacing: 4; title: I18n.t("config.audio.device_profiles", "PERFILES DE DISPOSITIVO"); icon: "settings.svg" }

            Repeater {
                model: root.allCards

                delegate: SettingsComboBox {
                    id: cardCombo
                    required property var modelData
                    required property int index

                    Layout.bottomMargin: 6
                    currentValue: modelData.activeProfile
                    displayTitle: (modelData && modelData.description) ? modelData.description : ""
                    placeholder: modelData ? modelData.description : ""
                    subtitle: {
                        if (!modelData || !modelData.profiles) return ""
                        for (var i = 0; i < modelData.profiles.length; i++) {
                            if (modelData.profiles[i].id === modelData.activeProfile)
                                return modelData.profiles[i].description
                        }
                        return modelData.activeProfile || ""
                    }
                    options: (modelData && modelData.profiles)
                        ? modelData.profiles.map(p => ({ value: p.id, label: p.description }))
                        : []
                    menuOpen: root.openCardIndex === index
                    onMenuOpenChanged: {
                        if (menuOpen) root.openCardIndex = index
                        else if (root.openCardIndex === index) root.openCardIndex = -1
                    }
                    onSelected: val => {
                        if (String(val) !== modelData.activeProfile) {
                            setCardProfileProc.cardName = modelData.name
                            setCardProfileProc.profileName = String(val)
                            setCardProfileProc.running = true
                        }
                    }
                }
            }

            // Preferencias

            Item { Layout.fillWidth: true; height: 20 }
            SettingsHeader { lineOnly: true; lineAlpha: 0.10; topSpacing: 0; bottomSpacing: 0 }
            Item { Layout.fillWidth: true; height: 20 }

            SettingsHeader { topSpacing: 0; bottomSpacing: 4; title: I18n.t("config.audio.preferences", "PREFERENCES"); icon: "settings.svg" }

            SettingsSlider {
                title: I18n.t("config.audio.scroll_step", "Scroll step (%)")
                comment: I18n.t("config.audio.scroll_step_comment", "Volume increment per wheel tick or arrow key")
                value: AudioConfig.scrollStep
                minVal: 1; maxVal: 20; isInt: true
                onMoved: v => AudioConfig.scrollStep = Math.round(v)
                Layout.fillWidth: true
            }

            Item { Layout.fillWidth: true; height: 14 }

            SettingsSlider {
                title: I18n.t("config.audio.max_boost", "Max per-app boost")
                comment: I18n.t("config.audio.max_boost_help", "Upper volume bound per app (1.5 = 150%)")
                value: AudioConfig.maxAppBoost
                minVal: 1.0; maxVal: 2.0; isInt: false
                onMoved: v => AudioConfig.maxAppBoost = v
                Layout.fillWidth: true
            }

            Item {
                Layout.fillWidth: true
                height: AudioConfig.osdEnabled ? 14 : 0
                visible: AudioConfig.osdEnabled
            }

            SettingsSpinBox {
                visible: AudioConfig.osdEnabled
                title: I18n.t("config.audio.osd_duration_label", "DURACIÓN OSD (MS)")
                comment: I18n.t("config.audio.osd_duration_help", "Tiempo que permanece visible el OSD de volumen (500–5000)")
                value: AudioConfig.osdDuration
                minVal: 500
                maxVal: 5000
                stepVal: 100
                contextMenu: sharedContextMenu
                onValChanged: v => { AudioConfig.osdDuration = v }
                Layout.fillWidth: true
            }

            Item { Layout.fillWidth: true; height: 14 }

            SettingsRow {
                title: AudioConfig.useConfigAppForMixer ? I18n.t("config.audio.open_mixer_config", "Abrir mixer en la configuración") : I18n.t("config.audio.open_mixer_panel", "Abrir mixer en el panel")
                comment: I18n.t("config.audio.open_mixer_help", "Abre el mixer en esta pantalla; si está desactivado, abre el panel lateral")
                SettingsSwitch {
                    checked: AudioConfig.useConfigAppForMixer
                    onToggled: AudioConfig.useConfigAppForMixer = !AudioConfig.useConfigAppForMixer
                }
            }

            Item { Layout.fillWidth: true; height: 8 }

            SettingsRow {
                title: I18n.t("config.audio.auto_unmute", "Auto-unmute al subir volumen")
                comment: I18n.t("config.audio.auto_unmute_help", "Quita el silencio automáticamente al aumentar el volumen")
                SettingsSwitch {
                    checked: AudioConfig.unmuteOnVolumeChange
                    onToggled: AudioConfig.unmuteOnVolumeChange = !AudioConfig.unmuteOnVolumeChange
                }
            }

            Item { Layout.fillWidth: true; height: 8 }

            SettingsRow {
                title: I18n.t("config.audio.show_app_sliders", "Mostrar sliders por aplicación")
                comment: I18n.t("config.audio.show_app_sliders_help", "Controles individuales para cada app reproduciendo audio")
                SettingsSwitch {
                    checked: AudioConfig.showAppSliders
                    onToggled: AudioConfig.showAppSliders = !AudioConfig.showAppSliders
                }
            }

            Item { Layout.fillWidth: true; height: 8 }

            SettingsRow {
                title: I18n.t("config.audio.osd_enabled", "OSD de volumen activo")
                comment: I18n.t("config.audio.osd_enabled_help", "Indicador en pantalla al cambiar volumen con teclas de medios")
                SettingsSwitch {
                    checked: AudioConfig.osdEnabled
                    onToggled: AudioConfig.osdEnabled = !AudioConfig.osdEnabled
                }
            }

            Item { Layout.fillWidth: true; height: 8 }

            SettingsRow {
                title: I18n.t("config.audio.lyrics_enabled", "Letras sincronizadas")
                comment: I18n.t("config.audio.lyrics_enabled_help", "Busca letras en LRCLIB al reproducir música con portada")
                SettingsSwitch {
                    checked: LyricsService.enabled
                    onToggled: LyricsService.enabled = !LyricsService.enabled
                }
            }

            Item { Layout.fillWidth: true; height: 20 }

            // Botón restaurar defaults
            RowLayout {
                Layout.fillWidth: true

                Item { Layout.fillWidth: true }

                SettingsActionButton {
                    text: I18n.t("config.audio.restore_defaults", "Restaurar valores por defecto")
                    btnColor: Theme.warning
                    implicitHeight: 32
                    fontSize: Theme.fontSizeBody
                    onClicked: {
                        AudioConfig.scrollStep           = 5
                        AudioConfig.maxAppBoost          = 1.0
                        AudioConfig.useConfigAppForMixer = true
                        AudioConfig.unmuteOnVolumeChange = true
                        AudioConfig.showAppSliders       = true
                        AudioConfig.osdEnabled           = true
                        AudioConfig.osdDuration          = 2000
                        LyricsService.enabled            = false
                    }
                }
            }

            Item { Layout.fillWidth: true; height: 8 }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
