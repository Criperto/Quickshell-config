import ".."
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    // Viven en el Scope raíz — no se destruyen al cerrar el popup
    Process {
        id: setDefaultSinkProc

        property string sinkName: ""

        command: ["pactl", "set-default-sink", sinkName]
        running: false
    }

    Timer {
        id: closeTimer

        interval: 100
        repeat: false
        onTriggered: AppletManager.close()
    }

    AppletPopup {
        id: popup
        appletName: "volume"


        contentComponent: Component {
            Item {
                id: volumeCardContainer
                width: volumeCard.width
                height: volumeCard.height

                PwObjectTracker {
                    objects: [Pipewire.defaultAudioSink]
                }

                PwObjectTracker {
                    objects: Pipewire.nodes.values
                }

                PwNodeLinkTracker {
                    id: appLinkTracker
                    node: Pipewire.defaultAudioSink
                }

                // ── Tarjeta principal (hijo de morphBg, clippeada por él) ──────
                ClippingRectangle {
                    id: volumeCard


                    property bool sinkMenuOpen: false
                    property bool sinkMenuVisible: false // se activa DESPUÉS de que el fondo expandió

                    function sinkLabel(sink) {
                        if (!sink)
                            return "";

                        var d = sink.description;
                        return (d && d !== "") ? d : sink.name;
                    }

                    width: 320
                    height: cardCol.implicitHeight + 24
                    //Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    radius: 16
                    color: "transparent"
                    onSinkMenuOpenChanged: {
                        if (sinkMenuOpen)
                            contentDelayTimer.restart();
                        else
                            sinkMenuVisible = false;
                    }
                    Component.onCompleted: {
                        AppletManager.cardWidth = width;
                        AppletManager.cardHeight = height;
                    }
                    onWidthChanged: AppletManager.cardWidth = width
                    onHeightChanged: AppletManager.cardHeight = height

                    Timer {
                        id: contentDelayTimer

                        interval: 260 // igual al Behavior on width/height de morphBg
                        repeat: false
                        onTriggered: volumeCard.sinkMenuVisible = true
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                        }
                    }

                    ColumnLayout {
                        id: cardCol

                        spacing: 8

                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                            topMargin: 12
                            leftMargin: 12
                            rightMargin: 12
                        }

                        // ── Slider de volumen del sink ────────────────────────────
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: sinkRow.implicitHeight

                            RowLayout {
                                id: sinkRow

                                spacing: 10

                                anchors {
                                    left: parent.left
                                    right: parent.right
                                }

                                Image {
                                    width: 20
                                    height: 20
                                    Layout.alignment: Qt.AlignVCenter
                                    sourceSize: Qt.size(20, 20)
                                    source: {
                                        var sink = Pipewire.defaultAudioSink;
                                        if (!sink || !sink.audio)
                                            return Theme.iconsPath + "audio-volume-high.svg";

                                        var v = sink.audio.volume;
                                        if (sink.audio.muted || v <= 0)
                                            return Theme.iconsPath + "audio-volume-muted.svg";

                                        if (v <= 0.33)
                                            return Theme.iconsPath + "audio-volume-low.svg";

                                        if (v <= 0.66)
                                            return Theme.iconsPath + "audio-volume-medium.svg";

                                        return Theme.iconsPath + "audio-volume-high.svg";
                                    }
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.accent
                                    }

                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 4

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: {
                                                var sink = Pipewire.defaultAudioSink;
                                                if (!sink || !sink.audio)
                                                    return "0%";

                                                return Math.round(sink.audio.volume * 100) + "%";
                                            }
                                            color: Theme.text
                                            opacity: 0.55
                                            Layout.preferredWidth: 34

                                            font {
                                                family: Theme.fontFamily
                                                pixelSize: 11
                                            }

                                        }

                                        Item {
                                            id: sliderTrack

                                            property real dragVol: 0.0
                                            readonly property real vol: dragHandler.active ? dragVol : ((Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) ? Pipewire.defaultAudioSink.audio.volume : 0)

                                            Layout.fillWidth: true
                                            height: 6
                                            Layout.alignment: Qt.AlignVCenter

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
                                                anchors.fill: parent
                                                radius: 3
                                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                            }

                                            Rectangle {
                                                width: Math.max(height, sliderTrack.vol * sliderTrack.width)
                                                height: parent.height
                                                radius: 3
                                                color: {
                                                    var sink = Pipewire.defaultAudioSink;
                                                    return (sink && sink.audio && sink.audio.muted) ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3) : Theme.accent;
                                                }

                                                Behavior on color {
                                                    enabled: Theme.animationsEnabled
                                                    
                                                    ColorAnimation {
                                                        duration: 150
                                                    }

                                                }

                                            }

                                            Rectangle {
                                                id: thumb
                                                z: 1
                                                width: 6
                                                height: 20
                                                radius: 3
                                                anchors.verticalCenter: parent.verticalCenter
                                                x: sliderTrack.vol * sliderTrack.width - 3
                                                color: Theme.color2
                                                scale: dragHandler.active ? 1.25 : 1

                                                DragHandler {
                                                    id: dragHandler

                                                    target: null
                                                    xAxis.enabled: true
                                                    yAxis.enabled: false
                                                    onActiveChanged: {
                                                        if (active) {
                                                            var sink = Pipewire.defaultAudioSink;
                                                            sliderTrack.dragVol = (sink && sink.audio) ? AudioConfig.clampVolume(sink.audio.volume) : 0;
                                                        }
                                                    }
                                                    onCentroidChanged: {
                                                        if (active) {
                                                            var sink = Pipewire.defaultAudioSink;
                                                            if (sink && sink.audio) {
                                                                var localX = sliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x;
                                                                var rawVol = localX / sliderTrack.width;
                                                                var steppedVol = AudioConfig.clampVolume(rawVol);
                                                                if (sliderTrack.dragVol !== steppedVol) {
                                                                    sliderTrack.dragVol = steppedVol;
                                                                    if (AudioConfig.unmuteOnVolumeChange && steppedVol > 0 && sink.audio.muted)
                                                                        sink.audio.muted = false;
                                                                    if (sink.audio.volume !== steppedVol)
                                                                        sink.audio.volume = steppedVol;
                                                                }
                                                            }
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    acceptedButtons: Qt.NoButton
                                                    cursorShape: Qt.SizeHorCursor
                                                }

                                                Behavior on scale {
                                                    enabled: Theme.animationsEnabled
                                                    
                                                    NumberAnimation {
                                                        duration: 100
                                                    }

                                                }

                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: (mouse) => {
                                                    var sink = Pipewire.defaultAudioSink;
                                                    if (sink && sink.audio) {
                                                        var newVol = AudioConfig.clampVolume(mouse.x / sliderTrack.width);
                                                        if (AudioConfig.unmuteOnVolumeChange && newVol > 0 && sink.audio.muted)
                                                            sink.audio.muted = false;
                                                        sink.audio.volume = newVol;
                                                    }
                                                }
                                            }

                                        }

                                    }

                                }

                                // Botón mute
                                Rectangle {
                                    width: 30
                                    height: 30
                                    radius: 7
                                    Layout.alignment: Qt.AlignVCenter
                                    color: {
                                        var sink = Pipewire.defaultAudioSink;
                                        return (sink && sink.audio && sink.audio.muted) ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85) : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.18), 0.7);
                                    }

                                    Image {
                                        anchors.centerIn: parent
                                        width: 15
                                        height: 15
                                        sourceSize: Qt.size(15, 15)
                                        source: {
                                            var sink = Pipewire.defaultAudioSink;
                                            return (sink && sink.audio && sink.audio.muted) ? Theme.iconsPath + "audio-volume-muted.svg" : Theme.iconsPath + "audio-volume-medium.svg";
                                        }
                                        layer.enabled: true

                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: Theme.text
                                        }

                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    TapHandler {
                                        onTapped: {
                                            var sink = Pipewire.defaultAudioSink;
                                            if (sink && sink.audio)
                                                sink.audio.muted = !sink.audio.muted;

                                        }
                                    }

                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                        
                                        ColorAnimation {
                                            duration: 150
                                        }

                                    }

                                }

                            }

                        }

                        // ── Separador ─────────────────────────────────────────────
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                        }

                        // ── Apps container (height animado) ──────────────────────
                        Item {
                            id: appsContainer

                            Layout.fillWidth: true
                            Layout.preferredHeight: 0
                            clip: true

                            ColumnLayout {
                                id: appsCol

                                width: parent.width
                                spacing: 4

                                Repeater {
                                    model: appLinkTracker.linkGroups
                                    delegate: MixerEntry {
                                        required property var modelData

                                        Layout.fillWidth: true
                                        node: modelData.source
                                        scrollStep: AudioConfig.scrollStep
                                        maxVol: AudioConfig.maxAppBoost
                                        applyUnmute: AudioConfig.unmuteOnVolumeChange
                                        monitorActive: popup.active
                                    }
                                }

                            }

                            Behavior on Layout.preferredHeight {
                                enabled: Theme.animationsEnabled
                                
                                NumberAnimation {
                                    duration: 220
                                    easing.type: Easing.OutCubic
                                }

                            }

                            states: State {
                                name: "open"
                                when: appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders

                                PropertyChanges {
                                    target: appsContainer
                                    Layout.preferredHeight: appsCol.implicitHeight
                                }

                            }

                        }

                        // ── Separador apps/botón (solo cuando hay apps) ───────────
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                            visible: appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders
                        }

                        // ── Botón "Gestionar volumen" ─────────────────────────────
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            radius: 7
                            color: mixerMa.containsMouse
                                ? Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation,
                                          Math.min(1.0, Theme.color1.hsvValue + 0.05), 0.32)
                                : Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation,
                                          Theme.color1.hsvValue, 0.14)

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                Image {
                                    width: 13
                                    height: 13
                                    sourceSize: Qt.size(13, 13)
                                    source: Theme.iconsPath + "audio-volume-high.svg"
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.color1
                                    }

                                }

                                Text {
                                    text: I18n.t("applets.volume.manage")
                                    color: Theme.color1

                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: 12
                                        bold: true
                                    }

                                }

                            }

                            MouseArea {
                                id:           mixerMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (AudioConfig.useConfigAppForMixer)
                                        ConfigAppState.select("audio")
                                    closeTimer.start()
                                }
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                
                                ColorAnimation {
                                    duration: 120
                                }

                            }

                        }

                        // ── Separador ─────────────────────────────────────────────
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                        }

                        // ── Encabezado: botón selector de sink ────────────────────
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 28
                            radius: 6
                            color: hdrHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07) : "transparent"

                            HoverHandler {
                                id: hdrHov
                            }

                            RowLayout {
                                spacing: 6

                                anchors {
                                    fill: parent
                                    leftMargin: 2
                                    rightMargin: 6
                                }

                                Image {
                                    width: 18
                                    height: 18
                                    Layout.alignment: Qt.AlignVCenter
                                    source: Theme.iconsPath + "audio-volume-high.svg"
                                    sourceSize: Qt.size(18, 18)
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.color1
                                    }

                                }

                                Text {
                                    text: volumeCard.sinkLabel(Pipewire.defaultAudioSink)
                                    color: Theme.text
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true

                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: 13
                                        bold: true
                                    }

                                }

                                Text {
                                    text: volumeCard.sinkMenuOpen ? "▲" : "▼"
                                    color: Theme.text
                                    opacity: 0.45

                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: 8
                                    }

                                }

                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: volumeCard.sinkMenuOpen = !volumeCard.sinkMenuOpen
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                
                                ColorAnimation {
                                    duration: 100
                                }

                            }

                        }

                        // ── Lista de sinks disponibles ────────────────────────────
                        Item {
                            id: sinkListContainer

                            Layout.fillWidth: true
                            Layout.preferredHeight: 0
                            clip: true
                            // Opacidad separada: aparece después de que el fondo expandió
                            opacity: volumeCard.sinkMenuVisible ? 1 : 0

                            ColumnLayout {
                                id: sinkListCol

                                width: parent.width
                                spacing: 2

                                Repeater {
                                    model: Pipewire.nodes.values.filter((n) => {
                                        return n.properties && n.properties["media.class"] === "Audio/Sink";
                                    })

                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool isCurrent: Pipewire.defaultAudioSink !== null && modelData.name === Pipewire.defaultAudioSink.name

                                        width: sinkListCol.width
                                        implicitHeight: 28
                                        radius: 6
                                        color: isCurrent ? Qt.hsva(Theme.color2.hsvHue, Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.18) : sinkItemHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07) : "transparent"

                                        HoverHandler {
                                            id: sinkItemHov
                                        }

                                        RowLayout {
                                            spacing: 8

                                            anchors {
                                                fill: parent
                                                leftMargin: 10
                                                rightMargin: 8
                                            }

                                            Rectangle {
                                                width: 6
                                                height: 6
                                                radius: 3
                                                color: isCurrent ? Theme.color2 : "transparent"
                                                border.color: isCurrent ? "transparent" : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                                                border.width: 1
                                            }

                                            // Marquee para nombres largos
                                            Item {
                                                Layout.fillWidth: true
                                                height: 18
                                                clip: true

                                                Text {
                                                    id: sinkNameText

                                                    property bool needsMarquee: implicitWidth > parent.width

                                                    text: volumeCard.sinkLabel(modelData)
                                                    color: isCurrent ? Theme.color2 : Theme.text
                                                    y: (parent.height - height) / 2
                                                    onNeedsMarqueeChanged: {
                                                        if (!needsMarquee) {
                                                            x = 0;
                                                        }
                                                    }

                                                    font {
                                                        family: Theme.fontFamily
                                                        pixelSize: 12
                                                        bold: isCurrent
                                                    }

                                                    SequentialAnimation on x {
                                                        running: sinkNameText.needsMarquee
                                                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite

                                                        PauseAnimation {
                                                            duration: 1200
                                                        }

                                                        NumberAnimation {
                                                            to: -(sinkNameText.implicitWidth - (sinkNameText.parent ? sinkNameText.parent.width : 0) + 8)
                                                            duration: (sinkNameText.parent && sinkNameText.implicitWidth > sinkNameText.parent.width) ? Math.max(1, (sinkNameText.implicitWidth - sinkNameText.parent.width) * 22) : 1
                                                            easing.type: Easing.Linear
                                                        }

                                                        PauseAnimation {
                                                            duration: 800
                                                        }

                                                        NumberAnimation {
                                                            to: 0
                                                            duration: (sinkNameText.parent && sinkNameText.implicitWidth > sinkNameText.parent.width) ? Math.max(1, (sinkNameText.implicitWidth - sinkNameText.parent.width) * 22) : 1
                                                            easing.type: Easing.Linear
                                                        }

                                                    }

                                                }

                                            }

                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!isCurrent) {
                                                    setDefaultSinkProc.sinkName = modelData.name;
                                                    setDefaultSinkProc.running = true;
                                                }
                                                volumeCard.sinkMenuOpen = false;
                                            }
                                        }

                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                            
                                            ColorAnimation {
                                                duration: 100
                                            }

                                        }

                                    }

                                }

                            }

                            Behavior on Layout.preferredHeight {
                                enabled: Theme.animationsEnabled
                                
                                NumberAnimation {
                                    duration: 260
                                    easing.type: Easing.OutCubic
                                }

                            }

                            states: State {
                                name: "open"
                                when: volumeCard.sinkMenuOpen

                                PropertyChanges {
                                    target: sinkListContainer
                                    Layout.preferredHeight: sinkListCol.implicitHeight
                                }

                            }

                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                
                                NumberAnimation {
                                    duration: 80
                                }

                            }

                        }

                        Item {
                            implicitHeight: 2
                        }

                    }

            }
        }
    }
}
}
