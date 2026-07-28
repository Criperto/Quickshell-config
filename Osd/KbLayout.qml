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

    property string currentLayout: ""
    property bool   initialized:   false

    // Mapea el string crudo (en inglés, viene del cache) a una clave i18n.
    // Si no hay match, devuelve el raw sin traducir.
    function translateLayout(raw) {
        var keyMap = {
            "Spanish":      "osd.kblayout.spanish",
            "English (US)": "osd.kblayout.english_us",
            "English (UK)": "osd.kblayout.english_uk",
            "French":       "osd.kblayout.french",
            "German":       "osd.kblayout.german",
            "Italian":      "osd.kblayout.italian",
            "Portuguese":   "osd.kblayout.portuguese",
            "Russian":      "osd.kblayout.russian",
            "Japanese":     "osd.kblayout.japanese",
            "Chinese":      "osd.kblayout.chinese",
            "Korean":       "osd.kblayout.korean",
            "Arabic":       "osd.kblayout.arabic"
        }
        var k = keyMap[raw]
        return k ? I18n.t(k, raw) : raw
    }

    // ── Lectura inicial del layout activo (one-shot) ─────────────────────────
    Process {
        id: initLayout
        command: ["sh", "-c", "hyprctl devices -j | jq -r '(.keyboards[] | select(.main == true) | .active_keymap) // (.keyboards[0] | .active_keymap)'"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                var layout = data.trim()
                if (layout !== "") {
                    root.currentLayout = layout
                    root.initialized = true
                }
            }
        }
    }

    // ── Watcher reactivo via HyprlandEvents (reemplaza socat socket2) ────────
    // Antes: Process socat -U UNIX-CONNECT socket2.sock escuchando "activelayout>>".
    // Ahora: Hyprland.rawEvent ya escucha el socket nativamente; HyprlandEvents
    // reemite la signal activelayout(keyboard, layout) sin procesos hijos vivos.
    Connections {
        target: HyprlandEvents
        ignoreUnknownSignals: true
        function onActivelayout(keyboard, layout) {
            if (layout !== "" && layout !== root.currentLayout) {
                root.currentLayout = layout
                OsdManager.show("kblayout")
            }
        }
    }

    LazyLoader {
        active: OsdManager.active === "kblayout"

        PanelWindow {
            WlrLayershell.namespace: "kb_layout_osd"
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
                            colorizationColor: Theme.accent
                        }
                    }

                    Text {
                        text:              translateLayout(root.currentLayout)
                        color:             Theme.text
                        font { family: Theme.fontFamily; pixelSize: 15; bold: true }
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }
}
