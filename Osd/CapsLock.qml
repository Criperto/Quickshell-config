import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import ".."

Scope {
    id: root

    property bool   capsOn:        false
    property bool   initialized:   false

    // ── Detección one-shot del LED de capslock en /sys/class/leds ────────────
    // Reemplaza el proceso python permanente (`while True: sleep(0.05)`).
    // Un Process de un solo disparo encuentra el path; un FileView reactivo
    // (watchChanges=true) detecta cambios sin procesos hijos vivos.
    Process {
        id: findLed
        command: ["sh", "-c",
            "for d in /sys/class/leds/*capslock*/brightness /sys/class/leds/*CapsLock*/brightness; do " +
            "  [ -r \"$d\" ] && echo \"$d\" && exit 0; done"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                var p = data.trim()
                if (p !== "") {
                    ledFile.path = p
                    ledFile.watchChanges = true
                    ledFile.reload()
                }
            }
        }
    }

    FileView {
        id: ledFile
        path: ""
        watchChanges: false
        printErrors: false
        onLoaded: {
            var val = (text() || "").trim()
            _applyState(val)
        }
        onFileChanged: {
            reload()
            var val = (text() || "").trim()
            _applyState(val)
        }
    }

    function _applyState(val) {
        if (val !== "0" && val !== "1") return
        var capsOn = (val === "1")
        if (!root.initialized) {
            root.capsOn = capsOn
            root.initialized = true
            return
        }
        if (root.capsOn !== capsOn) {
            root.capsOn = capsOn
            OsdManager.show("capslock")
        }
    }

    LazyLoader {
        active: OsdManager.active === "capslock"

        PanelWindow {
            WlrLayershell.namespace: "caps_lock_osd"
            WlrLayershell.layer:     WlrLayer.Overlay

            anchors.bottom: true
            margins.bottom: screen.height / 40
            exclusiveZone:  0

            implicitWidth:  300
            implicitHeight: 50
            color:  "transparent"

            mask: Region {}

            ClippingRectangle {
                width:          14 + contentRow.implicitWidth + 18
                height:         50
                anchors.centerIn: parent
                radius:         height / 2

                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Math.min(1.0, Theme.surface.hsvSaturation),
                    Math.min(1.0, Theme.surface.hsvValue + 0.1),
                    0.75
                )

                RowLayout {
                    id:               contentRow
                    anchors.centerIn: parent
                    height:           parent.height
                    spacing:          10

                    Image {
                        width:      26
                        height:     26
                        source:     Theme.iconsPath + "keyboard.svg"
                        sourceSize: Qt.size(26, 26)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization:      1.0
                            colorizationColor: root.capsOn ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue * 0.45, Theme.accent.a)
                        }
                    }

                    Text {
                        text:              root.capsOn ? I18n.t("osd.capslock_on") : I18n.t("osd.capslock_off")
                        color:             Theme.text
                        font { family: Theme.fontFamily; pixelSize: 15; bold: true }
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }
}
