import QtQuick
import QtQuick.Layouts
import quickshell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 6

    SectionDivider { label: "Máscara de Profundidad (Depth Cutout)" }

    SquishySwitch {
        label: "Actuar como Máscara de Profundidad"
        checked: root.stateRef.isMask
        onToggled: val => {
            if (root.stateRef.selectedObjectId) {
                root.stateRef.setObjectMask(root.stateRef.selectedObjectId, val)
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.stateRef.isMask
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Elementos Objetivos a Recortar (" + (root.stateRef.maskTargetIds ? root.stateRef.maskTargetIds.length : (root.stateRef.maskTargetId ? 1 : 0)) + "):"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                Layout.fillWidth: true
            }

            Text {
                text: "Todos"
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var avail = root.stateRef.getAvailableMaskTargets(root.stateRef.selectedObjectId)
                        for (var a = 0; a < avail.length; a++) {
                            root.stateRef.addMaskTarget(root.stateRef.selectedObjectId, avail[a].id)
                        }
                    }
                }
            }

            Text {
                text: "·"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9 }
            }

            Text {
                text: "Limpiar"
                color: Theme.danger
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var targets = (root.stateRef.maskTargetIds || (root.stateRef.maskTargetId ? [root.stateRef.maskTargetId] : [])).slice()
                        for (var t = 0; t < targets.length; t++) {
                            root.stateRef.removeMaskTarget(root.stateRef.selectedObjectId, targets[t])
                        }
                    }
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: root.stateRef.getAvailableMaskTargets(root.stateRef.selectedObjectId)
                delegate: Rectangle {
                    id: targetBtn
                    required property var modelData
                    readonly property bool isCurrentTarget: {
                        if (!root.stateRef) return false
                        var list = root.stateRef.maskTargetIds || (root.stateRef.maskTargetId ? [root.stateRef.maskTargetId] : [])
                        return list.indexOf(modelData.id) !== -1
                    }
                    implicitWidth: targetBtnTxt.implicitWidth + 16
                    height: 26
                    radius: 6
                    color: isCurrentTarget
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.3)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.color: isCurrentTarget ? Theme.warning : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                    border.width: isCurrentTarget ? 1.5 : 1

                    Text {
                        id: targetBtnTxt
                        anchors.centerIn: parent
                        text: (targetBtn.isCurrentTarget ? "✓ " : "") + (modelData.name || (modelData.type === "clock" ? "Reloj" : "Forma"))
                        color: targetBtn.isCurrentTarget ? Theme.warning : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: targetBtn.isCurrentTarget }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.stateRef.toggleMaskTarget(root.stateRef.selectedObjectId, targetBtn.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
