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
    readonly property bool _effectivelyVisible: root.visible && (root.Window.window ? root.Window.window.visible : false)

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
            enabled: root._effectivelyVisible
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
                MenuMarqueeText {
                    id: nameClip
                    Layout.fillWidth: true
                    text: {
                        if (!mixerRoot.node) return ""
                        const app = mixerRoot.node.properties["application.name"]
                            ?? (mixerRoot.node.description !== "" ? mixerRoot.node.description : mixerRoot.node.name)
                        const media = mixerRoot.node.properties["media.name"]
                        return (media !== undefined && media !== null) ? `${app} — ${media}` : (app ?? "")
                    }
                    color: root.contentTextColor
                    pixelSize: Theme.fontSizeBody
                    bold: true
                    textOpacity: (mixerRoot.node && mixerRoot.node.audio) ? (mixerRoot.node.audio.muted ? 0.45 : 1.0) : 1.0
                    active: root._effectivelyVisible
                    pauseDuration: 1500
                    msPerPx: 12
                    minDuration: 0
                    elideWhenInactive: false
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
                VolumeSliderRow {
                    Layout.fillWidth: true
                    node: mixerRoot.node
                    maxVolume: AudioConfig.maxAppBoost
                    enableWheel: true
                    showPeakMonitor: true
                    peakEnabled: root._effectivelyVisible
                    trackHeight: 6
                    railHeight: 6
                    thumbWidth: 6
                    thumbHeight: 18
                    animateThumbScale: false
                    percentageWidth: 34
                    percentageColor: root.contentMutedColor
                    percentagePixelSize: Theme.fontSizeBodySecondary
                    railBgColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.2)
                    progressColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                    mutedProgressColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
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
        SubmenuHeader {
            contentColor: root.contentTextColor
            backRadius: 8
            backIconSize: 18
            iconSource: Theme.iconsPath + "audio-volume-high.svg"
            iconSize: 20
            iconColor: root.accentReadableColor
            title: I18n.t("applets.volume.title", "Audio")
            titlePixelSize: Math.round(15 * Theme.fontSizeScale)
            onBackClicked: if (panelRoot) panelRoot.closeVolMenu()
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
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                        MenuMarqueeText {
                            Layout.fillWidth: true
                            height: 20
                            text: root.nodeLabel(Pipewire.defaultAudioSink)
                            color: root.contentTextColor
                            pixelSize: Theme.fontSizeSubheading
                            bold: true
                            gap: 36
                            active: root._effectivelyVisible
                            pauseDuration: 1500
                            msPerPx: 14
                            minDuration: 2000
                            elideWhenInactive: false
                        }

                        Image {
                            width: 14; height: 14
                            source: Theme.iconsPath + "chevron-down.svg"
                            sourceSize: Qt.size(14, 14)
                            rotation: root.sinkMenuOpen ? 180 : 0
                            Behavior on rotation {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && root.sinkMenuOpen
                                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                            }
                            Behavior on height {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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

                                        MenuMarqueeText {
                                            Layout.fillWidth: true
                                            height: 20
                                            text: root.nodeLabel(modelData)
                                            color: sinkItemDel.isCurrent ? Theme.textOn(Theme.accent) : root.contentTextColor
                                            pixelSize: Theme.fontSizeBody
                                            bold: sinkItemDel.isCurrent
                                            gap: 36
                                            active: root.sinkMenuOpen && root._effectivelyVisible
                                            pauseDuration: 1500
                                            msPerPx: 14
                                            minDuration: 2000
                                            elideWhenInactive: false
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

        // CONTROL MÁSTER DE VOLUMEN (Basado en VolumeApplet.qml)
        Rectangle {
            Layout.fillWidth: true
            height: 48
            radius: 12
            clip: true
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)

            VolumeSliderRow {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                spacing: 10
                node: Pipewire.defaultAudioSink
                enableWheel: true
                showPeakMonitor: true
                peakEnabled: root._effectivelyVisible
                percentageWidth: 40
                percentageColor: root.contentTextColor
                percentagePixelSize: Theme.fontSizeSubheading
                railBgColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                progressColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                mutedProgressColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
                showMuteButton: true
                muteButtonSize: 30
                muteButtonRadius: 7
                muteIconSize: 15
                unmutedIcon: "audio-volume-high.svg"
                muteActiveBg: Theme.accent
                muteInactiveBg: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                muteBorderWidth: 0
                muteIconColor: root.accentReadableColor
                muteActiveIconColor: Theme.textOn(Theme.accent)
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
        SubmenuManageFooter {
            text: I18n.t("applets.volume.manage", "Gestionar volumen")
            configSection: "audio"
            contentColor: Theme.readableOn(Theme.accent, root.activeVolColor, 4.5)
            fontPixelSize: Theme.fontSizeSubheading
            solidContrastMode: false
        }
    }
}
