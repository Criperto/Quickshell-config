// PasswordGlyphAlignmentSection — Panel de inspector para ajuste fino de
// alineación y centrado de glifos en el campo de contraseña.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    readonly property bool isTriangle: root.stateRef && (
        root.stateRef.shapeType === "triangle" ||
        (root.stateRef.shapeType === "polygon" && root.stateRef.polygonSides === 3)
    )

    SectionDivider { label: I18n.t("lockscreen.editor.wsec.glyph_align_title", "Password Alignment (Glyph)") }

    Text {
        text: I18n.t("lockscreen.editor.wsec.glyph_align_desc", "Fine-tune vertical and horizontal centering of this shape when rendered as a password glyph.")
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    // Slider Centrado Vertical (Offset Y)
    KitchenSinkSlider {
        label: I18n.t("lockscreen.editor.wsec.glyph_off_y", "Vertical Centering (Offset Y)")
        propertyKey: "glyphOffsetY"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.glyphOffsetY : 0.0
        from: -20.0
        to: 20.0
        stepSize: 0.5
        decimals: 1
        suffix: " px"
        onValueModified: val => {
            if (root.stateRef) {
                root.stateRef.glyphOffsetY = val
            }
        }
    }

    // Slider Centrado Horizontal (Offset X)
    KitchenSinkSlider {
        label: I18n.t("lockscreen.editor.wsec.glyph_off_x", "Horizontal Centering (Offset X)")
        propertyKey: "glyphOffsetX"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.glyphOffsetX : 0.0
        from: -20.0
        to: 20.0
        stepSize: 0.5
        decimals: 1
        suffix: " px"
        onValueModified: val => {
            if (root.stateRef) {
                root.stateRef.glyphOffsetX = val
            }
        }
    }

    // Acciones Rápidas / Presets de Alineación
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        // Botón Restablecer
        Rectangle {
            Layout.fillWidth: true
            height: 28
            radius: 6
            color: resetHov.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
            border.width: 1

            HoverHandler { id: resetHov }

            Row {
                anchors.centerIn: parent
                spacing: 5
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 11; height: 11
                    source: Theme.iconsPath + "refresh.svg"
                    sourceSize: Qt.size(11, 11)
                    layer.enabled: root.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.t("lockscreen.editor.wsec.reset_00", "Reset (0, 0)")
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef) {
                        root.stateRef.glyphOffsetY = 0.0
                        root.stateRef.glyphOffsetX = 0.0
                    }
                }
            }
        }

        // Botón Centrado Óptico para Triángulos (visible si es triángulo o polígono de 3 lados)
        Rectangle {
            Layout.fillWidth: true
            height: 28
            radius: 6
            visible: root.isTriangle
            color: optHov.hovered
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
            border.color: Theme.accent
            border.width: 1

            HoverHandler { id: optHov }

            RowLayout {
                anchors.centerIn: parent
                spacing: 4
                Image {
                    width: 11; height: 11
                    source: Theme.iconsPath + "center-focus.svg"
                    sourceSize: Qt.size(11, 11)
                    layer.enabled: root.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }
                Text {
                    text: I18n.t("lockscreen.editor.wsec.optical_center", "Optical Center (+1.8 px)")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef) {
                        root.stateRef.glyphOffsetY = 1.8
                        root.stateRef.glyphOffsetX = 0.0
                    }
                }
            }
        }
    }
}
