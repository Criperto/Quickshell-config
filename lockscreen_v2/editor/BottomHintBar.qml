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
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    anchors {
        bottom: parent.bottom
        bottomMargin: 16
        horizontalCenter: parent.horizontalCenter
    }

    width: hintRow.implicitWidth + 28
    height: 36

    readonly property real wallpaperX: root.wallpaperItem ? root.wallpaperItem.x : 0
    readonly property real wallpaperY: root.wallpaperItem ? root.wallpaperItem.y : 0
    readonly property real wallpaperW: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
    readonly property real wallpaperH: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight

    // 1. Backdrop Blur Real
    Rectangle {
        id: hintMask
        anchors.fill: parent
        radius: 18
        visible: false
        layer.enabled: true
        layer.smooth: true
    }

    ShaderEffectSource {
        id: hintBlurSrc
        anchors.fill: parent
        sourceItem: root.underLayer
        sourceRect: {
            if (!root.underLayer) return Qt.rect(0, 0, 0, 0)
            var sx = Math.max(0, Math.min(root.wallpaperW - root.width, root.x - root.wallpaperX))
            var sy = Math.max(0, Math.min(root.wallpaperH - root.height, root.y - root.wallpaperY))
            var sw = Math.min(root.width, Math.max(0, root.wallpaperW - sx))
            var sh = Math.min(root.height, Math.max(0, root.wallpaperH - sy))
            return Qt.rect(Math.round(sx), Math.round(sy), Math.round(sw), Math.round(sh))
        }
        live: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        visible: root.underLayer !== null && Theme.animationsEnabled && HyprlandConfig.blurEnabled
        hideSource: false
        layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            blur: 1.0
            blurMax: HyprlandConfig.quickshellBlurMax
            saturation: 0.2
            maskEnabled: true
            maskSource: hintMask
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
                    text: I18n.t("lockscreen.editor.mode") || "MODO EDITOR"
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [H] Ocultar UI
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[H]: " + (I18n.t("lockscreen.editor.hide_gui") || "Ocultar GUI")
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11 }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [L] Capas
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[L]: " + (I18n.t("lockscreen.editor.layers") || "Capas") + " (" + (root.stateRef.layersPanelVisible ? "ON" : "OFF") + ")"
                color: root.stateRef.layersPanelVisible ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.layersPanelVisible }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [P] Panel Inspector
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[P]: " + (I18n.t("lockscreen.editor.inspector") || "Inspector") + " (" + (root.stateRef.panelVisible ? "ON" : "OFF") + ")"
                color: root.stateRef.panelVisible ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.panelVisible }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [G] Guías
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[G]: " + (I18n.t("lockscreen.editor.guides") || "Guías") + " (" + (root.stateRef.guidelinesVisible ? "ON" : "OFF") + ")"
                color: root.stateRef.guidelinesVisible ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.guidelinesVisible }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [R] Reset
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[R]: " + (I18n.t("common.actions.reset") || "Reset")
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11 }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [X] Parallax Preview
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[X]: " + (I18n.t("lockscreen.editor.parallax") || "Parallax") + " (" + (root.stateRef.parallaxPreviewEnabled ? "ON" : "OFF") + ")"
                color: root.stateRef.parallaxPreviewEnabled ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.parallaxPreviewEnabled }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [Supr] Borrar
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[Supr]: " + (I18n.t("lockscreen.editor.delete") || "Borrar")
                color: Theme.danger
                font { family: Theme.fontFamily; pixelSize: 11 }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [Shift] Precisión
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[Shift]: " + (I18n.t("lockscreen.editor.snapping") || "Snapping 15°")
                color: root.stateRef.shiftPressed ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: root.stateRef.shiftPressed }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [F11] Ventana / Fullscreen
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[F11]: " + (I18n.t("lockscreen.editor.fullscreen") || "Ventana / Fullscreen")
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11 }
            }

            Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }

            // [Esc] Salir
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "[Esc]: " + (I18n.t("lockscreen.editor.exit") || "Salir")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11 }
            }
        }
    }
}
