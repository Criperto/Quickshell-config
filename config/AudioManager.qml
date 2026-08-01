// AudioManager.qml — Vista de control de audio para la Config App.
// Sección live (Pipewire): sink/source selectors, sliders, mute, apps.
// Sección prefs (AudioConfig): comportamiento, visibilidad, dispositivos.

import "."
import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import quickshell 1.0

Item {
    id: root

    // ── Mantener nodos PipeWire vivos ─────────────────────────────────────
    PwObjectTracker {
        objects: Pipewire.nodes.values
    }

    // ── Tracker de apps conectadas al sink por defecto ───────────────────
    PwNodeLinkTracker {
        id: appLinkTracker
        node: Pipewire.defaultAudioSink
    }

    // ── Procesos pactl ────────────────────────────────────────────────────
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

    // ── Perfiles de tarjeta ───────────────────────────────────────────────
    Process {
        id: listCardsProc
        command: ["/bin/sh", "-c", "pactl -f json list cards"]
        running: false
        property string _buf: ""
        stdout: SplitParser { onRead: line => listCardsProc._buf += line }
        onRunningChanged: {
            if (!running && _buf !== "") { root.parseCardsJson(_buf); _buf = "" }
        }
    }

    Process {
        id: setCardProfileProc
        property string cardName:    ""
        property string profileName: ""
        command: ["pactl", "set-card-profile", cardName, profileName]
        running: false
        onRunningChanged: if (!running) { listCardsProc._buf = ""; listCardsProc.running = true }
    }

    // ── Listas de dispositivos ────────────────────────────────────────────
    readonly property var sinkList: Pipewire.nodes.values.filter(
        n => n.properties && n.properties["media.class"] === "Audio/Sink")
    readonly property var micList: Pipewire.nodes.values.filter(
        n => n.properties && n.properties["media.class"] === "Audio/Source")

    // ── Estado de dropdowns ───────────────────────────────────────────────
    property bool sinkMenuOpen: false
    property bool micMenuOpen:  false

    // ── Estado perfiles de dispositivo ────────────────────────────────────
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
            scrollToTarget.to = target
            scrollToTarget.restart()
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

    // ── Componentes auxiliares inline ─────────────────────────────────────

    component SectionLabel: RowLayout {
        property string text: ""
        property string icon: ""
        Layout.fillWidth: true
        Layout.bottomMargin: 8
        spacing: 6

        Image {
            width: 13; height: 13
            sourceSize: Qt.size(13, 13)
            source: Theme.iconsPath + parent.icon
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.muted
            }
        }
        Text {
            text: parent.text
            color: Theme.muted
            font {
                pixelSize: 9; bold: true; family: Theme.fontFamily
                capitalization: Font.AllUppercase; letterSpacing: 1.2
            }
        }
        Item { Layout.fillWidth: true }
    }

    component Separator: Rectangle {
        Layout.fillWidth: true
        height: 1
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
    }

    component PrefSlider: ColumnLayout {
        id: ps
        property string label: ""
        property string help: ""
        property real value: 0
        property real minV: 0
        property real maxV: 100
        property bool isInt: false
        signal moved(real v)

        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: ps.label
                color: Theme.text
                font { pixelSize: 13; family: Theme.fontFamily }
            }
            Text {
                text: ps.isInt
                    ? Math.round(ps.value).toString()
                    : ps.value.toFixed(2)
                color: Theme.accent
                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
            }
        }

        Item {
            id: psTrack
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            Layout.topMargin: 4
            Layout.leftMargin: 3
            Layout.rightMargin: 3

            readonly property real frac: (ps.value - ps.minV) /
                                          Math.max(0.0001, ps.maxV - ps.minV)

            Rectangle {
                anchors.fill: parent; radius: 3
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
            }
            Rectangle {
                width: Math.max(height, psTrack.frac * psTrack.width)
                height: parent.height; radius: 3
                color: Theme.accent
            }
            Rectangle {
                id: psKnob
                z: 1
                width: 8; height: 18; radius: 4
                anchors.verticalCenter: parent.verticalCenter
                x: psTrack.frac * psTrack.width - 4
                color: Theme.color2
                scale: psDrag.active ? 1.3 : (hKnob.hovered ? 1.15 : 1.0)
                Behavior on scale {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                HoverHandler { id: hKnob }
                DragHandler {
                    id: psDrag
                    target: null
                    xAxis.enabled: true; yAxis.enabled: false
                    onCentroidChanged: {
                        if (!active) return
                        var nx = Math.max(0, Math.min(psTrack.width,
                            centroid.position.x + psKnob.x + 4))
                        var frac = nx / psTrack.width
                        var newVal = ps.minV + frac * (ps.maxV - ps.minV)
                        if (ps.isInt) newVal = Math.round(newVal)
                        ps.moved(newVal)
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
                    var frac = Math.max(0, Math.min(1, mouse.x / psTrack.width))
                    var newVal = ps.minV + frac * (ps.maxV - ps.minV)
                    if (ps.isInt) newVal = Math.round(newVal)
                    ps.moved(newVal)
                }
            }
        }

        Text {
            visible: text !== ""
            text: ps.help
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
    }

    component PrefSwitch: Rectangle {
        id: sw
        property string label: ""
        property string help: ""
        property bool checked: false
        signal toggled()

        implicitHeight: 48
        radius: 8
        color: "transparent"
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1

        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: sw.label
                    color: Theme.text
                    font { pixelSize: 13; family: Theme.fontFamily }
                }
                Text {
                    visible: text !== ""
                    text: sw.help
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            Rectangle {
                width: 38; height: 20; radius: 10
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                color: sw.checked
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                Behavior on color {
                    enabled: Theme.animationsEnabled
                     ColorAnimation { duration: 200 } }
                Rectangle {
                    width: 14; height: 14; radius: 7; color: Theme.text
                    anchors.verticalCenter: parent.verticalCenter
                    x: sw.checked ? parent.width - width - 3 : 3
                    Behavior on x {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sw.toggled()
                }
            }
        }
    }

    component PrefInput: ColumnLayout {
        id: pi
        property string label: ""
        property string help: ""
        property string value: ""
        signal commit(string v)

        onValueChanged: if (piInput.text !== value) piInput.text = value

        spacing: 4

        Text {
            text: pi.label
            color: Theme.muted
            font {
                pixelSize: 11; family: Theme.fontFamily
                capitalization: Font.AllUppercase; letterSpacing: 0.8
            }
        }

        Rectangle {
            Layout.fillWidth: true; implicitHeight: 34; radius: 8
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Math.min(1, Theme.surface.hsvValue + 0.06), 1)
            border.color: piInput.activeFocus
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1
            Behavior on border.color {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 120 } }

            TextInput {
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) {
                            sharedContextMenu.open(parent)
                        }
                    }
                }
                id: piInput
                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text
                text: pi.value
                font { pixelSize: 12; family: Theme.fontFamily }
                clip: true
                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                selectedTextColor: Theme.text
                onEditingFinished: pi.commit(text)
                cursorDelegate: Component {
                    Rectangle {
                        width: 3; radius: 1.5
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                    }
                }
            }
        }

        Text {
            visible: text !== ""
            text: pi.help
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
    }

    component PrefSpinBox: ColumnLayout {
        id: psb
        property string label: ""
        property string help: ""
        property int value: 0
        property int from: 0
        property int to: 9999
        property int stepSize: 1
        signal commit(int v)

        spacing: 4

        Text {
            text: psb.label
            color: Theme.muted
            font {
                pixelSize: 11; family: Theme.fontFamily
                capitalization: Font.AllUppercase; letterSpacing: 0.8
            }
        }

        RowLayout {
            Layout.fillWidth: true
            height: 34
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 34
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1

                Text {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.text
                    text: psb.value
                    font { pixelSize: 12; family: Theme.fontFamily }
                }
            }

            // Botón −
            Rectangle {
                implicitWidth: 34; implicitHeight: 34
                radius: 8
                color: psbDecHov.hovered
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                Behavior on color { ColorAnimation { duration: 100 } }
                HoverHandler { id: psbDecHov }
                Text {
                    anchors.centerIn: parent
                    text: "−"
                    color: Theme.text
                    font { pixelSize: 16; family: Theme.fontFamily }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        var nv = Math.max(psb.from, psb.value - psb.stepSize);
                        psb.commit(nv);
                    }
                }
            }

            // Botón +
            Rectangle {
                implicitWidth: 34; implicitHeight: 34
                radius: 8
                color: psbIncHov.hovered
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                Behavior on color { ColorAnimation { duration: 100 } }
                HoverHandler { id: psbIncHov }
                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: Theme.text
                    font { pixelSize: 16; family: Theme.fontFamily }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        var nv = Math.min(psb.to, psb.value + psb.stepSize);
                        psb.commit(nv);
                    }
                }
            }
        }

        Text {
            visible: text !== ""
            text: psb.help
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
    }

    component AudioDeviceSelector: ColumnLayout {
        id: selector
        property var currentDevice: null
        property var devicesList: []
        property bool menuOpen: false
        signal selected(string deviceName)

        spacing: 4
        Layout.fillWidth: true

        // Botón principal
        Rectangle {
            id: mainBtn
            Layout.fillWidth: true
            implicitHeight: 38
            radius: 8
            color: hov.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1
            Behavior on color {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 100 } }
            HoverHandler { id: hov }

            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: root.nodeLabel(selector.currentDevice)
                    color: Theme.text
                    font { pixelSize: 13; family: Theme.fontFamily }
                    elide: Text.ElideRight
                }
                Image {
                    width: 14; height: 14
                    sourceSize: Qt.size(14, 14)
                    source: Theme.iconsPath + "chevron-down.svg"
                    rotation: selector.menuOpen ? 180 : 0
                    Behavior on rotation {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: selector.menuOpen = !selector.menuOpen
            }
        }

        // Contenedor de la lista desplegable
        Rectangle {
            Layout.fillWidth: true
            clip: true
            Layout.preferredHeight: selector.menuOpen ? Math.min(180, listContent.implicitHeight) : 0
            Behavior on Layout.preferredHeight {
                enabled: Theme.animationsEnabled
                 NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: selector.menuOpen ? 1 : 0
            z: 10

            Flickable {
                anchors.fill: parent
                clip: true
                contentHeight: listContent.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AlwaysOn
                    visible: !Theme.hideScrollbars && (size < 1.0)
                    contentItem: Rectangle {
                        implicitWidth: 6; radius: 3
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                    }
                }

                ColumnLayout {
                    id: listContent
                    x: 10
                    width: parent.width - 22
                    spacing: 0

                    Repeater {
                        model: selector.devicesList
                        delegate: Item {
                            Layout.preferredHeight: 34
                            Layout.fillWidth: true

                            readonly property bool isCurrent:
                                selector.currentDevice !== null &&
                                modelData.name === selector.currentDevice.name

                            // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                            Rectangle {
                                anchors {
                                    fill: parent
                                    leftMargin: 4
                                    rightMargin: 4
                                    topMargin: 2
                                    bottomMargin: 2
                                }
                                radius: 6
                                color: itemMA.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                    : "transparent"
                                border.color: itemMA.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                    : "transparent"
                                border.width: 1

                                Behavior on color {
                                    ColorAnimation { duration: 80 }
                                }
                                Behavior on border.color {
                                    ColorAnimation { duration: 80 }
                                }
                            }

                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                verticalAlignment: Text.AlignVCenter
                                text: root.nodeLabel(modelData)
                                color: itemMA.containsMouse ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 13 }
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8; height: 8
                                radius: 4
                                color: Theme.accent
                                visible: isCurrent
                            }

                            MouseArea {
                                id: itemMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!isCurrent) {
                                        selector.selected(modelData.name)
                                    }
                                    selector.menuOpen = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component AudioCardSelector: ColumnLayout {
        id: cs
        property var cardData: null
        property int cardIndex: -1

        readonly property bool menuOpen: root.openCardIndex === cardIndex
        Layout.fillWidth: true
        Layout.bottomMargin: 6
        spacing: 4

        function getActiveProfileLabel() {
            if (!cardData) return ""
            var ps = cardData.profiles
            for (var i = 0; i < ps.length; i++) {
                if (ps[i].id === cardData.activeProfile)
                    return ps[i].description
            }
            return cardData.activeProfile
        }

        Rectangle {
            id: mainBtn
            Layout.fillWidth: true
            implicitHeight: 46
            radius: 8
            color: hov.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1
            Behavior on color {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 100 } }
            HoverHandler { id: hov }

            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: cs.cardData ? cs.cardData.description : ""
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: cs.getActiveProfileLabel()
                        color: Theme.muted
                        font { pixelSize: 11; family: Theme.fontFamily }
                        elide: Text.ElideRight
                    }
                }

                Image {
                    width: 14; height: 14
                    sourceSize: Qt.size(14, 14)
                    source: Theme.iconsPath + "chevron-down.svg"
                    rotation: cs.menuOpen ? 180 : 0
                    Behavior on rotation {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openCardIndex = cs.menuOpen ? -1 : cs.cardIndex
            }
        }

        Rectangle {
            Layout.fillWidth: true
            clip: true
            Layout.preferredHeight: cs.menuOpen ? Math.min(180, listContent.implicitHeight) : 0
            Behavior on Layout.preferredHeight {
                enabled: Theme.animationsEnabled
                 NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            z: 10
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: cs.menuOpen ? 1 : 0
            radius: 8

            Flickable {
                anchors.fill: parent
                clip: true
                contentHeight: listContent.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AlwaysOn
                    visible: !Theme.hideScrollbars && (size < 1.0)
                    contentItem: Rectangle {
                        implicitWidth: 6; radius: 3
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                    }
                }

                ColumnLayout {
                    id: listContent
                    x: 10
                    width: parent.width - 22
                    spacing: 0

                    Repeater {
                        model: cs.cardData ? cs.cardData.profiles : []
                        delegate: Item {
                            Layout.preferredHeight: 34
                            Layout.fillWidth: true

                            readonly property bool isCurrent: cs.cardData.activeProfile === modelData.id

                            // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                            Rectangle {
                                anchors {
                                    fill: parent
                                    leftMargin: 4
                                    rightMargin: 4
                                    topMargin: 2
                                    bottomMargin: 2
                                }
                                radius: 6
                                color: itemMA.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                    : "transparent"
                                border.color: itemMA.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                    : "transparent"
                                border.width: 1

                                Behavior on color {
                                    ColorAnimation { duration: 80 }
                                }
                                Behavior on border.color {
                                    ColorAnimation { duration: 80 }
                                }
                            }

                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                verticalAlignment: Text.AlignVCenter
                                text: modelData.description
                                color: itemMA.containsMouse ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 13 }
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8; height: 8
                                radius: 4
                                color: Theme.accent
                                visible: isCurrent
                            }

                            MouseArea {
                                id: itemMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!isCurrent) {
                                        setCardProfileProc.cardName    = cs.cardData.name
                                        setCardProfileProc.profileName = modelData.id
                                        setCardProfileProc.running     = true
                                    }
                                    root.openCardIndex = -1
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── UI raíz ──────────────────────────────────────────────────────────
    Flickable {
        id: audioFlickable
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: !Theme.hideScrollbars && (size < 1.0)
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 22
            spacing: 0

            // ── Título ────────────────────────────────────────────────────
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

            // ══════════════════════════════════════════════════════════════
            // ALTAVOCES
            // ══════════════════════════════════════════════════════════════

            SectionLabel { text: I18n.t("config.audio.speakers", "ALTAVOCES"); icon: "audio-volume-high.svg" }

            AudioDeviceSelector {
                currentDevice: Pipewire.defaultAudioSink
                devicesList: root.sinkList
                menuOpen: root.sinkMenuOpen
                onMenuOpenChanged: root.sinkMenuOpen = menuOpen
                onSelected: val => {
                    setDefaultSinkProc.sinkName = val
                    setDefaultSinkProc.running = true
                }
            }

            Item { Layout.fillWidth: true; height: 8 }

            // Slider volumen sink + botón mute
            RowLayout {
                Layout.fillWidth: true
                height: 36; spacing: 8

                Text {
                    text: (Pipewire.defaultAudioSink?.audio)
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
                        sinkDrag.active ? dragVol : (Pipewire.defaultAudioSink?.audio ? Pipewire.defaultAudioSink.audio.volume : 0)
                    readonly property bool muted:
                        Pipewire.defaultAudioSink?.audio && Pipewire.defaultAudioSink.audio.muted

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
                            enabled: Theme.animationsEnabled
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
                            enabled: Theme.animationsEnabled
                             NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                        HoverHandler { id: hSink }
                        DragHandler {
                            id: sinkDrag
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onActiveChanged: {
                                if (active) {
                                    sinkSliderTrack.dragVol = Pipewire.defaultAudioSink?.audio ? AudioConfig.clampVolume(Pipewire.defaultAudioSink.audio.volume) : 0
                                }
                            }
                            onCentroidChanged: {
                                if (!active || !Pipewire.defaultAudioSink?.audio) return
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
                            if (!Pipewire.defaultAudioSink?.audio) return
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
                        Pipewire.defaultAudioSink?.audio && Pipewire.defaultAudioSink.audio.muted

                    color: muted
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                        : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                                  Math.min(1, Theme.surface.hsvValue + 0.15), 0.6)
                    Behavior on color {
                        enabled: Theme.animationsEnabled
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
                            if (sk?.audio) sk.audio.muted = !sk.audio.muted
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true; height: 20 }
            Separator {}
            Item { Layout.fillWidth: true; height: 20 }

            // ══════════════════════════════════════════════════════════════
            // MICRÓFONO
            // ══════════════════════════════════════════════════════════════

            SectionLabel { text: I18n.t("config.audio.microphone", "MICRÓFONO"); icon: "microphone.svg" }

            AudioDeviceSelector {
                currentDevice: Pipewire.defaultAudioSource
                devicesList: root.micList
                menuOpen: root.micMenuOpen
                onMenuOpenChanged: root.micMenuOpen = menuOpen
                onSelected: val => {
                    setDefaultSourceProc.sourceName = val
                    setDefaultSourceProc.running = true
                }
            }

            Item { Layout.fillWidth: true; height: 8 }

            // Slider volumen source + botón mute
            RowLayout {
                Layout.fillWidth: true
                height: 36; spacing: 8

                Text {
                    text: (Pipewire.defaultAudioSource?.audio)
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
                        micDrag.active ? dragVol : (Pipewire.defaultAudioSource?.audio ? Pipewire.defaultAudioSource.audio.volume : 0)
                    readonly property bool muted:
                        Pipewire.defaultAudioSource?.audio && Pipewire.defaultAudioSource.audio.muted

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
                            enabled: Theme.animationsEnabled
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
                            enabled: Theme.animationsEnabled
                             NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                        HoverHandler { id: hMic }
                        DragHandler {
                            id: micDrag
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onActiveChanged: {
                                if (active) {
                                    micSliderTrack.dragVol = Pipewire.defaultAudioSource?.audio ? AudioConfig.clampVolume(Pipewire.defaultAudioSource.audio.volume) : 0
                                }
                            }
                            onCentroidChanged: {
                                if (!active || !Pipewire.defaultAudioSource?.audio) return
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
                            if (Pipewire.defaultAudioSource?.audio)
                                Pipewire.defaultAudioSource.audio.volume =
                                    AudioConfig.clampVolume(mouse.x / micSliderTrack.width)
                        }
                    }
                }

                Rectangle {
                    width: 32; height: 32; radius: 7
                    Layout.alignment: Qt.AlignVCenter

                    readonly property bool muted:
                        Pipewire.defaultAudioSource?.audio && Pipewire.defaultAudioSource.audio.muted

                    color: muted
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                        : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                                  Math.min(1, Theme.surface.hsvValue + 0.15), 0.6)
                    Behavior on color {
                        enabled: Theme.animationsEnabled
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
                            if (src?.audio) src.audio.muted = !src.audio.muted
                        }
                    }
                }
            }

            // ══════════════════════════════════════════════════════════════
            // APLICACIONES (dinámico, oculto si showAppSliders = false)
            // ══════════════════════════════════════════════════════════════

            Item {
                Layout.fillWidth: true
                height: (appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders) ? 20 : 0
            }
            Separator {
                id: appsSectionAnchor
                visible: appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders
            }
            Item {
                Layout.fillWidth: true
                height: (appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders) ? 16 : 0
            }

            SectionLabel {
                text: I18n.t("config.audio.applications", "APLICACIONES"); icon: "audio-volume-medium.svg"
                visible: appLinkTracker.linkGroups.length > 0 && AudioConfig.showAppSliders
            }

            Repeater {
                model: AudioConfig.showAppSliders ? appLinkTracker.linkGroups : []

                delegate: Item {
                    required property PwLinkGroup modelData
                    required property int index

                    readonly property PwNode appNode: modelData.source
                    readonly property bool appMuted: appNode?.audio ? appNode.audio.muted : false
                    property real dragVol: 0.0
                    readonly property real appVol:   appDragH.active ? dragVol : (appNode?.audio ? appNode.audio.volume : 0)

                    Layout.fillWidth: true
                    height: 70

                    PwObjectTracker { objects: [ appNode ] }

                    PwNodePeakMonitor {
                        id: appPeakMonitor
                        node: appNode
                        enabled: true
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
                            running: appNameClip.overflows
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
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
                                enabled: Theme.animationsEnabled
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
                                    enabled: Theme.animationsEnabled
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
                                    enabled: Theme.animationsEnabled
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
                                    enabled: Theme.animationsEnabled
                                     NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                                HoverHandler { id: hApp }
                                DragHandler {
                                    id: appDragH
                                    target: null
                                    xAxis.enabled: true; yAxis.enabled: false
                                    onActiveChanged: {
                                        if (active) {
                                            dragVol = appNode?.audio ? AudioConfig.clampVolume(appNode.audio.volume, AudioConfig.maxAppBoost) : 0
                                        }
                                    }
                                    onCentroidChanged: {
                                        if (!active || !appNode?.audio) return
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
                                    if (appNode?.audio) {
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
                                enabled: Theme.animationsEnabled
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
                                    if (appNode?.audio) appNode.audio.muted = !appNode.audio.muted
                                }
                            }
                        }
                    }
                }
            }

            // ══════════════════════════════════════════════════════════════
            // PERFILES DE DISPOSITIVO
            // ══════════════════════════════════════════════════════════════

            Item { Layout.fillWidth: true; height: 20 }
            Separator {}
            Item { Layout.fillWidth: true; height: 16 }

            SectionLabel { text: I18n.t("config.audio.device_profiles", "PERFILES DE DISPOSITIVO"); icon: "settings.svg" }

            Repeater {
                model: root.allCards

                delegate: AudioCardSelector {
                    required property var modelData
                    required property int index
                    cardData: modelData
                    cardIndex: index
                }
            }

            // ══════════════════════════════════════════════════════════════
            // PREFERENCIAS
            // ══════════════════════════════════════════════════════════════

            Item { Layout.fillWidth: true; height: 20 }
            Separator {}
            Item { Layout.fillWidth: true; height: 20 }

            SectionLabel { text: I18n.t("config.audio.preferences", "PREFERENCIAS"); icon: "settings.svg" }

            PrefSlider {
                label: I18n.t("config.audio.scroll_step", "Paso de scroll (%)")
                help: I18n.t("config.audio.scroll_step_help", "Incremento de volumen por tick de rueda o tecla de flecha")
                value: AudioConfig.scrollStep
                minV: 1; maxV: 20; isInt: true
                onMoved: v => AudioConfig.scrollStep = v
                Layout.fillWidth: true
            }

            Item { Layout.fillWidth: true; height: 14 }

            PrefSlider {
                label: I18n.t("config.audio.max_boost", "Boost máximo per-app")
                help: I18n.t("config.audio.max_boost_help", "Límite superior de volumen por aplicación (1.5 = 150%)")
                value: AudioConfig.maxAppBoost
                minV: 1.0; maxV: 2.0; isInt: false
                onMoved: v => AudioConfig.maxAppBoost = v
                Layout.fillWidth: true
            }

            Item {
                Layout.fillWidth: true
                height: AudioConfig.osdEnabled ? 14 : 0
                visible: AudioConfig.osdEnabled
            }

            PrefSpinBox {
                visible: AudioConfig.osdEnabled
                label: I18n.t("config.audio.osd_duration_label", "DURACIÓN OSD (MS)")
                help: I18n.t("config.audio.osd_duration_help", "Tiempo que permanece visible el OSD de volumen (500–5000)")
                value: AudioConfig.osdDuration
                from: 500
                to: 5000
                stepSize: 100
                onCommit: v => { AudioConfig.osdDuration = v }
                Layout.fillWidth: true
            }

            Item { Layout.fillWidth: true; height: 14 }

            PrefSwitch {
                label: AudioConfig.useConfigAppForMixer ? I18n.t("config.audio.open_mixer_config", "Abrir mixer en la configuración") : I18n.t("config.audio.open_mixer_panel", "Abrir mixer en el panel")
                help: I18n.t("config.audio.open_mixer_help", "Abre el mixer en esta pantalla; si está desactivado, abre el panel lateral")
                checked: AudioConfig.useConfigAppForMixer
                onToggled: AudioConfig.useConfigAppForMixer = !AudioConfig.useConfigAppForMixer
                Layout.fillWidth: true
            }

            Item { Layout.fillWidth: true; height: 8 }

            PrefSwitch {
                label: I18n.t("config.audio.auto_unmute", "Auto-unmute al subir volumen")
                help: I18n.t("config.audio.auto_unmute_help", "Quita el silencio automáticamente al aumentar el volumen")
                checked: AudioConfig.unmuteOnVolumeChange
                onToggled: AudioConfig.unmuteOnVolumeChange = !AudioConfig.unmuteOnVolumeChange
                Layout.fillWidth: true
            }

            Item { Layout.fillWidth: true; height: 8 }

            PrefSwitch {
                label: I18n.t("config.audio.show_app_sliders", "Mostrar sliders por aplicación")
                help: I18n.t("config.audio.show_app_sliders_help", "Controles individuales para cada app reproduciendo audio")
                checked: AudioConfig.showAppSliders
                onToggled: AudioConfig.showAppSliders = !AudioConfig.showAppSliders
                Layout.fillWidth: true
            }

            Item { Layout.fillWidth: true; height: 8 }

            PrefSwitch {
                label: I18n.t("config.audio.osd_enabled", "OSD de volumen activo")
                help: I18n.t("config.audio.osd_enabled_help", "Indicador en pantalla al cambiar volumen con teclas de medios")
                checked: AudioConfig.osdEnabled
                onToggled: AudioConfig.osdEnabled = !AudioConfig.osdEnabled
                Layout.fillWidth: true
            }

            Item { Layout.fillWidth: true; height: 8 }

            PrefSwitch {
                label: I18n.t("config.audio.lyrics_enabled", "Letras sincronizadas")
                help: I18n.t("config.audio.lyrics_enabled_help", "Busca letras en LRCLIB al reproducir música con portada")
                checked: LyricsService.enabled
                onToggled: LyricsService.enabled = !LyricsService.enabled
                Layout.fillWidth: true
            }

            Item { Layout.fillWidth: true; height: 20 }

            // Botón restaurar defaults
            RowLayout {
                Layout.fillWidth: true

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: resetLbl.implicitWidth + 24
                    implicitHeight: 32; radius: 8
                    color: resetMa.pressed
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation,
                                  Math.min(1, Theme.warning.hsvValue + 0.15), 0.60)
                        : resetHov.containsMouse
                          ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42)
                          : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                    scale: resetMa.pressed ? 0.94 : 1
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                         ColorAnimation { duration: 80 } }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    HoverHandler { id: resetHov }
                    Text {
                        id: resetLbl
                        anchors.centerIn: parent
                        text: I18n.t("config.audio.restore_defaults", "Restaurar valores por defecto")
                        color: Theme.warning
                        font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                    }
                    MouseArea {
                        id: resetMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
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
            }

            Item { Layout.fillWidth: true; height: 8 }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
