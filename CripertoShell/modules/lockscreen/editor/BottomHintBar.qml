import QtQuick
import QtQuick.Effects
import CripertoShell 1.0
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

    readonly property int hintFontSize: Math.max(8, Math.min(9, Math.round(root.screenWidth * 0.0054)))
    readonly property int hintSpacing: Math.max(4, Math.min(7, Math.round(root.screenWidth * 0.0045)))

    width: Math.min(Math.max(row1.implicitWidth, row2.implicitWidth) + 26, root.screenWidth - 24)
    height: Math.max(42, Math.min(51, Math.round(root.screenHeight * 0.048)))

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
            radius: 14
            color: "#ffffff"
        }
    }

    Item {
        id: hintBlurContainer
        anchors.fill: parent
        clip: true
        visible: root.visible && root.underLayer !== null && Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.enabled: root.visible && Theme.animationsEnabled && HyprlandConfig.blurEnabled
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
            live: root.visible && Theme.animationsEnabled && HyprlandConfig.blurEnabled
            hideSource: false
            layer.enabled: root.visible && Theme.animationsEnabled && HyprlandConfig.blurEnabled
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
        radius: 14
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
            spacing: 3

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
                Row {
                    id: zoomSection
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Text {
                        id: zoomLabelText
                        anchors.verticalCenter: parent.verticalCenter
                        text: "[Ctrl+Wheel]: Zoom"
                        color: (root.stateRef.canvasZoom && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01) ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: (root.stateRef.canvasZoom && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01) }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: zoomPresetsPopup.toggle()
                        }
                    }

                    Rectangle {
                        id: zoomPill
                    anchors.verticalCenter: parent.verticalCenter
                    height: Math.round(root.hintFontSize * 1.7)
                    radius: 4
                    color: (root.stateRef.canvasZoom && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01)
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.color: (root.stateRef.canvasZoom && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01)
                        ? Theme.accent
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                    border.width: 1
                    implicitWidth: zoomRow.implicitWidth + 8

                    Row {
                        id: zoomRow
                        anchors.centerIn: parent
                        spacing: 2

                        // Botón Zoom Out [-]
                        Rectangle {
                            width: Math.round(root.hintFontSize * 1.5)
                            height: Math.round(root.hintFontSize * 1.5)
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color: minusMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2) : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "−"
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: root.hintFontSize + 1; bold: true }
                            }
                            MouseArea {
                                id: minusMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stateRef.zoomOut(root.screenWidth, root.screenHeight)
                            }
                        }

                        // Badge / Botón de Porcentaje (Abre selector de Presets)
                        Rectangle {
                            height: Math.round(root.hintFontSize * 1.5)
                            implicitWidth: zoomPercentText.implicitWidth + 6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color: percentMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2) : "transparent"
                            Text {
                                id: zoomPercentText
                                anchors.centerIn: parent
                                text: Math.round((root.stateRef.canvasZoom || 1.0) * 100) + "%"
                                color: (root.stateRef.canvasZoom && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01) ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: true }
                            }
                            MouseArea {
                                id: percentMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: zoomPresetsPopup.toggle()
                            }
                        }

                        // Botón Zoom In [+]
                        Rectangle {
                            width: Math.round(root.hintFontSize * 1.5)
                            height: Math.round(root.hintFontSize * 1.5)
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color: plusMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2) : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "+"
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: root.hintFontSize + 1; bold: true }
                            }
                            MouseArea {
                                id: plusMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stateRef.zoomIn(root.screenWidth, root.screenHeight)
                            }
                        }

                        // Separador
                        Rectangle {
                            width: 1
                            height: Math.round(root.hintFontSize * 1.1)
                            anchors.verticalCenter: parent.verticalCenter
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                            visible: Math.abs((root.stateRef.canvasZoom || 1.0) - 1.0) > 0.01 || root.stateRef.canvasPanX !== 0 || root.stateRef.canvasPanY !== 0
                        }

                        // Botón Reset / Fit [⛶]
                        Rectangle {
                            width: Math.round(root.hintFontSize * 1.5)
                            height: Math.round(root.hintFontSize * 1.5)
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            visible: Math.abs((root.stateRef.canvasZoom || 1.0) - 1.0) > 0.01 || root.stateRef.canvasPanX !== 0 || root.stateRef.canvasPanY !== 0
                            color: fitMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2) : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "⛶"
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                            }
                            MouseArea {
                                id: fitMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stateRef.resetZoom()
                            }
                        }
                    }

                    // Soporte de rueda de ratón sobre todo el pill
                    MouseArea {
                        anchors.fill: parent
                        z: -1
                        hoverEnabled: true
                        onWheel: wheel => {
                            if (wheel.angleDelta.y > 0) {
                                root.stateRef.zoomIn(root.screenWidth, root.screenHeight)
                            } else if (wheel.angleDelta.y < 0) {
                                root.stateRef.zoomOut(root.screenWidth, root.screenHeight)
                            }
                            wheel.accepted = true
                        }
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
                                ? (I18n.t("lockscreen.editor.testing_password") || "Preview Activo")
                                : (I18n.t("lockscreen.editor.test_password") || "Modo Preview")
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

                // [Ctrl+S] Guardar
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[Ctrl+S]: " + (I18n.t("lockscreen.editor.save") || "Guardar")
                    color: (root.stateRef && root.stateRef.hasDuplicateObjects) ? Theme.warning : Theme.text
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize }
                }

                Text { anchors.verticalCenter: parent.verticalCenter; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: root.hintFontSize } }

                // [Ctrl+Z/Y] Deshacer / Rehacer
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "[Ctrl+Z/Y]: " + (I18n.t("lockscreen.editor.undo_redo") || "Deshacer/Rehacer")
                    color: root.stateRef.canUndo ? Theme.accent : Theme.text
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

                // [Shift] Precisión / Selección múltiple + [Espacio] Paneo
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (I18n.t("lockscreen.editor.space_drag") || "[Espacio+Arrastrar]: Paneo") + " · [Shift+Clic]: " + (I18n.t("lockscreen.editor.multi_select") || "Multiselección")
                    color: (root.stateRef.shiftPressed || root.stateRef.spacePressed) ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: (root.stateRef.shiftPressed || root.stateRef.spacePressed) }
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

    // ─────────────────────────────────────────────────────────────────────────
    // 3. POPUP SELECTOR DE PRESETS DE ZOOM
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: zoomPresetsPopup
        visible: false
        z: 9999

        function toggle() {
            visible = !visible
        }

        // Backdrop invisible para cerrar al hacer clic afuera
        MouseArea {
            x: -root.x
            y: -root.y
            width: root.screenWidth
            height: root.screenHeight
            enabled: zoomPresetsPopup.visible
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: zoomPresetsPopup.visible = false
        }

        Rectangle {
            id: presetsCard
            x: Math.round(zoomPill.mapToItem(root, 0, 0).x + (zoomPill.width - width) / 2)
            y: Math.round(zoomPill.mapToItem(root, 0, 0).y - height - 8)
            width: 140
            height: presetsCol.implicitHeight + 12
            radius: 8
            color: {
                var hue = Theme.surface ? Theme.surface.hsvHue : 0
                var sat = Theme.surface ? Theme.surface.hsvSaturation : 0
                var val = Theme.surface ? Math.min(1, Theme.surface.hsvValue + 0.05) : 0.2
                return Qt.hsva(hue, sat, val, 0.96)
            }
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
            border.width: 1

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#A0000000"
                shadowBlur: 0.6
                shadowVerticalOffset: 6
                shadowHorizontalOffset: 0
            }

            Column {
                id: presetsCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2

                Repeater {
                    model: [
                        { label: "25%",   zoom: 0.25 },
                        { label: "50%",   zoom: 0.50 },
                        { label: "75%",   zoom: 0.75 },
                        { label: "100% (1:1)", zoom: 1.00 },
                        { label: "125%",  zoom: 1.25 },
                        { label: "150%",  zoom: 1.50 },
                        { label: "200%",  zoom: 2.00 },
                        { label: "Ajustar (Fit)", zoom: -1 }
                    ]
                    delegate: Rectangle {
                        width: presetsCol.width
                        height: 24
                        radius: 4
                        property bool isCurrent: modelData.zoom > 0 && Math.abs((root.stateRef.canvasZoom || 1.0) - modelData.zoom) < 0.02
                        color: presetMA.containsMouse
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.2)
                            : (isCurrent ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.1) : "transparent")

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                color: isCurrent ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: root.hintFontSize; bold: isCurrent }
                            }
                        }

                        MouseArea {
                            id: presetMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.zoom < 0) {
                                    root.stateRef.resetZoom()
                                } else {
                                    root.stateRef.setZoomLevel(modelData.zoom, root.screenWidth, root.screenHeight)
                                }
                                zoomPresetsPopup.visible = false
                            }
                        }
                    }
                }
            }
        }
    }
}
