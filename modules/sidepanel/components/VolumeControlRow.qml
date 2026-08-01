// ─────────────────────────────────────────────────────────────────────────────
// VolumeControlRow.qml — Fila de control de volumen con slider cápsula y mezclador
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../../.."

RowLayout {
    id: root

    required property Item panelRoot

    spacing: 10

    // Pill de volumen: Icono + Porcentaje
    Rectangle {
        width: 78
        height: 38
        radius: 19
        color: Qt.rgba(1, 1, 1, 0.08)

        RowLayout {
            anchors.centerIn: parent
            spacing: 6

            Image {
                width: 16; height: 16
                source: Theme.iconsPath + ((panelRoot.volumeLevel === 0 || panelRoot.volumeMuted) ? "audio-volume-muted.svg" : (panelRoot.volumeLevel > 0.5 ? "audio-volume-high.svg" : "audio-volume-low.svg"))
                sourceSize: Qt.size(16, 16)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.text
                }
            }

            Text {
                text: Math.round((panelRoot.volumeLevel || 0) * 100) + "%"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
            }
        }
    }

    // Slider cápsula de volumen con manija/pill vertical
    Item {
        Layout.fillWidth: true
        height: 38

        Rectangle {
            id: sliderBg
            anchors.fill: parent
            radius: 19
            color: Qt.rgba(1, 1, 1, 0.08)

            // Relleno progresivo acento
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(height, parent.width * (panelRoot.volumeLevel || 0))
                radius: 19
                color: Theme.accent

                Behavior on width {
                    enabled: Theme.animationsEnabled && !volDragArea.pressed
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }
            }

            // Pill manejador vertical
            Rectangle {
                width: 6
                height: 22
                radius: 3
                color: Theme.textOn(Theme.accent)
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(10, Math.min(parent.width - width - 10, (parent.width * (panelRoot.volumeLevel || 0)) - (width / 2)))

                Behavior on x {
                    enabled: Theme.animationsEnabled && !volDragArea.pressed
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }
            }
        }

        MouseArea {
            id: volDragArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            preventStealing: true

            function updateVol(mx) {
                var pct = Math.max(0, Math.min(1.0, mx / width))
                panelRoot.setVolume(pct)
            }

            onPressed: (mouse) => updateVol(mouse.x)
            onPositionChanged: (mouse) => {
                if (pressed) updateVol(mouse.x)
            }
        }
    }

    // Botón Chevron de Mezclador
    Rectangle {
        width: 38
        height: 38
        radius: 19
        color: mixHov.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)

        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 120 }
        }

        Image {
            anchors.centerIn: parent
            width: 16; height: 16
            source: Theme.iconsPath + "chevron-right.svg"
            sourceSize: Qt.size(16, 16)
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.text
            }
        }

        HoverHandler { id: mixHov }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: panelRoot.openAudioMixer()
        }
    }
}
