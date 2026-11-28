import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

Item {
    id: modalRoot

    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080

    readonly property bool isOpen: !!(stateRef && stateRef.shortcutsModalOpen && stateRef.hudVisible)
    visible: isOpen
    z: 9800
    anchors.fill: parent

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: if (modalRoot.stateRef) modalRoot.stateRef.shortcutsModalOpen = false
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(620, Math.max(380, modalRoot.screenWidth - 60))
        height: Math.min(460, Math.max(300, modalRoot.screenHeight - 80))
        radius: 16
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 0.98)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.50)
        border.width: 1

        layer.enabled: modalRoot.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#a0000000"
            shadowBlur: 0.8
            shadowVerticalOffset: 10
        }

        MouseArea {
            anchors.fill: parent
            onClicked: mouse => mouse.accepted = true
        }

        ColumnLayout {
            anchors { fill: parent; margins: 16 }
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Image {
                    width: 16; height: 16
                    source: Theme.iconsPath + "keyboard.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: modalRoot.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }

                Text {
                    text: I18n.t("lockscreen.editor.shortcuts_title", "Keyboard & Mouse Shortcuts")
                    color: Theme.text
                    font { family: Theme.fontFamilyDisplay; pixelSize: 14; bold: true }
                    Layout.fillWidth: true
                }

                Rectangle {
                    width: 24; height: 24; radius: 6
                    color: closeHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : "transparent"
                    HoverHandler { id: closeHover }
                    Image {
                        anchors.centerIn: parent
                        width: 12; height: 12
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(12, 12)
                        layer.enabled: modalRoot.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (modalRoot.stateRef) modalRoot.stateRef.shortcutsModalOpen = false
                    }
                }
            }

            Flickable {
                id: scFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width - scVbar.reservedSpace
                contentHeight: scGrid.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                CustomScrollBar {
                    id: scVbar
                    flickable: scFlick
                }

                GridLayout {
                    id: scGrid
                    width: scFlick.contentWidth
                    columns: 2
                    columnSpacing: 14
                    rowSpacing: 12

                    readonly property var groups: [
                        {
                            title: I18n.t("lockscreen.editor.shortcuts.cat_panels", "Panels & View"),
                            items: [
                                { k: "F1 / Ctrl+H", d: I18n.t("lockscreen.editor.shortcuts.hide_bar", "Hide bottom bar") },
                                { k: "F2 / H", d: I18n.t("lockscreen.editor.shortcuts.hide_hud", "Hide HUD and preview background") },
                                { k: "F3 / L", d: I18n.t("lockscreen.editor.shortcuts.toggle_layers", "Show or hide Layers") },
                                { k: "F4 / P", d: I18n.t("lockscreen.editor.shortcuts.toggle_inspector", "Show or hide Inspector") },
                                { k: "F5 / G", d: I18n.t("lockscreen.editor.shortcuts.comp_guides", "Composition guides") },
                                { k: "F6 / R", d: I18n.t("lockscreen.editor.shortcuts.reset_view", "Reset Zoom and Pan") },
                                { k: "F7 / X", d: I18n.t("lockscreen.editor.shortcuts.preview_parallax", "Preview Parallax") },
                                { k: "F8 / T", d: I18n.t("lockscreen.editor.shortcuts.test_pwd", "Test password field") }
                            ]
                        },
                        {
                            title: I18n.t("lockscreen.editor.shortcuts.cat_edit", "Editing & Selection"),
                            items: [
                                { k: "Ctrl + S", d: I18n.t("lockscreen.editor.shortcuts.save_preset", "Save current preset") },
                                { k: "Ctrl + Z / Y", d: I18n.t("lockscreen.editor.shortcuts.undo_redo", "Undo / Redo") },
                                { k: "Ctrl + C / V", d: I18n.t("lockscreen.editor.shortcuts.copy_paste", "Copy / Paste element") },
                                { k: "Ctrl + D", d: I18n.t("lockscreen.editor.shortcuts.duplicate", "Duplicate selection") },
                                { k: "Ctrl + G", d: I18n.t("lockscreen.editor.shortcuts.group", "Group selection") },
                                { k: I18n.t("lockscreen.editor.shortcuts.key_del", "Del"), d: I18n.t("lockscreen.editor.shortcuts.delete", "Delete element") },
                                { k: I18n.t("lockscreen.editor.shortcuts.key_arrows", "Arrows"), d: I18n.t("lockscreen.editor.shortcuts.nudge", "Move 1px (Shift: 10px)") },
                                { k: "[ / ]", d: I18n.t("lockscreen.editor.shortcuts.reorder", "Move layer order up or down") }
                            ]
                        },
                        {
                            title: I18n.t("lockscreen.editor.shortcuts.cat_canvas", "Canvas & Navigation"),
                            items: [
                                { k: I18n.t("lockscreen.editor.shortcuts.key_ctrl_wheel", "Ctrl + Wheel"), d: I18n.t("lockscreen.editor.shortcuts.zoom_wheel", "Zoom toward cursor") },
                                { k: I18n.t("lockscreen.editor.shortcuts.key_space_drag", "Space + Drag"), d: I18n.t("lockscreen.editor.shortcuts.space_drag", "Pan canvas freely") },
                                { k: I18n.t("lockscreen.editor.shortcuts.key_shift_drag", "Shift + Drag"), d: I18n.t("lockscreen.editor.shortcuts.shift_drag", "Move with axis locked") },
                                { k: "Esc", d: I18n.t("lockscreen.editor.shortcuts.esc_deselect", "Deselect or exit test mode") }
                            ]
                        }
                    ]

                    Repeater {
                        model: scGrid.groups
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            implicitHeight: grpCol.implicitHeight + 16
                            radius: 10
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            ColumnLayout {
                                id: grpCol
                                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 10 }
                                spacing: 6

                                Text {
                                    text: modelData.title
                                    color: Theme.accent
                                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                }

                                Repeater {
                                    model: modelData.items
                                    delegate: RowLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Rectangle {
                                            height: 20
                                            implicitWidth: keyLbl.implicitWidth + 10
                                            radius: 4
                                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.85)
                                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16)
                                            border.width: 1

                                            Text {
                                                id: keyLbl
                                                anchors.centerIn: parent
                                                text: modelData.k
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                            }
                                        }

                                        Text {
                                            text: modelData.d
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 10 }
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
