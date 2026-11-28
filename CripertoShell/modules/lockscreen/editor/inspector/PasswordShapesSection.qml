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

    SectionDivider { label: I18n.t("lockscreen.editor.wsec.pwd_shapes_title", "Password Shapes") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.pwd_shake_on_fail", "Shake on wrong password")
        checked: root.stateRef ? root.stateRef.authShakeOnFail : true
        onToggled: val => {
            if (root.stateRef) root.stateRef.authShakeOnFail = val
        }
    }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.wsec.use_custom_shapes", "Use Custom Shapes")
        checked: root.stateRef.useCustomShapes
        onToggled: val => {
            if (root.stateRef.selectedObjectId) {
                root.stateRef.togglePasswordCustomShapes(root.stateRef.selectedObjectId, val)
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        visible: root.stateRef.useCustomShapes

        Text {
            text: I18n.t("lockscreen.editor.wsec.pwd_shapes_desc", "The field will render shapes defined in the special 'Password Shapes' group. Subgroups inside act as a single composite shape.")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 10 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        // Botón para saltar y seleccionar el grupo de formas en el canvas
        Rectangle {
            Layout.fillWidth: true
            height: 32
            radius: 8
            color: jumpArea.containsMouse
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
            border.width: 1

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120 }
            }

            RowLayout {
                anchors.centerIn: parent
                spacing: 8

                Image {
                    width: 13; height: 13
                    source: Theme.iconsPath + "crop.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: root.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }

                Text {
                    text: I18n.t("lockscreen.editor.wsec.edit_canvas", "Edit Shapes on Canvas")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                }
            }

            MouseArea {
                id: jumpArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef.glyphGroupId) {
                        root.stateRef.selectObject(root.stateRef.glyphGroupId, false)
                    }
                }
            }
        }

        // Modo de distribución
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: I18n.t("lockscreen.editor.wsec.dist_mode", "Distribution Mode:")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                component DistChip: Rectangle {
                    id: dc
                    property string distId: "cycle"
                    property string label: ""
                    readonly property bool isCur: (root.stateRef.glyphDistribution || "cycle") === distId

                    Layout.fillWidth: true
                    height: 28
                    radius: 6
                    color: isCur
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isCur ? Theme.accent : "transparent"
                    border.width: 1

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 120 }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: dc.label
                        color: dc.isCur ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 11; bold: dc.isCur }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stateRef.glyphDistribution = dc.distId
                    }
                }

                DistChip { distId: "cycle"; label: I18n.t("lockscreen.editor.wsec.dist_cycle", "Cycle") }
                DistChip { distId: "random"; label: I18n.t("lockscreen.editor.wsec.dist_random", "Random") }
            }
        }

        // Slider para Tamaño de Glifo
        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.wsec.glyph_size", "Glyph Size")
            propertyKey: "glyphSize"
            stateRef: root.stateRef
            from: 8
            to: 48
            stepSize: 1
            suffix: " px"
            value: root.stateRef.glyphSize || 14
            onValueModified: val => root.stateRef.glyphSize = val
        }

        // Slider para Espaciado
        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.wsec.glyph_spacing", "Glyph Spacing")
            propertyKey: "glyphSpacing"
            stateRef: root.stateRef
            from: 2
            to: 32
            stepSize: 1
            suffix: " px"
            value: root.stateRef.glyphSpacing || 10
            onValueModified: val => root.stateRef.glyphSpacing = val
        }
    }
}
