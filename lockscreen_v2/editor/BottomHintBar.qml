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

    property bool isParallaxPreviewEnabled: true

    visible: stateRef.hudVisible && (stateRef.hintBarVisible !== false)
    opacity: visible ? 1.0 : 0.0

    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    readonly property int hintFontSize: Math.max(9, Math.min(11, Math.round(root.screenWidth * 0.0072)))
    readonly property int hintSpacing: Math.max(6, Math.min(10, Math.round(root.screenWidth * 0.006)))

    width: Math.min(Math.max(row1.implicitWidth, row2.implicitWidth) + 32, root.screenWidth - 32)
    height: Math.max(54, Math.min(64, Math.round(root.screenHeight * 0.062)))
    x: Math.round((root.screenWidth - width) / 2)
    y: Math.round(root.screenHeight - height - Math.max(10, Math.min(16, Math.round(root.screenHeight * 0.015))))

    readonly property real wallpaperX: root.wallpaperItem ? root.wallpaperItem.x : 0
    readonly property real wallpaperY: root.wallpaperItem ? root.wallpaperItem.y : 0
    readonly property real wallpaperW: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
    readonly property real wallpaperH: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight

    // 1. Backdrop Blur Real con mapeo de coordenadas proyectadas
    Rectangle {
        id: hintMask
        anchors.fill: parent
        radius: 16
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
            var p0 = root.mapToItem(root.underLayer, 0, 0)
            var p1 = root.mapToItem(root.underLayer, root.width, root.height)
            var sx = Math.max(0, Math.round(p0.x))
            var sy = Math.max(0, Math.round(p0.y))
            var sw = Math.min(Math.round(p1.x - p0.x), Math.max(1, Math.round(root.underLayer.width - sx)))
            var sh = Math.min(Math.round(p1.y - p0.y), Math.max(1, Math.round(root.underLayer.height - sy)))
            return Qt.rect(sx, sy, Math.max(1, sw), Math.max(1, sh))
        }
        live: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        visible: root.underLayer !== null && Theme.animationsEnabled && HyprlandConfig.blurEnabled
        hideSource: false
        layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            blur: 1.0
            blurMax: HyprlandConfig.quickshellBlurMax || 32
            saturation: 0.2
            maskEnabled: true
            maskSource: hintMask
        }
    }

    // 2. Tarjeta Translúcida con Sombra y Doble Fila de Contenido
    Rectangle {
        id: hintCard
        anchors.fill: parent
        radius: 16
        color: (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled)
            ? Qt.hsva(Theme.surface.hsvHue,
                      Math.min(1, Theme.surface.hsvSaturation),
                      Math.min(1, Theme.surface.hsvValue + 0.05), 0.90)
            : Qt.hsva(Theme.surface.hsvHue,
                      Math.min(1, Theme.surface.hsvSaturation),
                      Math.min(1, Theme.surface.hsvValue + 0.05),
                      0.50)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#60000000"
            shadowBlur: 0.5
            shadowVerticalOffset: 4
        }

        Column {
            id: hintCol
            anchors.centerIn: parent
            spacing: 5

            // ── FILA 1: Modos, Paneles y Herramientas ──
            Row {
                id: row1
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.hintSpacing

                // Modo Editor Badge
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7; height: 7; radius: 3.5; color: Theme.accent
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.t("lockscreen.editor.mode") || "MODO EDITOR"
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: true }
                    }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [H] Ocultar UI
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[H]: " + (I18n.t("lockscreen.editor.hide_gui") || "Ocultar GUI")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [F1] Ocultar Barra
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[F1]: " + (I18n.t("lockscreen.editor.hide_bar") || "Barra")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [L] Capas
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[L]: " + (I18n.t("lockscreen.editor.layers") || "Capas") + " (" + (root.stateRef.layersPanelVisible ? "ON" : "OFF") + ")"
                    color: root.stateRef.layersPanelVisible ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.stateRef.layersPanelVisible }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [P] Inspector
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[P]: " + (I18n.t("lockscreen.editor.inspector") || "Inspector") + " (" + (root.stateRef.panelVisible ? "ON" : "OFF") + ")"
                    color: root.stateRef.panelVisible ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.stateRef.panelVisible }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [G] Guías
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[G]: " + (I18n.t("lockscreen.editor.guides") || "Guías") + " (" + (root.stateRef.guidelinesVisible ? "ON" : "OFF") + ")"
                    color: root.stateRef.guidelinesVisible ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.stateRef.guidelinesVisible }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [Ctrl+Wheel] Zoom
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[Ctrl+Wheel]: Zoom (" + Math.round((root.stateRef.canvasZoom || 1.0) * 100) + "%)"
                    color: (root.stateRef.canvasZoom && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01) ? Theme.accent : Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: (root.stateRef.canvasZoom && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01) }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stateRef.resetZoom()
                    }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [X] Parallax Preview
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[X]: " + (I18n.t("lockscreen.editor.parallax") || "Parallax") + " (" + (root.isParallaxPreviewEnabled ? "ON" : "OFF") + ")"
                    color: root.isParallaxPreviewEnabled ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.isParallaxPreviewEnabled }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [T] Probar Entrada de Contraseña
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.round(root.hintFontSize * 1.7)
                    radius: 4
                    color: root.stateRef.passwordTestingActive ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.color: root.stateRef.passwordTestingActive ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                    border.width: 1
                    implicitWidth: testInputRow.implicitWidth + 10

                    Row {
                        id: testInputRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "[T]:"
                            color: root.stateRef.passwordTestingActive ? Theme.surface : Theme.accent
                            font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: true }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.stateRef.passwordTestingActive
                                ? (I18n.t("lockscreen.editor.testing_password") || "Probando...")
                                : (I18n.t("lockscreen.editor.test_password") || "Probar Input")
                            color: root.stateRef.passwordTestingActive ? Theme.surface : Theme.text
                            font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.stateRef.passwordTestingActive }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.stateRef.passwordTestingActive = !root.stateRef.passwordTestingActive
                        }
                    }
                }
            }

            // ── FILA 2: Acciones, Atajos de Edición y Salida ──
            Row {
                id: row2
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.hintSpacing

                // [R] Reset
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[R]: " + (I18n.t("common.actions.reset") || "Reset")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [Ctrl+C/V] Copiar / Pegar
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[Ctrl+C/V]: " + (I18n.t("lockscreen.editor.copy_paste") || "Copiar/Pegar")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [Ctrl+D] Duplicar
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[Ctrl+D]: " + (I18n.t("lockscreen.editor.duplicate") || "Duplicar")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [Supr] Borrar
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[Supr]: " + (I18n.t("lockscreen.editor.delete") || "Borrar")
                    color: Theme.danger
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [Clic Der] Menú Contextual
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[Clic Der]: " + (I18n.t("lockscreen.editor.context_menu") || "Menú")
                    color: root.stateRef.contextMenuVisible ? Theme.accent : Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.stateRef.contextMenuVisible }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [Shift] Precisión / Selección múltiple
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[Shift+Clic]: " + (I18n.t("lockscreen.editor.multi_select") || "Multiselección") + " · [Shift+Giro]: " + (I18n.t("lockscreen.editor.snapping") || "Snapping 15°")
                    color: root.stateRef.shiftPressed ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.stateRef.shiftPressed }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [Esc] Salir
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[Esc]: " + (I18n.t("lockscreen.editor.exit") || "Salir")
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }
            }
        }
    }
}
