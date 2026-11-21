import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    // ── 1. Comportamiento de Portada ─────────────────────────
    SectionDivider { label: "Comportamiento de Portada" }

    SquishySwitch {
        label: "Ocultar si no hay reproducción"
        checked: root.stateRef ? root.stateRef.hideWhenNoMedia : false
        onToggled: val => {
            if (root.stateRef) {
                root.stateRef.setHideWhenNoMedia(val)
            }
        }
    }

    Text {
        text: "Si está activo, este elemento se ocultará en la pantalla de bloqueo cuando no haya ningún reproductor de música activo."
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    SquishySwitch {
        label: "Ocultar si no hay portada"
        checked: root.stateRef ? root.stateRef.hideWhenNoCover : false
        onToggled: val => {
            if (root.stateRef) {
                root.stateRef.setHideWhenNoCover(val)
            }
        }
    }

    Text {
        text: "Si está activo, el elemento se ocultará en la pantalla de bloqueo cuando la reproducción actual no tenga carátula, en lugar de mostrar el fondo de respaldo con el icono musical."
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    // ── 2. Radio de Esquinas ──────────────────────────────────
    SectionDivider { label: "Radio de Esquinas" }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SquishySwitch {
            label: "Radio independiente por esquina"
            checked: root.stateRef.radiusIndependent
            onToggled: val => root.stateRef.radiusIndependent = val
        }

        // Modo Unificado
        KitchenSinkSlider {
            visible: !root.stateRef.radiusIndependent
            label: "Radio Unificado"
            propertyKey: "radiusUniform"
            stateRef: root.stateRef
            value: root.stateRef.radiusUniform
            from: 0; to: 300; stepSize: 1; suffix: " px"
            onValueModified: val => root.stateRef.setUniformRadius(val)
        }

        // Modo Independiente - 4 sliders
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.stateRef.radiusIndependent
            spacing: 4

            KitchenSinkSlider {
                label: "↖ Superior Izquierda"
                propertyKey: "radiusTopLeft"
                stateRef: root.stateRef
                value: root.stateRef.radiusTopLeft
                from: 0; to: 300; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.setCornerRadius("tl", val)
            }
            KitchenSinkSlider {
                label: "↗ Superior Derecha"
                propertyKey: "radiusTopRight"
                stateRef: root.stateRef
                value: root.stateRef.radiusTopRight
                from: 0; to: 300; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.setCornerRadius("tr", val)
            }
            KitchenSinkSlider {
                label: "↘ Inferior Derecha"
                propertyKey: "radiusBottomRight"
                stateRef: root.stateRef
                value: root.stateRef.radiusBottomRight
                from: 0; to: 300; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.setCornerRadius("br", val)
            }
            KitchenSinkSlider {
                label: "↙ Inferior Izquierda"
                propertyKey: "radiusBottomLeft"
                stateRef: root.stateRef
                value: root.stateRef.radiusBottomLeft
                from: 0; to: 300; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.setCornerRadius("bl", val)
            }
        }
    }

    // ── 3. Color de Respaldo (Sin Portada) ───────────────────
    SectionDivider { label: "Color de Respaldo (Sin Portada)" }

    GradientEditorSection {
        id: mediaArtFillGradEditor
        stateRef: root.stateRef
        targetProperty: "gradient"
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        visible: !mediaArtFillGradEditor.gradEnabled

        ColorExpressionInput {
            label: "Color de Fondo / Expresión"
            propertyKey: "textColor"
            stateRef: root.stateRef
            currentColor: root.stateRef.resolvedTextColor
            currentHex: root.stateRef.customHex
        }

        // Paleta semántica
        Flow {
            Layout.fillWidth: true
            spacing: 6

            readonly property var shapePalette: [
                { key: "surface",    col: Theme.surface },
                { key: "text",       col: Theme.text },
                { key: "accent",     col: Theme.accent },
                { key: "color1",     col: Theme.color1 },
                { key: "color2",     col: Theme.color2 },
                { key: "color3",     col: Theme.color3 },
                { key: "color4",     col: Theme.color4 },
                { key: "color5",     col: Theme.color5 },
                { key: "background", col: Theme.background },
                { key: "white",      col: "#ffffff" },
                { key: "black",      col: "#000000" }
            ]

            Repeater {
                model: parent.shapePalette
                delegate: Rectangle {
                    width: 22; height: 22; radius: 11
                    color: modelData.col
                    border.color: (!root.stateRef.isCustomColor && root.stateRef.textColorChoice === modelData.key) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2)
                    border.width: (!root.stateRef.isCustomColor && root.stateRef.textColorChoice === modelData.key) ? 2.5 : 1
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.stateRef.isCustomColor = false
                            root.stateRef.textColorChoice = modelData.key
                        }
                    }
                }
            }
        }

        // Toggle HSV fino
        SquishySwitch {
            label: "Ajuste Fino HSV"
            checked: root.stateRef.isCustomColor
            onToggled: val => root.stateRef.isCustomColor = val
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: root.stateRef.isCustomColor

            KitchenSinkSlider {
                label: "Tono (Hue)"
                value: Math.round(root.stateRef.customHue * 360)
                from: 0; to: 360; stepSize: 1; suffix: "°"
                onValueModified: val => { root.stateRef.customHue = val / 360.0; root.stateRef.updateHexFromHsv() }
            }
            KitchenSinkSlider {
                label: "Saturación"
                value: Math.round(root.stateRef.customSat * 100)
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => { root.stateRef.customSat = val / 100.0; root.stateRef.updateHexFromHsv() }
            }
            KitchenSinkSlider {
                label: "Brillo (Value)"
                value: Math.round(root.stateRef.customVal * 100)
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => { root.stateRef.customVal = val / 100.0; root.stateRef.updateHexFromHsv() }
            }
        }
    }

    // ── 4. Borde y Contorno ──────────────────────────────────
    SectionDivider { label: "Borde y Contorno" }

    SquishySwitch {
        label: "Habilitar Borde / Contorno"
        checked: root.stateRef.strokeEnabled
        onToggled: val => root.stateRef.strokeEnabled = val
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef.strokeEnabled

        KitchenSinkSlider {
            label: "Grosor del Borde"
            propertyKey: "strokeWidth"
            stateRef: root.stateRef
            value: root.stateRef.strokeWidth
            from: 0.5; to: 30; stepSize: 0.5; decimals: 1; suffix: " px"
            onValueModified: val => root.stateRef.strokeWidth = val
        }

        GradientEditorSection {
            id: mediaArtStrokeGradEditor
            stateRef: root.stateRef
            targetProperty: "strokeGradient"
        }

        RowLayout {
            Layout.fillWidth: true
            visible: !mediaArtStrokeGradEditor.gradEnabled
            Text {
                text: "Color de Borde"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                Layout.fillWidth: true
            }
            Rectangle {
                width: 36; height: 20; radius: 4
                color: root.stateRef.resolvedStrokeColor
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
                border.width: 1
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6
            visible: !mediaArtStrokeGradEditor.gradEnabled

            readonly property var strokePalette: [
                { key: "accent",     col: Theme.accent },
                { key: "text",       col: Theme.text },
                { key: "color1",     col: Theme.color1 },
                { key: "color2",     col: Theme.color2 },
                { key: "color3",     col: Theme.color3 },
                { key: "color4",     col: Theme.color4 },
                { key: "color5",     col: Theme.color5 },
                { key: "surface",    col: Theme.surface },
                { key: "white",      col: "#ffffff" },
                { key: "black",      col: "#000000" }
            ]

            Repeater {
                model: parent.strokePalette
                delegate: Rectangle {
                    width: 22; height: 22; radius: 11
                    color: modelData.col
                    border.color: (!root.stateRef.isCustomStrokeColor && root.stateRef.strokeColorChoice === modelData.key) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2)
                    border.width: (!root.stateRef.isCustomStrokeColor && root.stateRef.strokeColorChoice === modelData.key) ? 2.5 : 1
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.stateRef.isCustomStrokeColor = false
                            root.stateRef.strokeColorChoice = modelData.key
                        }
                    }
                }
            }
        }

        SquishySwitch {
            label: "Ajuste Fino HSV (Borde)"
            visible: !mediaArtStrokeGradEditor.gradEnabled
            checked: root.stateRef.isCustomStrokeColor
            onToggled: val => root.stateRef.isCustomStrokeColor = val
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: !mediaArtStrokeGradEditor.gradEnabled && root.stateRef.isCustomStrokeColor

            KitchenSinkSlider {
                label: "Tono del Borde (Hue)"
                value: Math.round(root.stateRef.customStrokeHue * 360)
                from: 0; to: 360; stepSize: 1; suffix: "°"
                onValueModified: val => { root.stateRef.customStrokeHue = val / 360.0; root.stateRef.updateStrokeHexFromHsv() }
            }
            KitchenSinkSlider {
                label: "Saturación del Borde"
                value: Math.round(root.stateRef.customStrokeSat * 100)
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => { root.stateRef.customStrokeSat = val / 100.0; root.stateRef.updateStrokeHexFromHsv() }
            }
            KitchenSinkSlider {
                label: "Brillo del Borde (Value)"
                value: Math.round(root.stateRef.customStrokeVal * 100)
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => { root.stateRef.customStrokeVal = val / 100.0; root.stateRef.updateStrokeHexFromHsv() }
            }
        }
    }
}
