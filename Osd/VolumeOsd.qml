import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import Quickshell.Wayland
import Qt5Compat.GraphicalEffects
import quickshell 1.0
import ".."

Scope {
    id: root

    property real __lastVolume: -1
    property bool __lastMuted: false

    PwObjectTracker {
        objects: [ Pipewire.defaultAudioSink ]
    }

    readonly property var currentSink: Pipewire.defaultAudioSink

    onCurrentSinkChanged: {
        if (currentSink) {
            if (currentSink.ready && currentSink.audio) {
                root.__lastVolume = currentSink.audio.volume
                root.__lastMuted = currentSink.audio.muted
            }
        } else {
            root.__lastVolume = -1
            root.__lastMuted = false
        }
    }

    Connections {
        target: Pipewire.defaultAudioSink

        function onReadyChanged() {
            var sink = Pipewire.defaultAudioSink
            if (sink && sink.ready && sink.audio) {
                root.__lastVolume = sink.audio.volume
                root.__lastMuted = sink.audio.muted
            }
        }
    }

    Connections {
        target: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null

        function onVolumeChanged() {
            var sink = Pipewire.defaultAudioSink
            if (sink && sink.ready && sink.audio) {
                var vol = sink.audio.volume
                if (vol !== root.__lastVolume) {
                    root.__lastVolume = vol
                    OsdManager.show("volume")
                }
            }
        }

        function onMutedChanged() {
            var sink = Pipewire.defaultAudioSink
            if (sink && sink.ready && sink.audio) {
                var muted = sink.audio.muted
                if (muted !== root.__lastMuted) {
                    root.__lastMuted = muted
                    OsdManager.show("volume")
                }
            }
        }
    }

    // ── Ícono según estado de volumen ─────────────────────────────────────────
    function volumeIconSource() {
        var sink = Pipewire.defaultAudioSink
        if (!sink || !sink.audio) return Theme.iconsPath + "audio-volume-high.svg"
        if (sink.audio.muted)     return Theme.iconsPath + "audio-volume-muted.svg"
        var v = sink.audio.volume
        if (v <= 0.0)  return Theme.iconsPath + "audio-volume-muted.svg"
        if (v <= 0.33) return Theme.iconsPath + "audio-volume-low.svg"
        if (v <= 0.66) return Theme.iconsPath + "audio-volume-medium.svg"
        return Theme.iconsPath + "audio-volume-high.svg"
    }

    LazyLoader {
        active: OsdManager.active === "volume"

        PanelWindow {
            WlrLayershell.namespace: "volume_osd"
            WlrLayershell.layer:     WlrLayer.Overlay

            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            margins.bottom: screen.height / 40
            exclusiveZone:  0

            implicitHeight: 50
            color: "transparent"

            mask: Region {}

            ClippingRectangle {
                id: card
                anchors.centerIn: parent
                width:  contentRow.implicitWidth + 32
                height: 50
                radius: height / 2
                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Math.min(1.0, Theme.surface.hsvSaturation),
                    Math.min(1.0, Theme.surface.hsvValue + 0.1),
                    0.75
                )

                Behavior on width {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }

                RowLayout {
                    id: contentRow
                    anchors.centerIn: parent
                    height:  parent.height
                    spacing: 12

                    IconImage {
                        implicitSize: 30

                        Image {
                            id: volumeIcon
                            anchors.fill: parent
                            source:       volumeIconSource()
                            sourceSize:   Qt.size(30, 30)
                            visible:      false
                        }

                        ColorOverlay {
                            anchors.fill: volumeIcon
                            source:       volumeIcon
                            color:        Theme.accent
                        }
                    }

                    Rectangle {
                        implicitWidth:  200
                        implicitHeight: 10
                        radius:         20
                        color: Qt.hsva(
                            Theme.accent.hsvHue,
                            Theme.accent.hsvSaturation,
                            Theme.accent.hsvValue,
                            0.5
                        )

                        Rectangle {
                            anchors {
                                left:   parent.left
                                top:    parent.top
                                bottom: parent.bottom
                            }
                            implicitWidth: parent.width * (Pipewire.defaultAudioSink?.audio.volume ?? 0)
                            radius: parent.radius
                            color: Qt.hsva(
                                Theme.accent.hsvHue,
                                Theme.accent.hsvSaturation,
                                Theme.accent.hsvValue,
                                1.0
                            )
                        }
                    }

                    Text {
                        text:  Math.round((Pipewire.defaultAudioSink?.audio.volume ?? 0) * 100) + "%"
                        color: Theme.color1
                        font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
    }
}
