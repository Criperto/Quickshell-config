import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import quickshell 1.0
Item {
    id: root
    required property PwNode node
    property real scrollStep: 5
    property real maxVol: 1.0
    property bool applyUnmute: false
    property bool monitorActive: true
    property color textColor: Theme.text

    PwObjectTracker { objects: [ root.node ] }

    PwNodePeakMonitor {
        id: peakMonitor
        node: root.node
        enabled: root.monitorActive
    }

    implicitWidth: parent ? parent.width : 400
    implicitHeight: rootRow.implicitHeight + 20

    // Guard — no renderizar nada hasta que node esté listo
    visible: root.node !== null

    // ── Fondo ─────────────────────────────────────────────────────────────────
    ClippingRectangle {
        anchors.fill: parent
        radius: 14
        color: Qt.rgba(
            BarStyleConfig.appletBgColor.r,
            BarStyleConfig.appletBgColor.g,
            BarStyleConfig.appletBgColor.b,
            Math.min(1.0, BarStyleConfig.effectiveAppletOpacity + 0.10)
        )
    }

    // ── Contenido ─────────────────────────────────────────────────────────────
    RowLayout {
        id: rootRow
        anchors {
            fill: parent
            leftMargin:   14
            rightMargin:  14
            topMargin:    10
            bottomMargin: 10
        }
        spacing: 12

        // Nombre + slider
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Item {
                id: nameClip
                Layout.fillWidth: true
                implicitHeight: nameTextA.implicitHeight
                clip: true

                readonly property string nameText: {
                    if (!root.node) return ""
                    const app = root.node.properties["application.name"]
                        ?? (root.node.description !== "" ? root.node.description : root.node.name)
                    const media = root.node.properties["media.name"]
                    return (media !== undefined && media !== null) ? `${app} — ${media}` : (app ?? "")
                }

                readonly property bool overflows: nameTextA.implicitWidth > width
                readonly property real gap:    32
                readonly property real stride: nameTextA.implicitWidth + gap
                property real offset: 0

                onNameTextChanged: offset = 0
                onWidthChanged:    if (!overflows) offset = 0

                SequentialAnimation on offset {
                    running: nameClip.overflows
                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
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
                    color: root.textColor
                    font { pixelSize: 13; family: Theme.fontFamily }
                    opacity: (root.node && root.node.audio) ? (root.node.audio.muted ? 0.4 : 1.0) : 1.0
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 150 }
                    }
                }

                Text {
                    x: nameClip.offset + nameClip.stride
                    visible: nameClip.overflows
                    text:    nameTextA.text
                    color:   nameTextA.color
                    font:    nameTextA.font
                    opacity: nameTextA.opacity
                }
            }

            Text {
                id: windowTitleText
                Layout.fillWidth: true
                visible: text !== ""
                text: {
                    if (!root.node) return ""
                    const nick = root.node.properties["node.nick"]
                    const app  = root.node.properties["application.name"] ?? root.node.name
                    return (nick && nick !== "" && nick !== app) ? `— ${nick}` : ""
                }
                color: root.textColor
                opacity: (root.node && root.node.audio && root.node.audio.muted) ? 0.25 : 0.5
                font { pixelSize: 11; family: Theme.fontFamily }
                elide: Text.ElideRight
                Behavior on opacity {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 150 }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: (root.node && root.node.audio) ? `${Math.round(root.node.audio.volume * 100)}%` : "0%"
                    color: root.textColor; opacity: 0.55
                    font { pixelSize: 11; family: Theme.fontFamily }
                    Layout.preferredWidth: 34
                }

                Item {
                    id: sliderTrack
                    Layout.fillWidth: true
                    height: 6
                    Layout.alignment: Qt.AlignVCenter

                    property real dragVol: 0.0
                    readonly property real vol: dragHandler.active ? dragVol : ((root.node && root.node.audio) ? root.node.audio.volume : 0)
                    readonly property real displayRatio: Math.min(1, vol / Math.max(0.001, root.maxVol))

                    WheelHandler {
                        onWheel: event => {
                            if (!root.node?.audio) return
                            var delta = event.angleDelta.y > 0 ? 1 : -1
                            var newVol = AudioConfig.clampVolume(root.node.audio.volume + delta * root.scrollStep / 100, root.maxVol)
                            if (root.applyUnmute && delta > 0 && root.node.audio.muted)
                                root.node.audio.muted = false
                            root.node.audio.volume = newVol
                        }
                    }

                    Rectangle {
                        anchors.fill: parent; radius: 3
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    }

                    Rectangle {
                        id: volLimitBar
                        width: Math.max(height, sliderTrack.displayRatio * sliderTrack.width)
                        height: parent.height; radius: 3
                        color: (root.node && root.node.audio && root.node.audio.muted)
                               ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
                               : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 150 } }
                    }

                    Rectangle {
                        id: activityBar
                        width: {
                            if (!root.node || !root.node.audio || root.node.audio.muted) return 0
                            return Math.min(volLimitBar.width, peakMonitor.peak * volLimitBar.width)
                        }
                        height: parent.height; radius: 3
                        color: Theme.accent
                        visible: !root.node.audio.muted && peakMonitor.peak > 0.001

                        Behavior on width {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 80; easing.type: Easing.OutQuad }
                        }
                    }

                    Rectangle {
                        id: thumb
                        z: 1
                        width: 6; height: 20; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        x: sliderTrack.displayRatio * sliderTrack.width - 3
                        color: Theme.color2
                        scale: dragHandler.active ? 1.25 : 1
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                             NumberAnimation { duration: 100 } }

                        DragHandler {
                            id: dragHandler
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onActiveChanged: {
                                if (active) {
                                    sliderTrack.dragVol = (root.node && root.node.audio) ? AudioConfig.clampVolume(root.node.audio.volume, root.maxVol) : 0;
                                }
                            }
                            onCentroidChanged: {
                                if (active && root.node && root.node.audio) {
                                    var localX = sliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x;
                                    var rawVol = (localX / sliderTrack.width) * root.maxVol;
                                    var steppedVol = AudioConfig.clampVolume(rawVol, root.maxVol);
                                    if (sliderTrack.dragVol !== steppedVol) {
                                        sliderTrack.dragVol = steppedVol;
                                        if (root.applyUnmute && steppedVol > root.node.audio.volume
                                                && root.node.audio.muted)
                                            root.node.audio.muted = false;
                                        if (root.node.audio.volume !== steppedVol)
                                            root.node.audio.volume = steppedVol;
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
                            if (!root.node?.audio) return
                            var rawVol = (mouse.x / sliderTrack.width) * root.maxVol;
                            var newVol = AudioConfig.clampVolume(rawVol, root.maxVol);
                            if (root.applyUnmute && newVol > root.node.audio.volume
                                    && root.node.audio.muted)
                                root.node.audio.muted = false;
                            root.node.audio.volume = newVol;
                        }
                    }
                }
            }
        }

        // Botón mute
        Rectangle {
            width: 32; height: 32; radius: 7
            Layout.alignment: Qt.AlignVCenter
            color: (root.node && root.node.audio && root.node.audio.muted)
                   ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                   : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                             Math.min(1, Theme.surface.hsvValue + 0.15), 0.6)
            Behavior on color {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 150 } }

            Image {
                anchors.centerIn: parent
                source: (root.node && root.node.audio && root.node.audio.muted)
                        ? Theme.iconsPath + "audio-volume-muted.svg"
                        : Theme.iconsPath + "audio-volume-medium.svg"
                width: 16; height: 16
                sourceSize.width: 16; sourceSize.height: 16
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
            }

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    if (root.node && root.node.audio)
                        root.node.audio.muted = !root.node.audio.muted
                }
            }
        }
    }
}
