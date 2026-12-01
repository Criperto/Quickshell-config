import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        SectionDivider { Layout.fillWidth: true; label: I18n.t("lockscreen.editor.app.elem_color", "Element Color") }
        Rectangle {
            visible: Boolean(root.stateRef && typeof root.stateRef.isFieldMixed === "function" && (root.stateRef.isFieldMixed("textColorChoice") || root.stateRef.isFieldMixed("isCustomColor")))
            implicitWidth: appMixTxt.implicitWidth + 8
            implicitHeight: 16
            radius: 4
            color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.20)
            border.color: Theme.warning
            border.width: 1
            Text {
                id: appMixTxt
                anchors.centerIn: parent
                text: I18n.t("lockscreen.editor.mixed_badge", "Mixed")
                color: Theme.warning
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            }
        }
    }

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
                    text: I18n.t("lockscreen.editor.app.color_mode_active", "Color Mode Active")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                }
            }
            Text {
                text: I18n.t("lockscreen.editor.app.weather_color_note", "Weather icons render in full color per weather.conf. Disable 'Color weather icons' in weather settings to customize color.")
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
                label: I18n.t("lockscreen.editor.app.color_expr", "Color / Expression")
                propertyKey: "textColor"
                stateRef: root.stateRef
                currentColor: root.stateRef.resolvedTextColor
                currentHex: root.stateRef.customHex
            }

    // Paleta Dinámica Theme.qml
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Text { text: I18n.t("lockscreen.editor.app.pywal_palette", "System Semantic Palette (Pywal):"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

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
        label: I18n.t("lockscreen.editor.app.hsv_fine", "Dynamic HSV Fine Tuning")
        checked: root.stateRef.isCustomColor
        onToggled: val => root.stateRef.isCustomColor = val
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.stateRef.isCustomColor
        spacing: 8

        // Slider Tono (Hue) con Arcoíris
        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.app.hue", "Hue")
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
            label: I18n.t("lockscreen.editor.app.sat", "Saturation")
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
            label: I18n.t("lockscreen.editor.app.val", "Brightness (Value)")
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
        label: I18n.t("lockscreen.editor.app.stroke_sec", "Border / Outline")
        visible: root.stateRef && root.stateRef.selectedObject && !WidgetRegistry.isWeatherIcon(root.stateRef.selectedObject.type) && !WidgetRegistry.isPowerButton(root.stateRef.selectedObject.type) && !WidgetRegistry.isMediaButton(root.stateRef.selectedObject.type) && root.stateRef.selectedObject.type !== "password_submit" && root.stateRef.selectedObject.type !== "password_input"
    }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.app.stroke_enable", "Enable Border / Outline")
        visible: root.stateRef && root.stateRef.selectedObject && !WidgetRegistry.isWeatherIcon(root.stateRef.selectedObject.type) && !WidgetRegistry.isPowerButton(root.stateRef.selectedObject.type) && !WidgetRegistry.isMediaButton(root.stateRef.selectedObject.type) && root.stateRef.selectedObject.type !== "password_submit" && root.stateRef.selectedObject.type !== "password_input"
        checked: root.stateRef ? root.stateRef.strokeEnabled : false
        onToggled: val => { if (root.stateRef) root.stateRef.strokeEnabled = val }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef && root.stateRef.strokeEnabled && root.stateRef.selectedObject && !WidgetRegistry.isWeatherIcon(root.stateRef.selectedObject.type) && !WidgetRegistry.isPowerButton(root.stateRef.selectedObject.type) && !WidgetRegistry.isMediaButton(root.stateRef.selectedObject.type) && root.stateRef.selectedObject.type !== "password_submit" && root.stateRef.selectedObject.type !== "password_input"

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.app.stroke_width", "Border Width")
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
            label: I18n.t("lockscreen.editor.app.stroke_color_expr", "Border Color / Expression")
            propertyKey: "strokeColor"
            stateRef: root.stateRef
            currentColor: root.stateRef ? root.stateRef.resolvedStrokeColor : "#000000"
            currentHex: root.stateRef ? root.stateRef.customStrokeHex : "#000000"
        }
    }
}
}
