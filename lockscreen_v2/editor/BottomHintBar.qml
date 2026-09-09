import QtQuick
import QtQuick.Effects
import quickshell 1.0
import Quickshell

Item {
    id: root

    required property var stateRef
    property Item underLayer: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080

    visible: stateRef.hudVisible
    opacity: visible ? 1.0 : 0.0

    Behavior on opacity {
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    anchors {
        bottom: parent.bottom
        bottomMargin: 16
        horizontalCenter: parent.horizontalCenter
    }

    width: hintRow.implicitWidth + 28
    height: 36

    // 1. Backdrop Blur Real (AnimeContent ShaderEffectSource)
    Rectangle {
        id: hintMask
        anchors.fill: parent
        radius: 18
        visible: false
        layer.enabled: true
        layer.smooth: true
    }

    Item {
        anchors.fill: parent
        visible: root.underLayer !== null && Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: hintMask
        }

        Item {
            anchors.fill: parent
            clip: true

            ShaderEffectSource {
                x: -64
                y: -64
                width: parent.width + 128
                height: parent.height + 128
                sourceItem: root.underLayer
                sourceRect: root.underLayer ? Qt.rect(
                    Math.round(parent.mapToItem(root.underLayer, 0, 0).x - 64),
                    Math.round(parent.mapToItem(root.underLayer, 0, 0).y - 64),
                    Math.round(parent.width + 128),
                    Math.round(parent.height + 128)
                ) : Qt.rect(0, 0, 0, 0)
                live: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                visible: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                hideSource: false
                layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                layer.smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                    saturation: 0.2
                }
            }
        }
    }

    // 2. Tarjeta Translúcida con Sombra
    Rectangle {
        id: hintCard
        anchors.fill: parent
        radius: 18
        color: (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled)
            ? Qt.hsva(Theme.surface.hsvHue,
                      Math.min(1, Theme.surface.hsvSaturation),
                      Math.min(1, Theme.surface.hsvValue + 0.05), 1.0)
            : Qt.hsva(Theme.surface.hsvHue,
                      Math.min(1, Theme.surface.hsvSaturation),
                      Math.min(1, Theme.surface.hsvValue + 0.05),
                      Theme.panelOpacity)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#60000000"
            shadowBlur: 0.5
            shadowVerticalOffset: 4
        }

        Row {
            id: hintRow
            anchors.centerIn: parent
            spacing: 12

            // Modo Editor Badge
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 7; height: 7; radius: 3.5; color: Theme.accent
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "MODO EDITOR"
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font.pixelSize: 11 }

            // [H] Ocultar UI
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[H]: Ocultar GUI"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11 }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font.pixelSize: 11 }

            // [L] Capas
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[L]: Capas (" + (root.stateRef.layersPanelVisible ? "ON" : "OFF") + ")"
                color: root.stateRef.layersPanelVisible ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.layersPanelVisible }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font.pixelSize: 11 }

            // [P] Panel Inspector
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[P]: Inspector (" + (root.stateRef.panelVisible ? "ON" : "OFF") + ")"
                color: root.stateRef.panelVisible ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.panelVisible }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font.pixelSize: 11 }

            // [G] Guías
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[G]: Guías (" + (root.stateRef.guidelinesVisible ? "ON" : "OFF") + ")"
                color: root.stateRef.guidelinesVisible ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.guidelinesVisible }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font.pixelSize: 11 }

            // [R] Reset
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[R]: Reset"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11 }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font.pixelSize: 11 }

            // [X] Parallax Preview
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[X]: Parallax (" + (root.stateRef.parallaxPreviewEnabled ? "ON" : "OFF") + ")"
                color: root.stateRef.parallaxPreviewEnabled ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.parallaxPreviewEnabled }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font.pixelSize: 11 }

            // [Shift] Precisión
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[Shift]: Snapping 15°"
                color: root.stateRef.shiftPressed ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.shiftPressed }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font.pixelSize: 11 }

            // [Esc] Salir
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[Esc]: Salir"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11 }
            }
        }
    }
}
