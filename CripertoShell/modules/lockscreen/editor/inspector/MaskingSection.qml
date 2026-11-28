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
    spacing: 6

    SectionDivider { label: I18n.t("lockscreen.editor.mask_section_title", "Clipping & Depth Mask") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.act_as_mask", "Act as Mask")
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
        spacing: 8

        // Selector de Modo: Recorte (Clipping) vs Calado (Cutout)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: I18n.t("lockscreen.editor.mask_mode_label", "Mask Mode:")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                // Botón Modo Recorte (Clipping)
                Rectangle {
                    id: clipBtn
                    Layout.fillWidth: true
                    height: 28
                    radius: 6
                    readonly property bool isCurrent: root.stateRef && root.stateRef.maskMode === "clipping"
                    color: isCurrent
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                        : (clipHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))
                    border.color: isCurrent ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                    border.width: isCurrent ? 1.5 : 1

                    HoverHandler { id: clipHov }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 5
                        Image {
                            width: 12; height: 12
                            source: Theme.iconsPath + "crop.svg"
                            sourceSize: Qt.size(12, 12)
                            layer.enabled: root.visible && !GamemodeService.gamemodeActive
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: clipBtn.isCurrent ? Theme.accent : Theme.muted
                            }
                        }
                        Text {
                            text: I18n.t("lockscreen.editor.mask_mode_clipping", "Clipping Mask")
                            color: clipBtn.isCurrent ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: clipBtn.isCurrent }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef && root.stateRef.selectedObjectId) {
                                root.stateRef.setMaskMode(root.stateRef.selectedObjectId, "clipping")
                            }
                        }
                    }
                }

                // Botón Modo Calado (Cutout)
                Rectangle {
                    id: cutBtn
                    Layout.fillWidth: true
                    height: 28
                    radius: 6
                    readonly property bool isCurrent: root.stateRef && root.stateRef.maskMode === "cutout"
                    color: isCurrent
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                        : (cutHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))
                    border.color: isCurrent ? Theme.warning : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                    border.width: isCurrent ? 1.5 : 1

                    HoverHandler { id: cutHov }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 5
                        Image {
                            width: 12; height: 12
                            source: Theme.iconsPath + "adjust.svg"
                            sourceSize: Qt.size(12, 12)
                            layer.enabled: root.visible && !GamemodeService.gamemodeActive
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: cutBtn.isCurrent ? Theme.warning : Theme.muted
                            }
                        }
                        Text {
                            text: I18n.t("lockscreen.editor.mask_mode_cutout", "Cutout (Punch)")
                            color: cutBtn.isCurrent ? Theme.warning : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: cutBtn.isCurrent }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef && root.stateRef.selectedObjectId) {
                                root.stateRef.setMaskMode(root.stateRef.selectedObjectId, "cutout")
                            }
                        }
                    }
                }
            }

            Text {
                text: (root.stateRef && root.stateRef.maskMode === "clipping")
                    ? I18n.t("lockscreen.editor.mask_clipping_desc", "Linked elements will only be visible within the bounds of this shape.")
                    : I18n.t("lockscreen.editor.mask_cutout_desc", "This shape punches a hole, hiding any linked elements underneath it.")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9 }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: I18n.t("lockscreen.editor.inspector_ui.mask_targets_prefix", "Target Elements to Clip (%1)").replace("%1", (root.stateRef.maskTargetIds ? root.stateRef.maskTargetIds.length : (root.stateRef.maskTargetId ? 1 : 0))) + ":"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                Layout.fillWidth: true
            }

            Text {
                text: I18n.t("lockscreen.editor.hud.all", "All")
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
                text: I18n.t("lockscreen.editor.inspector_ui.clean_btn", "Clear")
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
            spacing: 5

            Repeater {
                model: root.stateRef.getAvailableMaskTargets(root.stateRef.selectedObjectId)
                delegate: Rectangle {
                    id: targetBtn
                    required property var modelData
                    readonly property bool isGroup: modelData.type === "group"
                    readonly property bool isCurrentTarget: {
                        if (!root.stateRef) return false
                        var list = root.stateRef.maskTargetIds || (root.stateRef.maskTargetId ? [root.stateRef.maskTargetId] : [])
                        return list.indexOf(modelData.id) !== -1
                    }
                    implicitWidth: chipRow.implicitWidth + 16
                    height: 26
                    radius: 6
                    color: isCurrentTarget
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isCurrentTarget ? Theme.warning : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                    border.width: isCurrentTarget ? 1.5 : 1

                    RowLayout {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 5

                        Image {
                            width: 11; height: 11
                            source: Theme.iconsPath + (targetBtn.isGroup ? "folder.svg" : (targetBtn.modelData.type === "clock" ? "watch.svg" : (targetBtn.modelData.type === "date" ? "calendar.svg" : (targetBtn.modelData.type === "custom_text" ? "edit.svg" : (targetBtn.modelData.type === "password_input" ? "lock.svg" : (targetBtn.modelData.type === "password_submit" ? "send.svg" : (targetBtn.modelData.type === "shape" ? "crop.svg" : (targetBtn.modelData.type === "wallpaper_mask" ? "wallpaper.svg" : "adjust.svg"))))))))
                            sourceSize: Qt.size(11, 11)
                            layer.enabled: root.visible && !GamemodeService.gamemodeActive
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: targetBtn.isCurrentTarget ? Theme.warning : (targetBtn.isGroup ? Theme.accent : Theme.muted)
                            }
                        }

                        Text {
                            text: (targetBtn.isCurrentTarget ? "✓ " : "") + (targetBtn.modelData.name || (targetBtn.isGroup ? "Grupo" : (targetBtn.modelData.type === "clock" ? "Reloj" : "Forma")))
                            color: targetBtn.isCurrentTarget ? Theme.warning : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: targetBtn.isCurrentTarget || targetBtn.isGroup }
                        }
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
