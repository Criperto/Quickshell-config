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
    spacing: 12
    visible: !!(root.stateRef && root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "wallpaper_mask")

    readonly property var activeExpressions: (root.stateRef && root.stateRef.expressions) ? root.stateRef.expressions : ({})
    readonly property var expressionPropKeys: {
        var keys = []
        if (activeExpressions) {
            for (var k in activeExpressions) {
                if (activeExpressions[k] && String(activeExpressions[k]).trim() !== "") {
                    keys.push(k)
                }
            }
        }
        return keys
    }
    readonly property bool hasExpressionProps: expressionPropKeys.length > 0

    property string selectedPropKey: (root.stateRef && root.stateRef.selectedMotionProperty) ? root.stateRef.selectedMotionProperty : ""
    readonly property string effPropKey: {
        if (selectedPropKey !== "" && expressionPropKeys.indexOf(selectedPropKey) !== -1) {
            return selectedPropKey
        }
        return hasExpressionProps ? expressionPropKeys[0] : ""
    }

    readonly property var currentMotion: (root.stateRef && effPropKey !== "") ? root.stateRef.getPropertyMotion(effPropKey) : null
    readonly property bool hasCustomMotion: currentMotion !== null && typeof currentMotion === "object"

    readonly property real defaultEps: LockExpressionEngine.getDefaultEpsilon(effPropKey)
    readonly property real currentSpring: (hasCustomMotion && currentMotion.spring !== undefined) ? Number(currentMotion.spring) : 10.0
    readonly property real currentDamping: (hasCustomMotion && currentMotion.damping !== undefined) ? Number(currentMotion.damping) : 0.65
    readonly property real currentMass: (hasCustomMotion && currentMotion.mass !== undefined) ? Number(currentMotion.mass) : 1.0
    readonly property real currentEpsilon: (hasCustomMotion && currentMotion.epsilon !== undefined) ? Number(currentMotion.epsilon) : defaultEps

    function updateMotion(k, d, m, eps) {
        if (!root.stateRef || effPropKey === "") return
        root.stateRef.setPropertyMotion(effPropKey, {
            type: "spring",
            spring: k,
            damping: d,
            mass: m,
            epsilon: eps
        })
    }

    function resetMotion() {
        if (!root.stateRef || effPropKey === "") return
        root.stateRef.setPropertyMotion(effPropKey, null)
    }

    SectionDivider { label: I18n.t("lockscreen.editor.motion.title", "Kinematic Motion (Spring)") }

    // Si no hay expresiones activas
    Text {
        visible: !root.hasExpressionProps
        text: I18n.t("lockscreen.editor.motion.empty_hint", "No property has an active expression on this element. Assign an expression in the controls above to tune its spring physics.")
        color: Theme.muted
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
        font { family: Theme.fontFamily; pixelSize: 10 }
    }

    // Contenido cuando sí hay expresiones activas
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        visible: root.hasExpressionProps

        // Selector de Propiedad
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: I18n.t("lockscreen.editor.motion.prop_label", "Property to configure:")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: root.expressionPropKeys
                    delegate: Rectangle {
                        id: propChip
                        required property string modelData
                        readonly property bool isSelected: root.effPropKey === modelData
                        readonly property bool hasCustom: root.stateRef && (root.stateRef.getPropertyMotion(modelData) !== null)

                        implicitWidth: chipRow.implicitWidth + 14
                        height: 24
                        radius: 6
                        color: isSelected
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        RowLayout {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 5

                            Rectangle {
                                width: 5
                                height: 5
                                radius: 2.5
                                color: propChip.hasCustom ? Theme.accent : Theme.muted
                                visible: propChip.hasCustom
                            }

                            Text {
                                text: propChip.modelData
                                color: propChip.isSelected ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 10; bold: propChip.isSelected }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.selectedPropKey = propChip.modelData
                                if (root.stateRef) root.stateRef.selectedMotionProperty = propChip.modelData
                            }
                        }
                    }
                }
            }
        }

        // Fila de Botones Preset + Reset
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            component PresetButton: Rectangle {
                id: pb
                property string label: ""
                property real pSpring: 10
                property real pDamping: 0.65
                property real pMass: 1.0

                Layout.fillWidth: true
                height: 26
                radius: 6
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, pbMA.containsMouse ? 0.12 : 0.06)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: pb.label
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }

                MouseArea {
                    id: pbMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.updateMotion(pb.pSpring, pb.pDamping, pb.pMass, root.defaultEps)
                    }
                }
            }

            PresetButton {
                label: I18n.t("lockscreen.editor.motion.soft", "Soft")
                pSpring: 6.0
                pDamping: 0.8
                pMass: 1.0
            }

            PresetButton {
                label: I18n.t("lockscreen.editor.motion.snappy", "Snappy")
                pSpring: 14.0
                pDamping: 0.7
                pMass: 1.0
            }

            PresetButton {
                label: I18n.t("lockscreen.editor.motion.bouncy", "Bouncy")
                pSpring: 10.0
                pDamping: 0.35
                pMass: 1.0
            }

            Rectangle {
                id: btnReset
                Layout.fillWidth: true
                height: 26
                radius: 6
                color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, resetMA.containsMouse ? 0.2 : 0.08)
                border.color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.25)
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: I18n.t("lockscreen.editor.motion.reset", "Reset")
                    color: Theme.danger
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }

                MouseArea {
                    id: resetMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.resetMotion()
                    }
                }
            }
        }

        // 4 Sliders
        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.motion.spring", "Stiffness (Spring)")
            value: root.currentSpring
            from: 1.0; to: 50.0; stepSize: 0.5; decimals: 1
            onValueModified: val => root.updateMotion(val, root.currentDamping, root.currentMass, root.currentEpsilon)
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.motion.damping", "Damping")
            value: root.currentDamping
            from: 0.05; to: 1.5; stepSize: 0.05; decimals: 2
            onValueModified: val => root.updateMotion(root.currentSpring, val, root.currentMass, root.currentEpsilon)
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.motion.mass", "Mass")
            value: root.currentMass
            from: 0.1; to: 5.0; stepSize: 0.1; decimals: 1
            onValueModified: val => root.updateMotion(root.currentSpring, root.currentDamping, val, root.currentEpsilon)
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.motion.epsilon", "Stop Threshold (Epsilon)")
            value: root.currentEpsilon
            from: 0.0001; to: 5.0; stepSize: 0.001; decimals: 4
            onValueModified: val => root.updateMotion(root.currentSpring, root.currentDamping, root.currentMass, val)
        }
    }
}
