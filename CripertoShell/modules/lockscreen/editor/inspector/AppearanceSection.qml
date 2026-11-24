import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 8

    SectionDivider { label: "Color del Elemento" }

    readonly property bool isWeatherIcon: root.stateRef && root.stateRef.selectedObject && root.stateRef.selectedObject.type === "weather_icon"
    readonly property bool isWeatherColorLocked: isWeatherIcon && WeatherConfig.useColoredIcons

    // Aviso de Iconos a Color (weather.conf)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: lockCol.implicitHeight + 16
        radius: 8
        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
        border.color: Theme.accent
        border.width: 1
        visible: root.isWeatherColorLocked

        ColumnLayout {
            id: lockCol
            anchors.fill: parent
            anchors.margins: 8
            spacing: 4

            RowLayout {
                spacing: 6
                Image {
                    width: 13; height: 13
                    source: Theme.iconsPath + "weather/sunny.svg"
                    sourceSize: Qt.size(13, 13)
                }
                Text {
                    text: "Modo Color Activo"
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                }
            }
            Text {
                text: "Los iconos meteorológicos se muestran a todo color según weather.conf. Para personalizar el color, desactiva 'Iconos meteorológicos en color' en la configuración del clima."
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 10 }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }

    ColumnLayout {
        id: colorControlsCol
        Layout.fillWidth: true
        spacing: 8
        enabled: !root.isWeatherColorLocked
        opacity: root.isWeatherColorLocked ? 0.45 : 1.0

        GradientEditorSection {
            id: appearanceFillGradEditor
            stateRef: root.stateRef
            targetProperty: "gradient"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: !appearanceFillGradEditor.gradEnabled

            ColorExpressionInput {
                label: "Color / Expresión"
                propertyKey: "textColor"
                stateRef: root.stateRef
                currentColor: root.stateRef.resolvedTextColor
                currentHex: root.stateRef.customHex
            }

    // Paleta Dinámica Theme.qml
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Text { text: "Paleta Semántica del Sistema (Pywal):"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

        Flow {
            Layout.fillWidth: true
            spacing: 6

            readonly property var themePalette: [
                { key: "text", col: Theme.text },
                { key: "accent", col: Theme.accent },
                { key: "mediaAccent", col: LockEnv.mediaAccent },
                { key: "color1", col: Theme.color1 },
                { key: "color2", col: Theme.color2 },
                { key: "color3", col: Theme.color3 },
                { key: "color4", col: Theme.color4 },
                { key: "color5", col: Theme.color5 },
                { key: "color6", col: Theme.color6 },
                { key: "color7", col: Theme.color7 },
                { key: "color8", col: Theme.color8 },
                { key: "color9", col: Theme.color9 },
                { key: "color10", col: Theme.color10 },
                { key: "color11", col: Theme.color11 },
                { key: "color12", col: Theme.color12 },
                { key: "color13", col: Theme.color13 },
                { key: "color14", col: Theme.color14 },
                { key: "color15", col: Theme.color15 },
                { key: "background", col: Theme.background },
                { key: "white", col: "#ffffff" },
                { key: "black", col: "#000000" }
            ]

            Repeater {
                model: parent.themePalette

                delegate: Rectangle {
                    width: 22; height: 22; radius: 11
                    color: modelData.col
                    border.color: (!root.stateRef.isCustomColor && root.stateRef.textColorChoice === modelData.key) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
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
    }

    SquishySwitch {
        label: "Ajuste Fino HSV Dinámico"
        checked: root.stateRef.isCustomColor
        onToggled: val => root.stateRef.isCustomColor = val
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.stateRef.isCustomColor
        spacing: 8

        // Slider Tono (Hue) con Arcoíris
        KitchenSinkSlider {
            label: "Tono (Hue)"
            value: root.stateRef.customHue * 360
            from: 0; to: 360; stepSize: 1; suffix: "°"
            thumbCustomColor: Qt.hsva(root.stateRef.customHue, 1, 1, 1)
            customTrackGradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.00; color: "#ff0000" }
                GradientStop { position: 0.17; color: "#ffff00" }
                GradientStop { position: 0.33; color: "#00ff00" }
                GradientStop { position: 0.50; color: "#00ffff" }
                GradientStop { position: 0.67; color: "#0000ff" }
                GradientStop { position: 0.83; color: "#ff00ff" }
                GradientStop { position: 1.00; color: "#ff0000" }
            }
            onValueModified: val => { root.stateRef.customHue = val / 360.0; root.stateRef.updateHexFromHsv() }
        }

        // Slider Saturación reactivo
        KitchenSinkSlider {
            label: "Saturación"
            value: root.stateRef.customSat * 100
            from: 0; to: 100; stepSize: 1; suffix: "%"
            thumbCustomColor: Qt.hsva(root.stateRef.customHue, root.stateRef.customSat, root.stateRef.customVal, 1)
            customTrackGradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.hsva(root.stateRef.customHue, 0.0, root.stateRef.customVal, 1.0) }
                GradientStop { position: 1.0; color: Qt.hsva(root.stateRef.customHue, 1.0, root.stateRef.customVal, 1.0) }
            }
            onValueModified: val => { root.stateRef.customSat = val / 100.0; root.stateRef.updateHexFromHsv() }
        }

        // Slider Brillo (Value) reactivo
        KitchenSinkSlider {
            label: "Brillo (Value)"
            value: root.stateRef.customVal * 100
            from: 0; to: 100; stepSize: 1; suffix: "%"
            thumbCustomColor: Qt.hsva(root.stateRef.customHue, root.stateRef.customSat, root.stateRef.customVal, 1)
            customTrackGradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#000000" }
                GradientStop { position: 1.0; color: Qt.hsva(root.stateRef.customHue, root.stateRef.customSat, 1.0, 1.0) }
            }
            onValueModified: val => { root.stateRef.customVal = val / 100.0; root.stateRef.updateHexFromHsv() }
        }
    }
    }

    // Contorno / Borde + Degradado de Borde (Reloj, Texto, Tarjetas)
    SectionDivider {
        label: "Contorno / Borde"
        visible: root.stateRef && root.stateRef.selectedObject && !WidgetRegistry.isWeatherIcon(root.stateRef.selectedObject.type) && !WidgetRegistry.isPowerButton(root.stateRef.selectedObject.type) && !WidgetRegistry.isMediaButton(root.stateRef.selectedObject.type) && root.stateRef.selectedObject.type !== "password_submit" && root.stateRef.selectedObject.type !== "password_input"
    }

    SquishySwitch {
        label: "Habilitar Contorno / Borde"
        visible: root.stateRef && root.stateRef.selectedObject && !WidgetRegistry.isWeatherIcon(root.stateRef.selectedObject.type) && !WidgetRegistry.isPowerButton(root.stateRef.selectedObject.type) && !WidgetRegistry.isMediaButton(root.stateRef.selectedObject.type) && root.stateRef.selectedObject.type !== "password_submit" && root.stateRef.selectedObject.type !== "password_input"
        checked: root.stateRef ? root.stateRef.strokeEnabled : false
        onToggled: val => { if (root.stateRef) root.stateRef.strokeEnabled = val }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef && root.stateRef.strokeEnabled && root.stateRef.selectedObject && !WidgetRegistry.isWeatherIcon(root.stateRef.selectedObject.type) && !WidgetRegistry.isPowerButton(root.stateRef.selectedObject.type) && !WidgetRegistry.isMediaButton(root.stateRef.selectedObject.type) && root.stateRef.selectedObject.type !== "password_submit" && root.stateRef.selectedObject.type !== "password_input"

        KitchenSinkSlider {
            label: "Grosor del Borde"
            propertyKey: "strokeWidth"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.strokeWidth : 2.0
            from: 0.5; to: 20; stepSize: 0.5; decimals: 1; suffix: " px"
            onValueModified: val => { if (root.stateRef) root.stateRef.strokeWidth = val }
        }

        GradientEditorSection {
            id: appearanceStrokeGradEditor
            stateRef: root.stateRef
            targetProperty: "strokeGradient"
        }

        ColorExpressionInput {
            visible: !appearanceStrokeGradEditor.gradEnabled
            label: "Color de Borde / Expresión"
            propertyKey: "strokeColor"
            stateRef: root.stateRef
            currentColor: root.stateRef ? root.stateRef.resolvedStrokeColor : "#000000"
            currentHex: root.stateRef ? root.stateRef.customStrokeHex : "#000000"
        }
    }
}
}
