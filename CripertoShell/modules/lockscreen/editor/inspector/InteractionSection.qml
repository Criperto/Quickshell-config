import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 12
    visible: !!(root.stateRef && root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "wallpaper_mask")

    readonly property var currentHitbox: (root.stateRef && root.stateRef.hitbox) ? root.stateRef.hitbox : ({})
    readonly property var currentActions: (root.stateRef && root.stateRef.actions) ? root.stateRef.actions : ({})

    SectionDivider { label: I18n.t("lockscreen.editor.inter.title", "Interaction Area (Hitbox)") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.inter.enable", "Enable Hitbox")
        checked: root.currentHitbox.enabled !== false
        onToggled: val => {
            if (root.stateRef) root.stateRef.setHitboxProperty("enabled", val)
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        visible: root.currentHitbox.enabled !== false

        // Selector de Modo (auto / rect / ellipse)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: I18n.t("lockscreen.editor.inter.geom_mode", "Geometry Mode")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                component ModeChip: Rectangle {
                    id: mc
                    property string modeId: "auto"
                    property string label: "Auto"
                    readonly property bool isCur: (root.currentHitbox.mode || "auto") === modeId

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    height: 26
                    radius: 6
                    color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 6
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: mc.label
                        color: mc.isCur ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: mc.isCur }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef) root.stateRef.setHitboxProperty("mode", mc.modeId)
                        }
                    }
                }

                ModeChip { modeId: "auto"; label: I18n.t("lockscreen.editor.inter.geom_auto", "Auto") }
                ModeChip { modeId: "rect"; label: I18n.t("lockscreen.editor.inter.geom_rect", "Rectangle") }
                ModeChip { modeId: "ellipse"; label: I18n.t("lockscreen.editor.inter.geom_ellipse", "Ellipse") }
            }
        }

        // Slider de Padding
        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.inter.padding", "Extra Margin (Padding)")
            value: root.currentHitbox.padding !== undefined ? root.currentHitbox.padding : 0
            from: -50; to: 100; stepSize: 1; suffix: " px"
            onValueModified: val => {
                if (root.stateRef) root.stateRef.setHitboxProperty("padding", val)
            }
        }

        // Selector de Cursor (pointer / default)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: I18n.t("lockscreen.editor.inter.cursor", "Hover Cursor")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                component CursorChip: Rectangle {
                    id: cc
                    property string cursorId: "default"
                    property string label: "Normal"
                    readonly property bool isCur: (root.currentHitbox.cursor || "default") === cursorId

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    height: 26
                    radius: 6
                    color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 6
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: cc.label
                        color: cc.isCur ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: cc.isCur }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef) root.stateRef.setHitboxProperty("cursor", cc.cursorId)
                        }
                    }
                }

                CursorChip { cursorId: "default"; label: I18n.t("lockscreen.editor.inter.cur_normal", "Normal") }
                CursorChip { cursorId: "pointer"; label: I18n.t("lockscreen.editor.inter.cur_pointer", "Pointer") }
            }
        }

        // Switch de Consume (Propagación)
        SquishySwitch {
            label: I18n.t("lockscreen.editor.inter.consume", "Consume Click (Block lower layers)")
            checked: root.currentHitbox.consume !== false
            onToggled: val => {
                if (root.stateRef) root.stateRef.setHitboxProperty("consume", val)
            }
        }

        // Condición para activar Hitbox (enabledWhen)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: I18n.t("lockscreen.editor.inter.enabled_when", "Activation Condition (enabledWhen)")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            Rule9TextInput {
                text: root.currentHitbox.enabledWhen ?? ""
                placeholder: I18n.t("lockscreen.editor.inter.enabled_when_ph", "e.g. hasMedia && isPlaying")
                showClearBtn: true
                onTextModified: newText => {
                    if (root.stateRef) root.stateRef.setHitboxProperty("enabledWhen", newText)
                }
            }
        }
    }

    SectionDivider { label: I18n.t("lockscreen.editor.inter.actions_title", "Event Actions") }

    Text {
        text: I18n.t("lockscreen.editor.inter.actions_hint", "Commands separated by ';' (e.g. flip(expanded); delay(5000, set(expanded, 0)))")
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    Text {
        text: I18n.t("lockscreen.editor.inter.actions_hint_extra", "Also available: kblayout(\"next\") · notif(\"dismiss\") · notif(\"clear_all\") · unlock()")
        color: Theme.accent
        font { family: "monospace"; pixelSize: 9 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    ColumnLayout {
        id: actionsCol
        Layout.fillWidth: true
        spacing: 8

        component EventActionRow: ColumnLayout {
            id: ear
            property string eventName: "onTap"
            property string eventLabel: I18n.t("lockscreen.editor.inter.on_tap", "On Click / Tap (onTap)")
            property string placeholderStr: I18n.t("lockscreen.editor.inter.on_tap_ph", "e.g. flip(expanded)")

            Layout.fillWidth: true
            spacing: 2

            Text {
                text: ear.eventLabel
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            Rule9TextInput {
                text: (root.currentActions && root.currentActions[ear.eventName]) ? String(root.currentActions[ear.eventName]) : ""
                placeholder: ear.placeholderStr
                showClearBtn: true
                onTextModified: newText => {
                    if (root.stateRef) root.stateRef.setAction(ear.eventName, newText)
                }
            }
        }

        property bool showExtraEvents: false
        readonly property bool hasConfiguredExtraEvents: {
            if (!root.currentActions) return false
            var evs = ["onDoubleTap", "onLongPress", "onPress", "onRelease", "onHoverEnter", "onHoverExit"]
            for (var i = 0; i < evs.length; i++) {
                if (root.currentActions[evs[i]]) return true
            }
            return false
        }

        EventActionRow { eventName: "onTap"; eventLabel: I18n.t("lockscreen.editor.inter.on_tap", "On Click / Tap (onTap)"); placeholderStr: I18n.t("lockscreen.editor.inter.on_tap_ph", "e.g. flip(expanded)") }
        EventActionRow { eventName: "onTapOutside"; eventLabel: I18n.t("lockscreen.editor.inter.on_outside", "On Click Outside (onTapOutside)"); placeholderStr: I18n.t("lockscreen.editor.inter.on_outside_ph", "e.g. set(expanded, 0)") }

        Rectangle {
            Layout.fillWidth: true
            height: 24
            radius: 5
            color: extraHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1

            HoverHandler { id: extraHov }
            RowLayout {
                anchors.centerIn: parent
                spacing: 6
                Image {
                    width: 11; height: 11
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(11, 11)
                    rotation: (actionsCol.showExtraEvents || actionsCol.hasConfiguredExtraEvents) ? 180 : 0
                    layer.enabled: root.visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }
                Text {
                    text: (actionsCol.showExtraEvents || actionsCol.hasConfiguredExtraEvents) ? I18n.t("lockscreen.editor.inter.hide_more", "Hide secondary events") : I18n.t("lockscreen.editor.inter.show_more", "More events (Double click, hover, hold…)")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: actionsCol.showExtraEvents = !actionsCol.showExtraEvents
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: actionsCol.showExtraEvents || actionsCol.hasConfiguredExtraEvents

            EventActionRow { eventName: "onDoubleTap"; eventLabel: I18n.t("lockscreen.editor.inter.on_dbl", "On Double Click (onDoubleTap)"); placeholderStr: I18n.t("lockscreen.editor.inter.on_dbl_ph", "e.g. set(expanded, 1)") }
            EventActionRow { eventName: "onLongPress"; eventLabel: I18n.t("lockscreen.editor.inter.on_long", "On Long Press (onLongPress)"); placeholderStr: I18n.t("lockscreen.editor.inter.on_long_ph", "e.g. reset()") }
            EventActionRow { eventName: "onPress"; eventLabel: I18n.t("lockscreen.editor.inter.on_press", "On Press (onPress)"); placeholderStr: I18n.t("lockscreen.editor.inter.on_press_ph", "e.g. set(active, 1)") }
            EventActionRow { eventName: "onRelease"; eventLabel: I18n.t("lockscreen.editor.inter.on_rel", "On Release (onRelease)"); placeholderStr: I18n.t("lockscreen.editor.inter.on_rel_ph", "e.g. set(active, 0)") }
            EventActionRow { eventName: "onHoverEnter"; eventLabel: I18n.t("lockscreen.editor.inter.on_henter", "On Hover Enter (onHoverEnter)"); placeholderStr: I18n.t("lockscreen.editor.inter.on_henter_ph", "e.g. cancel()") }
            EventActionRow { eventName: "onHoverExit"; eventLabel: I18n.t("lockscreen.editor.inter.on_hexit", "On Hover Exit (onHoverExit)"); placeholderStr: I18n.t("lockscreen.editor.inter.on_hexit_ph", "e.g. delay(5000, set(expanded, 0))") }
        }
    }
}
