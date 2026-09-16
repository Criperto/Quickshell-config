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

    width: Math.min(Math.max(row1.implicitWidth, row2.implicitWidth) + 36, root.screenWidth - 32)
    height: Math.max(56, Math.min(68, Math.round(root.screenHeight * 0.064)))

    readonly property real wallpaperX: root.wallpaperItem ? root.wallpaperItem.x : 0
    readonly property real wallpaperY: root.wallpaperItem ? root.wallpaperItem.y : 0
    readonly property real wallpaperW: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
    readonly property real wallpaperH: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight

    // ─────────────────────────────────────────────────────────────────────────
    // 1. EFECTO macOS FROSTED GLASS (Recortado estrictamente a bordes redondeados)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: hintMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.smooth: true
        Rectangle {
            anchors.fill: parent
            radius: 18
            color: "#ffffff"
        }
    }

    Item {
        id: hintBlurContainer
        anchors.fill: parent
        clip: true
        visible: root.underLayer !== null && Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.smooth: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: hintMask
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
            hideSource: false
            layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
            layer.smooth: true
            layer.effect: MultiEffect {
                blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                blur: 1.0
                blurMax: HyprlandConfig.quickshellBlurMax
                saturation: 0.2
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. TARJETA TRANSLÚCIDA CON SOMBRA (Idéntico a LayersPanel y InspectorPanel)
    // ─────────────────────────────────────────────────────────────────────────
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
            shadowColor: "#80000000"
            shadowBlur: 0.7
            shadowVerticalOffset: 8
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

                // [F1] Ocultar Barra
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[F1]: " + (I18n.t("lockscreen.editor.hide_bar") || "Barra")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [F2] Ocultar GUI
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[F2]: " + (I18n.t("lockscreen.editor.hide_gui") || "Ocultar GUI")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [F3] Capas
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[F3]: " + (I18n.t("lockscreen.editor.layers") || "Capas") + " (" + (root.stateRef.layersPanelVisible ? "ON" : "OFF") + ")"
                    color: root.stateRef.layersPanelVisible ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.stateRef.layersPanelVisible }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [F4] Inspector
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[F4]: " + (I18n.t("lockscreen.editor.inspector") || "Inspector") + " (" + (root.stateRef.panelVisible ? "ON" : "OFF") + ")"
                    color: root.stateRef.panelVisible ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.stateRef.panelVisible }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [F5] Guías
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[F5]: " + (I18n.t("lockscreen.editor.guides") || "Guías") + " (" + (root.stateRef.guidelinesVisible ? "ON" : "OFF") + ")"
                    color: root.stateRef.guidelinesVisible ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.stateRef.guidelinesVisible }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [Ctrl+Wheel] Zoom interactivo
                Item {
                    implicitWidth: zoomText.implicitWidth
                    implicitHeight: zoomText.implicitHeight
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        id: zoomText
                        anchors.centerIn: parent
                        text: "[Ctrl+Wheel]: Zoom (" + Math.round((root.stateRef.canvasZoom || 1.0) * 100) + "%)"
                        color: (root.stateRef.canvasZoom && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01) ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: (root.stateRef.canvasZoom && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01) }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        hoverEnabled: true
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                root.stateRef.zoomIn()
                            } else {
                                root.stateRef.resetZoom()
                            }
                        }
                        onWheel: wheel => {
                            if (wheel.angleDelta.y > 0) {
                                root.stateRef.zoomIn()
                            } else if (wheel.angleDelta.y < 0) {
                                root.stateRef.zoomOut()
                            }
                            wheel.accepted = true
                        }
                    }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [F7] Parallax Preview
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[F7]: " + (I18n.t("lockscreen.editor.parallax") || "Parallax") + " (" + (root.isParallaxPreviewEnabled ? "ON" : "OFF") + ")"
                    color: root.isParallaxPreviewEnabled ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: root.isParallaxPreviewEnabled }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [F8] Probar Entrada de Contraseña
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
                            text: "[F8]:"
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

                // [F6] Reset
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[F6]: " + (I18n.t("common.actions.reset") || "Reset")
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
