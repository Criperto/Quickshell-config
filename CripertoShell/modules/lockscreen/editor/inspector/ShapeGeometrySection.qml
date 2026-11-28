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

    SectionDivider { label: I18n.t("lockscreen.editor.shape.geom_title", "Geometric Shape") }

    // Tipo de forma
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Text { text: I18n.t("lockscreen.editor.shape.type", "Shape Type"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
        Flow {
            Layout.fillWidth: true
            spacing: 4

            component ShapeTypeBtn: Rectangle {
                id: stb
                property string shapeId: ""
                property string label: ""
                readonly property bool isSelected: stb.shapeId === "triangle" ? (root.stateRef.shapeType === "triangle" || root.stateRef.shapeType === "polygon") : (root.stateRef.shapeType === stb.shapeId)
                implicitWidth: stbTxt.implicitWidth + 14; height: 26; radius: 6
                color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                Text { id: stbTxt; anchors.centerIn: parent; text: stb.label; color: stb.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 10; bold: stb.isSelected } }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.stateRef.setShapeType(stb.shapeId) }
            }

            ShapeTypeBtn { shapeId: "rectangle"; label: I18n.t("lockscreen.editor.shape.rect", "⬛ Rectangle") }
            ShapeTypeBtn { shapeId: "circle"; label: I18n.t("lockscreen.editor.shape.circle", "⬤ Circle") }
            ShapeTypeBtn { shapeId: "triangle"; label: I18n.t("lockscreen.editor.shape.poly", "▲ Polygon") }
            ShapeTypeBtn { shapeId: "star"; label: I18n.t("lockscreen.editor.shape.star", "★ Star") }
        }
    }

    // Máscara de Profundidad (Depth Cutout)
    MaskingSection {
        stateRef: root.stateRef
    }

    // Color de Relleno
    SectionDivider {
        label: root.stateRef.isMask ? I18n.t("lockscreen.editor.shape.mask_grad_title", "Mask Opacity / Gradient") : I18n.t("lockscreen.editor.shape.fill_col_title", "Fill Color")
    }

    // Aviso y botón rápido cuando la figura actúa como Máscara de recorte
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: maskGradHintCol.implicitHeight + 14
        radius: 8
        visible: root.stateRef.isMask
        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
        border.width: 1

        ColumnLayout {
            id: maskGradHintCol
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 7 }
            spacing: 6

            Text {
                text: I18n.t("lockscreen.editor.shape.mask_fade_desc", "Gradient opacity (100% → 0%) gradually fades elements clipped by this mask.")
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 9 }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Rectangle {
                Layout.fillWidth: true
                height: 22
                radius: 5
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                border.color: Theme.accent
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    text: I18n.t("lockscreen.editor.shape.apply_v_fade", "Apply 100% → 0% Fade (Vertical)")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var fadeGrad = {
                            enabled: true,
                            type: "linear",
                            p0x: 0.5, p0y: 0.0,
                            p1x: 0.5, p1y: 1.0,
                            p2x: 1.0, p2y: 0.0,
                            stops: [
                                { pos: 0.0, colorChoice: "white", isCustom: true, hex: "#ffffff", alpha: 1.0 },
                                { pos: 1.0, colorChoice: "white", isCustom: true, hex: "#ffffff", alpha: 0.0 }
                            ]
                        }
                        root.stateRef.activeGradientTarget = "fill"
                        root.stateRef.gradientInspectorOpen = true
                        root.stateRef.gradient = fadeGrad
                        root.stateRef.syncToSelectedObject(true)
                        root.stateRef.pushHistorySnapshot(I18n.t("lockscreen.editor.shape.undo_fade", "Apply Mask Opacity Gradient"))
                    }
                }
            }
        }
    }

    GradientEditorSection {
        id: shapeFillGradEditor
        stateRef: root.stateRef
        targetProperty: "gradient"
    }

    // Opacidad de relleno
    KitchenSinkSlider {
        visible: !root.stateRef.isMask && !shapeFillGradEditor.gradEnabled
        label: I18n.t("lockscreen.editor.shape.fill_opacity", "Fill Opacity")
        propertyKey: "fillAlpha"
        stateRef: root.stateRef
        value: root.stateRef.fillAlpha
        from: 0.0; to: 1.0; stepSize: 0.01; decimals: 2; suffix: ""
        onValueModified: val => root.stateRef.fillAlpha = val
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        visible: !root.stateRef.isMask && !shapeFillGradEditor.gradEnabled

        // Muestra del color actual con alpha y campo de expresión
        ColorExpressionInput {
            label: I18n.t("lockscreen.editor.shape.fill_col_expr", "Fill Color / Expression")
            propertyKey: "fillColor"
            stateRef: root.stateRef
            currentColor: Qt.hsva(root.stateRef.resolvedTextColor.hsvHue,
                                  root.stateRef.resolvedTextColor.hsvSaturation,
                                  root.stateRef.resolvedTextColor.hsvValue,
                                  root.stateRef.fillAlpha)
            currentHex: root.stateRef.customHex
        }

        // Paleta semántica de Theme.qml
        Flow {
            Layout.fillWidth: true
            spacing: 6

            readonly property var shapePalette: [
                { key: "text",       col: Theme.text },
                { key: "accent",     col: Theme.accent },
                { key: "color1",     col: Theme.color1 },
                { key: "color2",     col: Theme.color2 },
                { key: "color3",     col: Theme.color3 },
                { key: "color4",     col: Theme.color4 },
                { key: "color5",     col: Theme.color5 },
                { key: "color6",     col: Theme.color6 },
                { key: "color7",     col: Theme.color7 },
                { key: "color8",     col: Theme.color8 },
                { key: "color9",     col: Theme.color9 },
                { key: "color10",    col: Theme.color10 },
                { key: "color11",    col: Theme.color11 },
                { key: "color12",    col: Theme.color12 },
                { key: "color13",    col: Theme.color13 },
                { key: "color14",    col: Theme.color14 },
                { key: "color15",    col: Theme.color15 },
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
            label: I18n.t("lockscreen.editor.shape.hsv_fine", "HSV Fine Tuning")
            checked: root.stateRef.isCustomColor
            onToggled: val => root.stateRef.isCustomColor = val
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: root.stateRef.isCustomColor

            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.shape.hue", "Hue")
                value: root.stateRef.customHue * 360
                from: 0; to: 360; stepSize: 1; suffix: "°"
                customTrackGradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0;   color: "#ff0000" }
                    GradientStop { position: 0.167; color: "#ffff00" }
                    GradientStop { position: 0.333; color: "#00ff00" }
                    GradientStop { position: 0.5;   color: "#00ffff" }
                    GradientStop { position: 0.667; color: "#0000ff" }
                    GradientStop { position: 0.833; color: "#ff00ff" }
                    GradientStop { position: 1.0;   color: "#ff0000" }
                }
                onValueModified: val => { root.stateRef.customHue = val / 360.0; root.stateRef.updateHexFromHsv() }
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.shape.sat", "Saturation")
                value: root.stateRef.customSat * 100
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => { root.stateRef.customSat = val / 100.0; root.stateRef.updateHexFromHsv() }
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.shape.val", "Brightness (Value)")
                value: root.stateRef.customVal * 100
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => { root.stateRef.customVal = val / 100.0; root.stateRef.updateHexFromHsv() }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef.shapeType === "rectangle"

        Text { text: I18n.t("lockscreen.editor.shape.corners", "Corner Radius"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10; bold: true } }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.shape.ind_corners", "Independent corner radius")
            checked: root.stateRef.radiusIndependent
            onToggled: val => root.stateRef.radiusIndependent = val
        }

        // Modo Unificado
        KitchenSinkSlider {
            visible: !root.stateRef.radiusIndependent
            label: I18n.t("lockscreen.editor.shape.unified_rad", "Unified Radius")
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
                label: I18n.t("lockscreen.editor.shape.tl", "Top Left")
                propertyKey: "radiusTopLeft"
                stateRef: root.stateRef
                value: root.stateRef.radiusTopLeft
                from: 0; to: 300; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.setCornerRadius("tl", val)
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.shape.tr", "Top Right")
                propertyKey: "radiusTopRight"
                stateRef: root.stateRef
                value: root.stateRef.radiusTopRight
                from: 0; to: 300; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.setCornerRadius("tr", val)
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.shape.br", "Bottom Right")
                propertyKey: "radiusBottomRight"
                stateRef: root.stateRef
                value: root.stateRef.radiusBottomRight
                from: 0; to: 300; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.setCornerRadius("br", val)
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.shape.bl", "Bottom Left")
                propertyKey: "radiusBottomLeft"
                stateRef: root.stateRef
                value: root.stateRef.radiusBottomLeft
                from: 0; to: 300; stepSize: 1; suffix: " px"
                onValueModified: val => root.stateRef.setCornerRadius("bl", val)
            }
        }
    }

    // Opciones de Círculo / Arco (Figma Style)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef.shapeType === "circle"

        Text { text: I18n.t("lockscreen.editor.shape.arc_sec", "Arc / Circle Properties"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10; bold: true } }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.shape.inner_rad", "Inner Radius (Ratio)")
            propertyKey: "circleRatio"
            stateRef: root.stateRef
            value: Math.round(root.stateRef.circleRatio * 100)
            from: 0; to: 95; stepSize: 1; suffix: "%"
            onValueModified: val => root.stateRef.circleRatio = val / 100.0
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.shape.start_angle", "Start Angle")
            propertyKey: "circleStart"
            stateRef: root.stateRef
            value: root.stateRef.circleStart
            from: 0; to: 360; stepSize: 1; suffix: "°"
            onValueModified: val => root.stateRef.circleStart = val
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.shape.sweep", "Sweep / Arc")
            propertyKey: "circleSweep"
            stateRef: root.stateRef
            value: root.stateRef.circleSweep
            from: 1; to: 360; stepSize: 1; suffix: "°"
            onValueModified: val => root.stateRef.circleSweep = val
        }
    }

    // Opciones de Polígono / Triángulo
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef.shapeType === "triangle" || root.stateRef.shapeType === "polygon"

        Text { text: I18n.t("lockscreen.editor.shape.poly_sec", "Polygon Properties"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10; bold: true } }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.shape.sides", "Side Count")
            propertyKey: "polygonSides"
            stateRef: root.stateRef
            value: root.stateRef.polygonSides
            from: 3; to: 30; stepSize: 1; suffix: " lados"
            onValueModified: val => root.stateRef.polygonSides = Math.round(val)
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.shape.poly_rad", "Corner Radius")
            propertyKey: "polygonRadius"
            stateRef: root.stateRef
            value: root.stateRef.polygonRadius
            from: 0; to: 150; stepSize: 1; suffix: " px"
            onValueModified: val => root.stateRef.polygonRadius = val
        }
    }

    // Opciones de Estrella
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef.shapeType === "star"

        Text { text: I18n.t("lockscreen.editor.shape.star_sec", "Star Properties"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10; bold: true } }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.shape.points", "Point Count")
            propertyKey: "starPoints"
            stateRef: root.stateRef
            value: root.stateRef.starPoints
            from: 3; to: 30; stepSize: 1; suffix: " puntas"
            onValueModified: val => root.stateRef.starPoints = Math.round(val)
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.shape.star_ratio", "Inner Ratio")
            propertyKey: "starRatio"
            stateRef: root.stateRef
            value: Math.round(root.stateRef.starRatio * 100)
            from: 5; to: 95; stepSize: 1; suffix: "%"
            onValueModified: val => root.stateRef.starRatio = val / 100.0
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.shape.curv_rad", "Curvature Radius")
            propertyKey: "starRadius"
            stateRef: root.stateRef
            value: root.stateRef.starRadius
            from: 0; to: 150; stepSize: 1; suffix: " px"
            onValueModified: val => root.stateRef.starRadius = val
        }
    }

    // Borde y Contorno de Forma
    SectionDivider {
        label: I18n.t("lockscreen.editor.shape.stroke_sec", "Border & Outline")
        visible: !root.stateRef.isMask
    }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.shape.stroke_enable", "Enable Border / Outline")
        visible: !root.stateRef.isMask
        checked: root.stateRef.strokeEnabled
        onToggled: val => root.stateRef.strokeEnabled = val
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: !root.stateRef.isMask && root.stateRef.strokeEnabled

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.shape.stroke_width", "Border Width")
            propertyKey: "strokeWidth"
            stateRef: root.stateRef
            value: root.stateRef.strokeWidth
            from: 0.5; to: 30; stepSize: 0.5; decimals: 1; suffix: " px"
            onValueModified: val => root.stateRef.strokeWidth = val
        }

        GradientEditorSection {
            id: shapeStrokeGradEditor
            stateRef: root.stateRef
            targetProperty: "strokeGradient"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: !shapeStrokeGradEditor.gradEnabled

            // Muestra de color actual de borde y campo de expresión
            ColorExpressionInput {
                label: I18n.t("lockscreen.editor.shape.stroke_col_expr", "Border Color / Expression")
                propertyKey: "strokeColor"
                stateRef: root.stateRef
                currentColor: root.stateRef.resolvedStrokeColor
                currentHex: root.stateRef.customStrokeHex
            }

        // Paleta semántica Theme para el borde
        Flow {
            Layout.fillWidth: true
            spacing: 6

            readonly property var strokePalette: [
                { key: "accent",     col: Theme.accent },
                { key: "text",       col: Theme.text },
                { key: "color1",     col: Theme.color1 },
                { key: "color2",     col: Theme.color2 },
                { key: "color3",     col: Theme.color3 },
                { key: "color4",     col: Theme.color4 },
                { key: "color5",     col: Theme.color5 },
                { key: "color6",     col: Theme.color6 },
                { key: "color7",     col: Theme.color7 },
                { key: "color8",     col: Theme.color8 },
                { key: "color9",     col: Theme.color9 },
                { key: "color10",    col: Theme.color10 },
                { key: "color11",    col: Theme.color11 },
                { key: "color12",    col: Theme.color12 },
                { key: "color13",    col: Theme.color13 },
                { key: "color14",    col: Theme.color14 },
                { key: "color15",    col: Theme.color15 },
                { key: "background", col: Theme.background },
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

        // Toggle HSV fino para borde
        SquishySwitch {
            label: I18n.t("lockscreen.editor.shape.stroke_hsv", "Border HSV Fine Tuning")
            checked: root.stateRef.isCustomStrokeColor
            onToggled: val => root.stateRef.isCustomStrokeColor = val
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: root.stateRef.isCustomStrokeColor

            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.shape.stroke_hue", "Border Hue")
                value: root.stateRef.customStrokeHue * 360
                from: 0; to: 360; stepSize: 1; suffix: "°"
                customTrackGradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0;   color: "#ff0000" }
                    GradientStop { position: 0.167; color: "#ffff00" }
                    GradientStop { position: 0.333; color: "#00ff00" }
                    GradientStop { position: 0.5;   color: "#00ffff" }
                    GradientStop { position: 0.667; color: "#0000ff" }
                    GradientStop { position: 0.833; color: "#ff00ff" }
                    GradientStop { position: 1.0;   color: "#ff0000" }
                }
                onValueModified: val => { root.stateRef.customStrokeHue = val / 360.0; root.stateRef.updateStrokeHexFromHsv() }
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.shape.stroke_sat", "Border Saturation")
                value: root.stateRef.customStrokeSat * 100
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => { root.stateRef.customStrokeSat = val / 100.0; root.stateRef.updateStrokeHexFromHsv() }
            }
            KitchenSinkSlider {
                label: I18n.t("lockscreen.editor.shape.stroke_val", "Border Brightness (Value)")
                value: root.stateRef.customStrokeVal * 100
                from: 0; to: 100; stepSize: 1; suffix: "%"
                onValueModified: val => { root.stateRef.customStrokeVal = val / 100.0; root.stateRef.updateStrokeHexFromHsv() }
            }
        }
        }
    }

    // Alineación en Campo de Contraseña (Glifo)
    PasswordGlyphAlignmentSection {
        stateRef: root.stateRef
        visible: !root.stateRef.isMask
    }
}
