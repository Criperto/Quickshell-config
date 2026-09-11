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

        Text {
            text: "Elemento Objetivo a Ocultar:"
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: root.stateRef.getAvailableMaskTargets(root.stateRef.selectedObjectId)
                delegate: Rectangle {
                    id: targetBtn
                    required property var modelData
                    readonly property bool isCurrentTarget: root.stateRef.maskTargetId === modelData.id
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
                        text: (modelData.name || (modelData.type === "clock" ? "Reloj" : "Forma"))
                        color: targetBtn.isCurrentTarget ? Theme.warning : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: targetBtn.isCurrentTarget }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.stateRef.setMaskTarget(root.stateRef.selectedObjectId, targetBtn.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
