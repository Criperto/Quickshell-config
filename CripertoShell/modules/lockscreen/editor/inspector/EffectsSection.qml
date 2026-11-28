import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef
    property bool isGlobalParallaxEnabled: true
    property string sectionFilter: "all" // "all" | "parallax" | "blur" | "liquid_glass" | "shadow"

    Layout.fillWidth: true
    spacing: 10

    // Parallax del Fondo
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.sectionFilter === "all" || root.sectionFilter === "parallax"

        SectionDivider { label: I18n.t("lockscreen.editor.fx.bg_parallax", "Background Parallax"); visible: root.sectionFilter === "all" }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: warnCol.implicitHeight + 16
            radius: 8
            color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.15)
            border.color: Theme.warning
            border.width: 1
            visible: !root.isGlobalParallaxEnabled

            ColumnLayout {
                id: warnCol
                anchors { fill: parent; margins: 8 }
                spacing: 4

                RowLayout {
                    spacing: 6
                    Image {
                        width: 14; height: 14
                        source: Theme.iconsPath + "alert.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: root.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                    }
                    Text {
                        text: I18n.t("lockscreen.editor.fx.parallax_off_title", "Parallax Disabled on Background")
                        color: Theme.warning
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    }
                }
                Text {
                    text: I18n.t("lockscreen.editor.fx.parallax_off_desc", "Parallax is disabled in Background settings. Enable background parallax to allow tracking.")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 10 }
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.fx.follow_parallax", "Follow Background Parallax")
            enabled: root.isGlobalParallaxEnabled
            checked: root.isGlobalParallaxEnabled && root.stateRef.parallaxFollow
            onToggled: val => {
                if (root.isGlobalParallaxEnabled) {
                    root.stateRef.parallaxFollow = val
                }
            }
        }

        KitchenSinkSlider {
            visible: root.isGlobalParallaxEnabled && root.stateRef.parallaxFollow
            label: I18n.t("lockscreen.editor.fx.depth_factor", "Depth Factor")
            propertyKey: "parallaxFactor"
            stateRef: root.stateRef
            value: root.stateRef.parallaxFactor
            from: -2.0; to: 3.0; stepSize: 0.05; decimals: 2; suffix: "x"
            onValueModified: val => root.stateRef.parallaxFactor = val
        }
    }

    // Desenfoque
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: !root.stateRef.isMask && (root.sectionFilter === "all" || root.sectionFilter === "blur")

        SectionDivider { label: I18n.t("lockscreen.editor.fx.blur_sec", "Blur"); visible: root.sectionFilter === "all" }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.fx.blur_enable", "Blur Effect")
            checked: root.stateRef.blurEnabled
            onToggled: val => root.stateRef.blurEnabled = val
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: root.stateRef.blurEnabled
            spacing: 8

            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.blur_intensity", "Blur Intensity")
                propertyKey: "blurAmount"
                stateRef: root.stateRef
                value: root.stateRef.blurAmount * 100
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => root.stateRef.blurAmount = val / 100.0
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.blur_max", "Max Blur Radius")
                propertyKey: "blurMax"
                stateRef: root.stateRef
                value: root.stateRef.blurMax
                from: 8; to: 96; stepSize: 2; suffix: " px"
                onValueModified: val => root.stateRef.blurMax = val
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.glass_tint_op", "Glass Tint Opacity")
                propertyKey: "glassTintOpacity"
                stateRef: root.stateRef
                value: root.stateRef.glassTintOpacity * 100
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => root.stateRef.glassTintOpacity = val / 100.0
            }
        }
    }

    // Liquid Glass
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: !root.stateRef.isMask && (root.sectionFilter === "all" || root.sectionFilter === "liquid_glass")

        SectionDivider { label: I18n.t("lockscreen.editor.fx.lg_sec", "Liquid Glass"); visible: root.sectionFilter === "all" }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.fx.lg_enable", "Liquid Glass Effect")
            checked: root.stateRef.liquidGlassEnabled
            onToggled: val => root.stateRef.liquidGlassEnabled = val
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: root.stateRef.liquidGlassEnabled
            spacing: 8

            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.lg_bezel", "Refraction Bezel")
                propertyKey: "liquidBezel"
                stateRef: root.stateRef
                value: root.stateRef.liquidBezel
                from: 1; to: 80; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.liquidBezel = val
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.lg_thick", "Thickness / Displacement")
                propertyKey: "liquidThickness"
                stateRef: root.stateRef
                value: root.stateRef.liquidThickness
                from: 0; to: 100; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.liquidThickness = val
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.lg_ior", "Refractive Index (IOR)")
                propertyKey: "liquidIor"
                stateRef: root.stateRef
                value: root.stateRef.liquidIor
                from: 1.0; to: 3.0; stepSize: 0.05; decimals: 2
                onValueModified: val => root.stateRef.liquidIor = val
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.lg_disp", "Chromatic Dispersion")
                propertyKey: "liquidDispersion"
                stateRef: root.stateRef
                value: root.stateRef.liquidDispersion * 100
                from: 0; to: 25; stepSize: 0.5; decimals: 1; suffix: "%"
                onValueModified: val => root.stateRef.liquidDispersion = val / 100.0
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.lg_frost", "Frosted Blur (Frost)")
                propertyKey: "liquidFrost"
                stateRef: root.stateRef
                value: root.stateRef.liquidFrost
                from: 0; to: 20; stepSize: 0.5; decimals: 1; suffix: " px"
                onValueModified: val => root.stateRef.liquidFrost = val
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.lg_sat", "Background Saturation")
                propertyKey: "liquidSaturation"
                stateRef: root.stateRef
                value: root.stateRef.liquidSaturation * 100
                from: 0; to: 250; stepSize: 5; suffix: "%"
                onValueModified: val => root.stateRef.liquidSaturation = val / 100.0
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.lg_rim", "Specular Edge Rim")
                propertyKey: "liquidRim"
                stateRef: root.stateRef
                value: root.stateRef.liquidRim * 100
                from: 0; to: 150; stepSize: 1; suffix: "%"
                onValueModified: val => root.stateRef.liquidRim = val / 100.0
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.lg_angle", "Light Angle")
                propertyKey: "liquidLightAngle"
                stateRef: root.stateRef
                value: root.stateRef.liquidLightAngle
                from: 0; to: 360; stepSize: 5; suffix: "°"
                onValueModified: val => root.stateRef.liquidLightAngle = val
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.lg_tint", "Tint Opacity")
                propertyKey: "liquidTintAmount"
                stateRef: root.stateRef
                value: root.stateRef.liquidTintAmount * 100
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => root.stateRef.liquidTintAmount = val / 100.0
            }

            // Ayuda contextual cuando hay degradado de relleno activo sobre Liquid Glass
            Rectangle {
                Layout.fillWidth: true
                visible: Boolean(root.stateRef.liquidGlassEnabled && root.stateRef.gradient && root.stateRef.gradient.enabled)
                implicitHeight: tintHintRow.implicitHeight + 12
                radius: 8
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.10)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                border.width: 1

                RowLayout {
                    id: tintHintRow
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: root.stateRef.liquidTintAmount < 0.35
                            ? I18n.t("lockscreen.editor.fx.lg_grad_hint", "The gradient will tint the glass according to this opacity.")
                            : I18n.t("lockscreen.editor.fx.lg_grad_active", "Gradient tint active over Liquid Glass.")
                        color: Theme.text
                        wrapMode: Text.Wrap
                        font { family: Theme.fontFamily; pixelSize: 9 }
                    }

                    Rectangle {
                        visible: root.stateRef.liquidTintAmount < 0.35
                        width: boostTxt.implicitWidth + 12
                        height: 20
                        radius: 5
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        border.color: Theme.accent
                        border.width: 1

                        Text {
                            id: boostTxt
                            anchors.centerIn: parent
                            text: I18n.t("lockscreen.editor.fx.lg_raise_45", "Raise to 45%")
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.stateRef.liquidTintAmount = 0.45
                        }
                    }
                }
            }
        }
    }

    // Sombra Proyectada
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: !root.stateRef.isMask && (root.sectionFilter === "all" || root.sectionFilter === "shadow")

        SectionDivider { label: I18n.t("lockscreen.editor.fx.shadow_sec", "Drop Shadow"); visible: root.sectionFilter === "all" }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.fx.shadow_enable", "Enable Drop Shadow")
            checked: root.stateRef.shadowEnabled
            onToggled: val => root.stateRef.shadowEnabled = val
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: root.stateRef.shadowEnabled
            spacing: 8

            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.shadow_x", "Offset X")
                propertyKey: "shadowOffsetX"
                stateRef: root.stateRef
                value: root.stateRef.shadowOffsetX
                from: -40; to: 40; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.shadowOffsetX = val
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.shadow_y", "Offset Y")
                propertyKey: "shadowOffsetY"
                stateRef: root.stateRef
                value: root.stateRef.shadowOffsetY
                from: -40; to: 40; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.shadowOffsetY = val
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.shadow_blur", "Blur")
                propertyKey: "shadowBlur"
                stateRef: root.stateRef
                value: root.stateRef.shadowBlur * 100
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => root.stateRef.shadowBlur = val / 100.0
            }

            // Paleta de Colores de Sombra
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text { text: I18n.t("lockscreen.editor.fx.shadow_pywal", "Shadow Color (Pywal Presets):"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    readonly property var shadowPalette: [
                        { key: "black", col: "#000000" },
                        { key: "accent", col: Theme.accent },
                        { key: "color1", col: Theme.color1 },
                        { key: "color2", col: Theme.color2 },
                        { key: "color3", col: Theme.color3 },
                        { key: "color4", col: Theme.color4 },
                        { key: "color7", col: Theme.color7 },
                        { key: "white", col: "#ffffff" }
                    ]

                    Repeater {
                        model: parent.shadowPalette

                        delegate: Rectangle {
                            width: 22; height: 22; radius: 11
                            color: modelData.col
                            border.color: (!root.stateRef.isCustomShadowColor && root.stateRef.shadowColorChoice === modelData.key) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                            border.width: (!root.stateRef.isCustomShadowColor && root.stateRef.shadowColorChoice === modelData.key) ? 2.5 : 1

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.stateRef.isCustomShadowColor = false
                                    root.stateRef.shadowColorChoice = modelData.key
                                }
                            }
                        }
                    }
                }
            }

            SquishySwitch {
                label: I18n.t("lockscreen.editor.fx.shadow_hsv", "Custom HSV Shadow Color")
                checked: root.stateRef.isCustomShadowColor
                onToggled: val => root.stateRef.isCustomShadowColor = val
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: root.stateRef.isCustomShadowColor
                spacing: 8

                KitchenSinkSlider {
                    label: I18n.t("lockscreen.editor.fx.shadow_hue", "Shadow Hue")
                    value: root.stateRef.customShadowHue * 360
                    from: 0; to: 360; stepSize: 1; suffix: "°"
                    thumbCustomColor: Qt.hsva(root.stateRef.customShadowHue, 1, 1, 1)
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
                    onValueModified: val => { root.stateRef.customShadowHue = val / 360.0; root.stateRef.updateShadowHexFromHsv() }
                }

                KitchenSinkSlider {
                    label: I18n.t("lockscreen.editor.fx.shadow_sat", "Shadow Saturation")
                    value: root.stateRef.customShadowSat * 100
                    from: 0; to: 100; stepSize: 1; suffix: "%"
                    thumbCustomColor: Qt.hsva(root.stateRef.customShadowHue, root.stateRef.customShadowSat, root.stateRef.customShadowVal, 1)
                    onValueModified: val => { root.stateRef.customShadowSat = val / 100.0; root.stateRef.updateShadowHexFromHsv() }
                }

                KitchenSinkSlider {
                    label: I18n.t("lockscreen.editor.fx.shadow_val", "Shadow Brightness (Value)")
                    value: root.stateRef.customShadowVal * 100
                    from: 0; to: 100; stepSize: 1; suffix: "%"
                    thumbCustomColor: Qt.hsva(root.stateRef.customShadowHue, root.stateRef.customShadowSat, root.stateRef.customShadowVal, 1)
                    onValueModified: val => { root.stateRef.customShadowVal = val / 100.0; root.stateRef.updateShadowHexFromHsv() }
                }
            }

            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.fx.shadow_alpha", "Shadow Opacity (Alpha)")
                propertyKey: "customShadowAlpha"
                stateRef: root.stateRef
                value: root.stateRef.customShadowAlpha * 100
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => root.stateRef.customShadowAlpha = val / 100.0
            }
        }
    }
}
