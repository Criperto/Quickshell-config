import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland
import Qt5Compat.GraphicalEffects
import quickshell 1.0
import ".."

Scope {
    id: root

    property bool hasPhysicalBacklight: false
    property real brightness:    hasPhysicalBacklight ? 0.5 : (DisplaysState.sunsetGamma / 100)
    property real maxBrightness: 255

    Process {
        id: pathFinder
        command: ["sh", "-c", "ls /sys/class/backlight/*/brightness 2>/dev/null | head -1"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                var path = data.trim()
                if (path === "") return
                root.hasPhysicalBacklight = true
                brightnessFile.path = path
                maxFile.path        = path.replace("/brightness", "/max_brightness")
                maxFile.reload()
            }
        }
    }

    FileView {
        id: maxFile
        path: ""
        onLoaded: {
            var val = parseInt(text().trim())
            if (!isNaN(val) && val > 0) root.maxBrightness = val
            var cur = parseInt(brightnessFile.text().trim())
            if (!isNaN(cur))
                root.brightness = Math.max(0.05, cur / root.maxBrightness)
        }
    }

    FileView {
        id: brightnessFile
        path: ""
        watchChanges: true
        onFileChanged: {
            reload()
            var val = parseInt(text().trim())
            if (isNaN(val)) return
            root.brightness = Math.max(0.05, val / root.maxBrightness)
            OsdManager.show("brightness")
        }
    }

    Timer {
        id: startupTimer
        property bool ready: false
        interval: 1500
        running: true
        onTriggered: ready = true
    }

    Connections {
        target: DisplaysState
        enabled: !root.hasPhysicalBacklight && startupTimer.ready
        ignoreUnknownSignals: true

        function onSunsetGammaChanged() {
            OsdManager.show("brightness")
        }
    }

    function brightnessIconSource() {
        var b = root.brightness
        if (b <= 0.33) return Theme.iconsPath + "brightness-empty.svg"
        if (b <= 0.66) return Theme.iconsPath + "brightness-medium.svg"
        return Theme.iconsPath + "brightness-full.svg"
    }

    LazyLoader {
        active: OsdManager.active === "brightness"

        PanelWindow {
            WlrLayershell.namespace: "brightness_osd"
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
                            id: brightnessIcon
                            anchors.fill: parent
                            source:       brightnessIconSource()
                            sourceSize:   Qt.size(30, 30)
                            visible:      false
                        }

                        ColorOverlay {
                            anchors.fill: brightnessIcon
                            source:       brightnessIcon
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
                            implicitWidth: parent.width * root.brightness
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
                        text:  Math.round(root.brightness * 100) + "%"
                        color: Theme.color1
                        font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
    }
}
