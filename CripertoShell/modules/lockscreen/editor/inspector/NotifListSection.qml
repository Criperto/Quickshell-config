import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    readonly property var availableGroups: {
        var _mr = root.stateRef ? root.stateRef.metaRevision : 0
        var objs = (root.stateRef && root.stateRef.objects) ? root.stateRef.objects : []
        var res = []
        for (var i = 0; i < objs.length; i++) {
            var o = objs[i]
            if (o && o.type === "group" && !o.isPasswordShapesGroup && !o.isMaskGroup) {
                res.push(o)
            }
        }
        return res
    }

    readonly property string curTplId: root.stateRef ? (root.stateRef.templateGroupId || "") : ""
    readonly property bool hasValidTpl: {
        for (var i = 0; i < availableGroups.length; i++) {
            if (availableGroups[i].id === curTplId) return true
        }
        return false
    }

    SectionDivider { label: I18n.t("lockscreen.editor.notif.template_sec", "Card Template Group") }

    // Aviso si el borrado está desactivado globalmente en Settings
    Rectangle {
        visible: typeof LockscreenConfig !== "undefined" && !LockscreenConfig.allowNotifDismissOnLock && (root.stateRef ? (root.stateRef.dismissMode || "swipe") !== "none" : false)
        Layout.fillWidth: true
        implicitHeight: warnCol.implicitHeight + 14
        radius: 8
        color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.14)
        border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.45)
        border.width: 1

        ColumnLayout {
            id: warnCol
            anchors { fill: parent; margins: 7 }
            spacing: 2
            Text {
                text: I18n.t("lockscreen.editor.notif.dismiss_locked_notice", "Notification dismissal while locked is disabled in Settings → Lockscreen. Swipe/X actions will remain blocked until enabled there.")
                color: Theme.warning
                font { family: Theme.fontFamily; pixelSize: 9 }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }

    // Selector de grupo plantilla existente
    Flow {
        Layout.fillWidth: true
        spacing: 5

        Rectangle {
            readonly property bool isCur: root.curTplId === ""
            height: 24
            implicitWidth: noneTxt.implicitWidth + 14
            radius: 6
            color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
            border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1
            Text {
                id: noneTxt
                anchors.centerIn: parent
                text: I18n.t("lockscreen.editor.notif.tpl_default", "Default Built-in Card")
                color: parent.isCur ? Theme.surface : Theme.text
                font { family: Theme.fontFamily; pixelSize: 9; bold: parent.isCur }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef) root.stateRef.templateGroupId = ""
                }
            }
        }

        Repeater {
            model: root.availableGroups
            delegate: Rectangle {
                id: grpChip
                required property var modelData
                readonly property bool isCur: root.curTplId === modelData.id
                height: 24
                implicitWidth: gTxt.implicitWidth + 14
                radius: 6
                color: isCur ? Theme.accent : (gHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06))
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                HoverHandler { id: gHov }
                Text {
                    id: gTxt
                    anchors.centerIn: parent
                    text: grpChip.modelData.name || grpChip.modelData.id
                    color: grpChip.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: grpChip.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.templateGroupId = grpChip.modelData.id
                    }
                }
            }
        }
    }

    // Botón crear grupo plantilla o editar grupo seleccionado
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            height: 30
            radius: 7
            color: mkHov.hovered
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.13)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            border.width: 1
            HoverHandler { id: mkHov }
            RowLayout {
                anchors.centerIn: parent
                spacing: 6
                Image {
                    width: 12; height: 12
                    source: Theme.iconsPath + "plus.svg"
                    sourceSize: Qt.size(12, 12)
                    layer.enabled: visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }
                Text {
                    text: I18n.t("lockscreen.editor.notif.create_tpl_btn", "Create Notification Card Template")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef && typeof root.stateRef.createNotifTemplateGroupForSelectedList === "function") {
                        root.stateRef.createNotifTemplateGroupForSelectedList()
                    }
                }
            }
        }

        Rectangle {
            visible: root.hasValidTpl
            width: 30
            height: 30
            radius: 7
            color: edHov.hovered
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
            border.width: 1
            HoverHandler { id: edHov }
            Image {
                anchors.centerIn: parent
                width: 13; height: 13
                source: Theme.iconsPath + "edit.svg"
                sourceSize: Qt.size(13, 13)
                layer.enabled: visible
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef && root.curTplId !== "") {
                        root.stateRef.selectObject(root.curTplId, false)
                    }
                }
            }
        }
    }

    SectionDivider { label: I18n.t("lockscreen.editor.notif.layout_sec", "Layout & Flow") }

    Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: [
                { id: "top_to_bottom", label: I18n.t("lockscreen.editor.notif.dir_ttb", "Top ↓ Bottom") },
                { id: "bottom_to_top", label: I18n.t("lockscreen.editor.notif.dir_btt", "Bottom ↑ Top") },
                { id: "left_to_right", label: I18n.t("lockscreen.editor.notif.dir_ltr", "Left → Right") },
                { id: "right_to_left", label: I18n.t("lockscreen.editor.notif.dir_rtl", "Right ← Left") }
            ]
            delegate: Rectangle {
                required property var modelData
                readonly property bool isCur: (root.stateRef ? (root.stateRef.flowDirection || "top_to_bottom") : "top_to_bottom") === modelData.id
                height: 24
                implicitWidth: dirTxt.implicitWidth + 12
                radius: 6
                color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text {
                    id: dirTxt
                    anchors.centerIn: parent
                    text: modelData.label
                    color: parent.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: parent.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.flowDirection = modelData.id
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: [
                { id: "list",    label: I18n.t("lockscreen.editor.notif.stack_list", "Clean List") },
                { id: "cascade", label: I18n.t("lockscreen.editor.notif.stack_cascade", "Cascade Depth") }
            ]
            delegate: Rectangle {
                required property var modelData
                readonly property bool isCur: (root.stateRef ? (root.stateRef.stackEffect || "list") : "list") === modelData.id
                Layout.fillWidth: true
                height: 26
                radius: 6
                color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    text: modelData.label
                    color: parent.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: parent.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.stackEffect = modelData.id
                    }
                }
            }
        }
    }

    KitchenSinkSlider {
        label: I18n.t("lockscreen.editor.notif.spacing", "Card Spacing")
        propertyKey: "cardSpacing"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.cardSpacing : 10
        from: 0; to: 48; stepSize: 1; decimals: 0; suffix: " px"
        onValueModified: val => { if (root.stateRef) root.stateRef.cardSpacing = val }
    }

    KitchenSinkSlider {
        label: I18n.t("lockscreen.editor.notif.max_items", "Max Visible (0 = All)")
        propertyKey: "maxItems"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.maxItems : 10
        from: 0; to: 30; stepSize: 1; decimals: 0; suffix: ""
        onValueModified: val => { if (root.stateRef) root.stateRef.maxItems = Math.round(val) }
    }

    SectionDivider { label: I18n.t("lockscreen.editor.notif.dismiss_sec", "Dismissal & Privacy") }

    Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: [
                { id: "swipe",  label: I18n.t("lockscreen.editor.notif.dm_swipe", "Swipe") },
                { id: "button", label: I18n.t("lockscreen.editor.notif.dm_button", "X Button") },
                { id: "both",   label: I18n.t("lockscreen.editor.notif.dm_both", "Swipe + X") },
                { id: "none",   label: I18n.t("lockscreen.editor.notif.dm_none", "Disabled") }
            ]
            delegate: Rectangle {
                required property var modelData
                readonly property bool isCur: (root.stateRef ? (root.stateRef.dismissMode || "swipe") : "swipe") === modelData.id
                height: 24
                implicitWidth: dmTxt.implicitWidth + 12
                radius: 6
                color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text {
                    id: dmTxt
                    anchors.centerIn: parent
                    text: modelData.label
                    color: parent.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: parent.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.dismissMode = modelData.id
                    }
                }
            }
        }
    }

    KitchenSinkSlider {
        visible: root.stateRef && (root.stateRef.dismissMode === "swipe" || root.stateRef.dismissMode === "both")
        label: I18n.t("lockscreen.editor.notif.swipe_threshold", "Swipe Threshold")
        propertyKey: "swipeThreshold"
        stateRef: root.stateRef
        value: (root.stateRef ? root.stateRef.swipeThreshold : 0.35) * 100
        from: 15; to: 80; stepSize: 5; decimals: 0; suffix: "%"
        onValueModified: val => { if (root.stateRef) root.stateRef.swipeThreshold = Number((val / 100.0).toFixed(2)) }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: [
                { id: "inherit",    label: I18n.t("lockscreen.editor.notif.pv_inherit", "Follow Settings") },
                { id: "full",       label: I18n.t("lockscreen.editor.notif.pv_full", "Full") },
                { id: "hide_body",  label: I18n.t("lockscreen.editor.notif.pv_hide_body", "Hide Content") },
                { id: "count_only", label: I18n.t("lockscreen.editor.notif.pv_redact", "Full Redaction") }
            ]
            delegate: Rectangle {
                required property var modelData
                readonly property bool isCur: (root.stateRef ? (root.stateRef.privacyOverride || "inherit") : "inherit") === modelData.id
                height: 24
                implicitWidth: pvTxt.implicitWidth + 12
                radius: 6
                color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text {
                    id: pvTxt
                    anchors.centerIn: parent
                    text: modelData.label
                    color: parent.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: parent.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.privacyOverride = modelData.id
                    }
                }
            }
        }
    }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.sec.hide_no_notifs", "Hide when no notifications")
        checked: root.stateRef ? root.stateRef.hideWhenEmpty : false
        onToggled: val => {
            if (root.stateRef) root.stateRef.hideWhenEmpty = val
        }
    }
}
