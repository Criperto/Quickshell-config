import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import quickshell 1.0
import ".."

Scope {
    id: root

    property bool   capsOn:        false
    property bool   initialized:   false

    // ── Detección del LED de capslock en /sys/class/leds ────────────────────
    // sysfs NO dispara eventos inotify cuando el kernel cambia el brightness
    // internamente (al presionar CapsLock), así que FileView.watchChanges no
    // sirve aquí. Usamos un Process shell liviano que hace polling cada 200ms
    // y solo imprime cuando el valor cambia. Mucho más barato que el python
    // permanente original (sh ~1MB vs python ~15MB, 200ms vs 50ms).
    //
    // El script:
    //   1. Busca el primer LED *capslock* legible en /sys/class/leds
    //   2. Lee brightness cada 200ms
    //   3. Solo imprime a stdout cuando el valor cambia (evita spam)
    //   4. Re-busca el path si desaparece (hotplug de teclado)
    Process {
        id: capsWatcher
        command: ["sh", "-c",
            "prev=''; path=''; " +
            "while true; do " +
            "  if [ -z \"$path\" ] || [ ! -r \"$path\" ]; then " +
            "    path=''; " +
            "    for d in /sys/class/leds/*capslock*/brightness /sys/class/leds/*CapsLock*/brightness; do " +
            "      [ -r \"$d\" ] && path=\"$d\" && break; " +
            "    done; " +
            "  fi; " +
            "  if [ -n \"$path\" ]; then " +
            "    cur=$(cat \"$path\" 2>/dev/null); " +
            "    if [ -n \"$cur\" ] && [ \"$cur\" != \"$prev\" ]; then " +
            "      echo \"$cur\"; " +
            "      prev=\"$cur\"; " +
            "    fi; " +
            "  fi; " +
            "  sleep 0.2; " +
            "done"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                var val = data.trim()
                if (val === "0" || val === "1") {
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
            }
        }
    }

    LazyLoader {
        active: OsdManager.active === "capslock"

        PanelWindow {
            WlrLayershell.namespace: "caps_lock_osd"
            WlrLayershell.layer:     WlrLayer.Overlay

            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            margins.bottom: screen.height / 40
            exclusiveZone:  0

            implicitHeight: 50
            color:  "transparent"

            mask: Region {}

            ClippingRectangle {
                id: card
                width:          contentRow.implicitWidth + 32
                height:         50
                anchors.centerIn: parent
                radius:         height / 2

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
