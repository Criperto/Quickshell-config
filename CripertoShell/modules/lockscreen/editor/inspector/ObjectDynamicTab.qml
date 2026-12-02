import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"
import "."

ColumnLayout {
    id: root

    required property var stateRef
    property bool isCurrentLocked: false

    readonly property var selObj: root.stateRef ? root.stateRef.selectedObject : null
    readonly property string objType: selObj ? (selObj.type || "") : ""
    readonly property bool isWallpaperMask: objType === "wallpaper_mask"

    readonly property var exprKeys: {
        var e = (root.stateRef && root.stateRef.expressions) ? root.stateRef.expressions : null
        if (!e) return []
        return Object.keys(e).filter(function(k) { return e[k] !== undefined && String(e[k]).trim() !== "" })
    }
    readonly property var motionKeys: {
        var m = (root.stateRef && root.stateRef.motion) ? root.stateRef.motion : null
        return m ? Object.keys(m) : []
    }
    readonly property bool hasHitboxOrActions: {
        if (!root.stateRef) return false
        var hb = root.stateRef.hitbox
        var ac = root.stateRef.actions
        return Boolean((hb && hb.enabled) || (ac && Object.keys(ac).length > 0))
    }

    readonly property string visibleCondStr: root.stateRef ? (root.stateRef.visibleCondition || "") : ""
    readonly property var visibleCondCheck: {
        var s = root.visibleCondStr.trim()
        if (s === "") return { valid: true, error: "" }
        return LockExpressionEngine.validateExpression(s, "number")
    }

    readonly property var quickExpressionProps: {
        var base = [
            { key: "posX", label: I18n.t("lockscreen.editor.dyn.p_posX", "X Position"), kind: "number" },
            { key: "posY", label: I18n.t("lockscreen.editor.dyn.p_posY", "Y Position"), kind: "number" },
            { key: "uniformScale", label: I18n.t("lockscreen.editor.dyn.p_scale", "Scale"), kind: "number" },
            { key: "scaleX", label: I18n.t("lockscreen.editor.dyn.p_scaleX", "X Scale"), kind: "number" },
            { key: "scaleY", label: I18n.t("lockscreen.editor.dyn.p_scaleY", "Y Scale"), kind: "number" },
            { key: "rotation", label: I18n.t("lockscreen.editor.dyn.p_rot", "Rotation"), kind: "number" },
            { key: "elementOpacity", label: I18n.t("lockscreen.editor.dyn.p_op", "Opacity"), kind: "number" }
        ]
        if (root.objType === "shape") {
            base.push({ key: "baseWidth", label: I18n.t("lockscreen.editor.dyn.p_bw", "Base Width"), kind: "number" })
            base.push({ key: "baseHeight", label: I18n.t("lockscreen.editor.dyn.p_bh", "Base Height"), kind: "number" })
            base.push({ key: "fillColor", label: I18n.t("lockscreen.editor.dyn.p_fillCol", "Fill Color"), kind: "color" })
            base.push({ key: "fillAlpha", label: I18n.t("lockscreen.editor.dyn.p_fillAlp", "Fill Alpha"), kind: "number" })
            base.push({ key: "strokeColor", label: I18n.t("lockscreen.editor.dyn.p_strokeCol", "Border Color"), kind: "color" })
            base.push({ key: "radiusUniform", label: I18n.t("lockscreen.editor.dyn.p_rad", "Radius"), kind: "number" })
            base.push({ key: "circleSweep", label: I18n.t("lockscreen.editor.dyn.p_sweep", "Arc Sweep"), kind: "number" })
        } else if (root.objType !== "group" && !root.isWallpaperMask) {
            base.push({ key: "textColor", label: I18n.t("lockscreen.editor.dyn.p_col", "Color"), kind: "color" })
            if (root.objType === "progress_widget") {
                base.push({ key: "progressValue", label: I18n.t("lockscreen.editor.dyn.p_progVal", "Progress Value"), kind: "number" })
            }
            if (root.objType === "clock" || root.objType === "date" || root.objType === "custom_text" || root.objType.indexOf("media_") === 0 || root.objType === "weather_temp") {
                base.push({ key: "baseFontSize", label: I18n.t("lockscreen.editor.dyn.p_fontSz", "Font Size"), kind: "number" })
            }
        }
        return base
    }

    Layout.fillWidth: true
    spacing: 8
    enabled: !root.isCurrentLocked
    opacity: root.isCurrentLocked ? 0.45 : 1.0

    // 1. Expresiones Activas y Acceso Rápido al Studio [fx]
    InspectorCard {
        visible: !root.isWallpaperMask
        title: I18n.t("lockscreen.editor.dyn.expr_title", "Dynamic Expressions [fx]")
        iconName: "code-blocks.svg"
        badgeText: root.exprKeys.length > 0 ? String(root.exprKeys.length) : ""
        badgeAccent: root.exprKeys.length > 0
        highlightBorder: root.exprKeys.length > 0
        expanded: true

        Text {
            visible: root.exprKeys.length === 0
            text: I18n.t("lockscreen.editor.dyn.expr_empty_hint", "This element has no [fx] formulas yet. Tap any property below or the [fx] badge next to a slider in Design to open Studio.")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        // Lista de expresiones configuradas actualmente
        ColumnLayout {
            visible: root.exprKeys.length > 0
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: root.exprKeys
                delegate: Rectangle {
                    id: exprRow
                    required property string modelData
                    readonly property string exprVal: (root.stateRef && root.stateRef.expressions && root.stateRef.expressions[modelData]) ? String(root.stateRef.expressions[modelData]) : ""
                    readonly property string propKind: (modelData === "fillColor" || modelData === "textColor" || modelData === "strokeColor" || modelData === "shadowColor") ? "color" : "number"
                    readonly property var astCheck: LockExpressionEngine.validateExpression(exprVal, propKind)

                    Layout.fillWidth: true
                    implicitHeight: exprRowCol.implicitHeight + 10
                    radius: 7
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.03, 0.72)
                    border.color: !astCheck.valid ? Theme.danger : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                    border.width: 1

                    ColumnLayout {
                        id: exprRowCol
                        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 7 }
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                width: 6; height: 6; radius: 3
                                color: exprRow.astCheck.valid ? Theme.accent : Theme.danger
                            }

                            Text {
                                text: exprRow.modelData
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                height: 20
                                implicitWidth: editFxTxt.implicitWidth + 10
                                radius: 4
                                color: editFxHov.hovered ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                                HoverHandler { id: editFxHov }
                                Text {
                                    id: editFxTxt
                                    anchors.centerIn: parent
                                    text: I18n.t("common.actions.edit", "Edit")
                                    color: editFxHov.hovered ? Theme.surface : Theme.accent
                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.stateRef && typeof root.stateRef.openFxBuilder === "function") {
                                            root.stateRef.openFxBuilder(exprRow.modelData, exprRow.modelData, exprRow.propKind)
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: 20; height: 20; radius: 4
                                color: delFxHov.hovered ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.22) : "transparent"
                                HoverHandler { id: delFxHov }
                                Image {
                                    anchors.centerIn: parent
                                    width: 10; height: 10
                                    source: Theme.iconsPath + "close.svg"
                                    sourceSize: Qt.size(10, 10)
                                    layer.enabled: root.visible
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: delFxHov.hovered ? Theme.danger : Theme.muted }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.stateRef) root.stateRef.setPropertyExpression(exprRow.modelData, "")
                                    }
                                }
                            }
                        }

                        Text {
                            text: exprRow.exprVal
                            color: exprRow.astCheck.valid ? Theme.accent : Theme.danger
                            font { family: Theme.fontFamily; pixelSize: 9 }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }

        SectionDivider { label: I18n.t("lockscreen.editor.dyn.quick_open", "Quick Open Studio [fx]") }

        Flow {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: root.quickExpressionProps
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool hasFx: !!(root.stateRef && root.stateRef.expressions && root.stateRef.expressions[modelData.key])
                    height: 22
                    implicitWidth: qPropTxt.implicitWidth + 12
                    radius: 5
                    color: hasFx
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        : (qPropHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))
                    border.color: hasFx ? Theme.accent : (qPropHov.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12))
                    border.width: 1
                    HoverHandler { id: qPropHov }

                    Text {
                        id: qPropTxt
                        anchors.centerIn: parent
                        text: (hasFx ? "• " : "+ ") + modelData.label
                        color: hasFx || qPropHov.hovered ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: hasFx }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef && typeof root.stateRef.openFxBuilder === "function") {
                                root.stateRef.openFxBuilder(modelData.key, modelData.label, modelData.kind)
                            }
                        }
                    }
                }
            }
        }
    }

    // 2. Visibilidad Condicional y Fade (Expone fadeInMs / fadeOutMs / fadeDelayMs)
    InspectorCard {
        visible: root.selObj !== null
        title: I18n.t("lockscreen.editor.dyn.vis_cond_title", "Conditional Visibility & Fade")
        iconName: "visibility.svg"
        badgeText: root.visibleCondStr.trim() !== "" ? "ON" : ""
        badgeAccent: root.visibleCondStr.trim() !== ""
        expanded: true

        Text {
            text: I18n.t("lockscreen.editor.dyn.vis_cond_label", "Show element only when condition is met:")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Rule9TextInput {
            text: root.visibleCondStr
            placeholder: I18n.t("lockscreen.editor.dyn.vis_cond_ph", "e.g. hasMedia && isPlaying, battery < 20")
            showClearBtn: true
            onTextModified: newTxt => {
                if (root.stateRef) root.stateRef.setVisibleCondition(newTxt.trim())
            }
        }

        Text {
            visible: root.visibleCondStr.trim() !== "" && !root.visibleCondCheck.valid
            text: root.visibleCondCheck.error || I18n.t("lockscreen.expr.invalid_condition", "Invalid condition")
            color: Theme.danger
            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Flow {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: [
                    "hasMedia", "isPlaying", "!hasMedia", "hasCover",
                    "isCharging", "battery < 20", "isCapsLock", "isHovered"
                ]
                delegate: Rectangle {
                    required property string modelData
                    readonly property bool isSel: root.visibleCondStr.trim() === modelData
                    height: 22
                    implicitWidth: cChipTxt.implicitWidth + 12
                    radius: 5
                    color: isSel ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: isSel ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    Text {
                        id: cChipTxt
                        anchors.centerIn: parent
                        text: modelData
                        color: isSel ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: isSel }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.stateRef) return
                            root.stateRef.setVisibleCondition(isSel ? "" : modelData)
                        }
                    }
                }
            }
        }

        SectionDivider { label: I18n.t("lockscreen.editor.dyn.fade_title", "Transition Times (Fade)") }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.dyn.fade_in", "Fade In")
            value: root.stateRef ? root.stateRef.fadeInMs : 150
            from: 0; to: 1500; stepSize: 10; suffix: " ms"
            onValueModified: val => { if (root.stateRef) root.stateRef.fadeInMs = Math.round(val) }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.dyn.fade_out", "Fade Out")
            value: root.stateRef ? root.stateRef.fadeOutMs : 150
            from: 0; to: 1500; stepSize: 10; suffix: " ms"
            onValueModified: val => { if (root.stateRef) root.stateRef.fadeOutMs = Math.round(val) }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.dyn.fade_delay", "Show Delay")
            value: root.stateRef ? root.stateRef.fadeDelayMs : 0
            from: 0; to: 2000; stepSize: 25; suffix: " ms"
            onValueModified: val => { if (root.stateRef) root.stateRef.fadeDelayMs = Math.round(val) }
        }
    }

    // 3. Movimiento Cinemático / Spring
    InspectorCard {
        visible: !root.isWallpaperMask
        title: I18n.t("lockscreen.editor.dyn.spring_title", "Spring Physics")
        iconName: "rocket-launch.svg"
        badgeText: root.motionKeys.length > 0 ? String(root.motionKeys.length) : ""
        badgeAccent: root.motionKeys.length > 0
        expanded: root.motionKeys.length > 0

        MotionSection {
            stateRef: root.stateRef
        }
    }

    // 4. Interacción y Eventos
    InspectorCard {
        visible: !root.isWallpaperMask
        title: I18n.t("lockscreen.editor.dyn.hitbox_title", "Interaction & Actions (Hitbox)")
        iconName: "mouse.svg"
        badgeText: root.hasHitboxOrActions ? "ON" : ""
        badgeAccent: root.hasHitboxOrActions
        expanded: root.hasHitboxOrActions

        InteractionSection {
            stateRef: root.stateRef
        }
    }

    // 5. Variables de Estado Local (para Grupos)
    InspectorCard {
        visible: root.objType === "group"
        title: I18n.t("lockscreen.editor.dyn.group_state_title", "Group Local State")
        iconName: "code.svg"
        badgeText: {
            var st = root.stateRef ? root.stateRef.state : null
            return (st && Object.keys(st).length > 0) ? String(Object.keys(st).length) : ""
        }
        badgeAccent: badgeText !== ""
        expanded: badgeText !== ""

        Text {
            text: I18n.t("lockscreen.editor.dyn.group_state_desc", "Variables shared with group elements (e.g. expanded: 0).")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Repeater {
            model: {
                var st = root.stateRef ? root.stateRef.state : null
                return st ? Object.keys(st) : []
            }
            delegate: Rectangle {
                id: stRow
                required property string modelData
                Layout.fillWidth: true
                height: 30
                radius: 6
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.02, 0.60)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1

                RowLayout {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                    spacing: 6

                    Text {
                        text: stRow.modelData
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                        Layout.preferredWidth: 82
                        elide: Text.ElideRight
                    }
                    Text { text: "="; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
                    Rule9TextInput {
                        Layout.fillWidth: true
                        height: 22
                        text: {
                            var st = root.stateRef ? root.stateRef.state : null
                            return (st && st[stRow.modelData] !== undefined) ? String(st[stRow.modelData]) : "0"
                        }
                        onTextModified: newText => {
                            if (root.stateRef) root.stateRef.setGroupState(stRow.modelData, newText)
                        }
                    }
                    Rectangle {
                        width: 20; height: 20; radius: 4
                        color: rmStHov.hovered ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.20) : "transparent"
                        HoverHandler { id: rmStHov }
                        Image {
                            anchors.centerIn: parent
                            width: 11; height: 11
                            source: Theme.iconsPath + "delete.svg"
                            sourceSize: Qt.size(11, 11)
                            layer.enabled: root.visible
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.danger }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.stateRef) root.stateRef.removeGroupStateKey(stRow.modelData)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rule9TextInput {
                id: addStKey
                Layout.fillWidth: true
                placeholder: I18n.t("lockscreen.editor.dyn.state_key_ph", "key (e.g. expanded)")
            }
            Rule9TextInput {
                id: addStVal
                Layout.preferredWidth: 56
                placeholder: "0"
                text: "0"
            }
            Rectangle {
                width: 26; height: 26; radius: 6
                color: addStHov.hovered ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                HoverHandler { id: addStHov }
                Image {
                    anchors.centerIn: parent
                    width: 13; height: 13
                    source: Theme.iconsPath + "add.svg"
                    sourceSize: Qt.size(13, 13)
                    layer.enabled: root.visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.surface }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var k = addStKey.text.trim()
                        if (k !== "" && root.stateRef) {
                            root.stateRef.setGroupState(k, addStVal.text.trim())
                            addStKey.text = ""
                            addStVal.text = "0"
                        }
                    }
                }
            }
        }
    }
}
