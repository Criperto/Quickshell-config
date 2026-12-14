import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import CripertoShell 1.0
import "../controls"
import "."

ColumnLayout {
    id: root

    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080
    property bool isCurrentLocked: false
    property string screenName: ""
    property string wallpaperPath: ""

    readonly property var selObj: root.stateRef ? root.stateRef.selectedObject : null
    readonly property string objType: selObj ? (selObj.type || "") : ""
    readonly property bool isGroup: objType === "group"
    readonly property bool isWallpaperMask: objType === "wallpaper_mask"

    readonly property bool hasTypography: !isGroup && !isWallpaperMask
        && objType !== "shape"
        && objType !== "password_submit"
        && objType !== "user_avatar"
        && objType !== "progress_widget"
        && objType !== "notif_list"
        && objType !== "notif_icon"
        && !WidgetRegistry.isPowerButton(objType)
        && !WidgetRegistry.isMediaArt(objType)
        && !WidgetRegistry.isMediaButton(objType)
        && !WidgetRegistry.isWeatherIcon(objType)

    readonly property bool hasAppearance: !isGroup && !isWallpaperMask
        && objType !== "shape"
        && objType !== "notif_list"
        && !WidgetRegistry.isMediaArt(objType)

    readonly property bool hasWidgetSpecificCard: !isGroup && (
        objType === "password_input"
        || objType === "auth_feedback"
        || objType === "shape"
        || WidgetRegistry.isMediaArt(objType)
        || isWallpaperMask
        || objType === "password_submit"
        || WidgetRegistry.isPowerButton(objType)
        || WidgetRegistry.isMediaButton(objType)
        || objType === "progress_widget"
        || objType === "status_pill"
        || objType === "notif_badge"
        || objType === "notif_list"
        || objType === "notif_icon"
    )

    readonly property bool isSelectedNotifTemplateGroup: {
        if (!root.isGroup || !root.selObj || !root.stateRef) return false
        if (Boolean(root.stateRef.isNotifTemplateGroup)) return true
        var gid = root.selObj.id
        var objs = root.stateRef.objects || []
        for (var i = 0; i < objs.length; i++) {
            if (objs[i] && objs[i].type === "notif_list" && objs[i].templateGroupId === gid) return true
        }
        return false
    }

    Layout.fillWidth: true
    spacing: 8
    enabled: !root.isCurrentLocked
    opacity: root.isCurrentLocked ? 0.45 : 1.0

    // =========================================================================
    // CONTROLES DE GRUPO
    // =========================================================================
    ColumnLayout {
        visible: root.isGroup
        Layout.fillWidth: true
        spacing: 8

        // Banner informativo grupo de formas de contraseña (sin emoji)
        Rectangle {
            visible: !!(root.stateRef && root.stateRef.isPasswordShapesGroup)
            Layout.fillWidth: true
            implicitHeight: pwdGrpBanner.implicitHeight + 16
            radius: 8
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
            border.color: Theme.accent
            border.width: 1

            ColumnLayout {
                id: pwdGrpBanner
                anchors { fill: parent; margins: 8 }
                spacing: 4

                RowLayout {
                    spacing: 6
                    Image {
                        width: 13; height: 13
                        source: Theme.iconsPath + "lock.svg"
                        sourceSize: Qt.size(13, 13)
                        layer.enabled: root.visible
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                    }
                    Text {
                        text: I18n.t("lockscreen.editor.sec.pwd_palette_title", "Password Shapes Palette")
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    }
                }
                Text {
                    text: I18n.t("lockscreen.editor.sec.pwd_palette_desc", "Shapes and subgroups inside are rendered as glyphs when typing the password.")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9 }
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }

        // Banner informativo grupo plantilla de tarjetas de notificación
        Rectangle {
            visible: root.isSelectedNotifTemplateGroup
            Layout.fillWidth: true
            implicitHeight: nTplBanner.implicitHeight + 16
            radius: 8
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
            border.color: Theme.accent
            border.width: 1

            ColumnLayout {
                id: nTplBanner
                anchors { fill: parent; margins: 8 }
                spacing: 4

                RowLayout {
                    spacing: 6
                    Image {
                        width: 13; height: 13
                        source: Theme.iconsPath + "notifications.svg"
                        sourceSize: Qt.size(13, 13)
                        layer.enabled: root.visible
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                    }
                    Text {
                        text: I18n.t("lockscreen.editor.notif.tpl_banner_title", "Notification Card Template")
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    }
                }
                Text {
                    text: I18n.t("lockscreen.editor.notif.tpl_banner_desc", "Hidden when locked; rendered once per notification. Edit child texts using {notif.title}, {notif.content}, {notif.app}, {notif.time}, add Notification Icon widgets, or set onTap: notif(\"dismiss\").")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9 }
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }

        InspectorCard {
            title: I18n.t("lockscreen.editor.sec.group_autolayout", "Group Auto-Layout")
            iconName: "apps.svg"
            badgeText: (root.stateRef && root.stateRef.groupLayoutMode && root.stateRef.groupLayoutMode !== "none") ? root.stateRef.groupLayoutMode.toUpperCase() : ""
            badgeAccent: badgeText !== ""
            expanded: true

            Text {
                text: I18n.t("lockscreen.editor.sec.flow_dir", "Flow Direction")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: [
                        { id: "none", label: I18n.t("lockscreen.editor.sec.flow_free", "Free") },
                        { id: "row", label: I18n.t("lockscreen.editor.sec.flow_row", "Row") },
                        { id: "column", label: I18n.t("lockscreen.editor.sec.flow_col", "Column") }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: (root.stateRef && (root.stateRef.groupLayoutMode || "none") === modelData.id)
                        Layout.fillWidth: true
                        height: 26
                        radius: 6
                        color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isCur ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: isCur }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.stateRef && root.stateRef.selectedObjectId) {
                                    root.stateRef.applyGroupLayout(root.stateRef.selectedObjectId, modelData.id, root.stateRef.groupLayoutGap, root.stateRef.groupLayoutAlign)
                                }
                            }
                        }
                    }
                }
            }

            KitchenSinkSlider {
                visible: root.stateRef && (root.stateRef.groupLayoutMode || "none") !== "none"
                label: I18n.t("lockscreen.editor.sec.gap", "Spacing (Gap)")
                value: (root.stateRef && root.stateRef.groupLayoutGap !== undefined) ? root.stateRef.groupLayoutGap : 16
                from: 0; to: 120; stepSize: 1; suffix: " px"
                onValueModified: val => {
                    if (root.stateRef && root.stateRef.selectedObjectId) {
                        root.stateRef.applyGroupLayout(root.stateRef.selectedObjectId, root.stateRef.groupLayoutMode, val, root.stateRef.groupLayoutAlign)
                    }
                }
            }

            RowLayout {
                visible: root.stateRef && (root.stateRef.groupLayoutMode || "none") !== "none"
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: [
                        { id: "start", label: I18n.t("lockscreen.editor.sec.align_start", "Start") },
                        { id: "center", label: I18n.t("lockscreen.editor.sec.align_center", "Center") },
                        { id: "end", label: I18n.t("lockscreen.editor.sec.align_end", "End") }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: root.stateRef && (root.stateRef.groupLayoutAlign || "center") === modelData.id
                        Layout.fillWidth: true
                        height: 24
                        radius: 5
                        color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isCur ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: isCur }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.stateRef && root.stateRef.selectedObjectId) {
                                    root.stateRef.applyGroupLayout(root.stateRef.selectedObjectId, root.stateRef.groupLayoutMode, root.stateRef.groupLayoutGap, modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }

        InspectorCard {
            title: I18n.t("lockscreen.editor.sec.depth_mask_group", "Depth Mask (Group)")
            iconName: "crop.svg"
            badgeText: (root.stateRef && root.stateRef.isMaskGroup) ? "ON" : "OFF"
            badgeAccent: !!(root.stateRef && root.stateRef.isMaskGroup)
            expanded: !!(root.stateRef && root.stateRef.isMaskGroup)

            SquishySwitch {
                label: I18n.t("lockscreen.editor.sec.act_as_mask_group", "Act as Mask Group")
                checked: root.stateRef ? root.stateRef.isMaskGroup : false
                onToggled: val => {
                    if (root.stateRef && root.stateRef.selectedObjectId) {
                        root.stateRef.toggleGroupMask(root.stateRef.selectedObjectId)
                    }
                }
            }

            Text {
                text: I18n.t("lockscreen.editor.sec.mask_group_desc", "The first element in the group clips the elements below it.")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9 }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            DepthCutoutModeSection {
                visible: !!(root.stateRef && root.stateRef.isSelectedObjectWallpaperMaskTarget)
                stateRef: root.stateRef
                screenWidth: root.screenWidth
                screenHeight: root.screenHeight
            }
        }

        InspectorCard {
            visible: !!(root.stateRef && root.stateRef.isSelectedInPasswordGroup)
            title: I18n.t("lockscreen.editor.sec.glyph_align", "Glyph Alignment")
            iconName: "center-focus.svg"
            expanded: true

            PasswordGlyphAlignmentSection {
                stateRef: root.stateRef
            }
        }
    }

    // =========================================================================
    // CONTROLES ESPECIFICOS DE WIDGET
    // =========================================================================
    InspectorCard {
        visible: root.hasWidgetSpecificCard
        title: {
            if (root.objType === "password_input") return I18n.t("lockscreen.editor.sec.div_pwd_input", "Password Field")
            if (root.objType === "auth_feedback") return I18n.t("lockscreen.editor.sec.div_auth_fb", "Authentication Messages")
            if (root.objType === "shape") return I18n.t("lockscreen.editor.sec.div_shape_style", "Shape Geometry & Style")
            if (WidgetRegistry.isMediaArt(root.objType)) return I18n.t("lockscreen.editor.sec.div_media_art", "Media Cover")
            if (root.isWallpaperMask) return I18n.t("lockscreen.editor.sec.div_bg_cutout", "AI Background Cutout")
            if (root.objType === "password_submit") return I18n.t("lockscreen.editor.sec.div_pwd_submit", "Submit Button")
            if (WidgetRegistry.isPowerButton(root.objType)) return I18n.t("lockscreen.editor.sec.div_power_action", "Power Action")
            if (WidgetRegistry.isMediaButton(root.objType)) return I18n.t("lockscreen.editor.sec.div_media_btn", "Media Button")
            if (root.objType === "progress_widget") return I18n.t("lockscreen.editor.sec.div_progress", "Meter & Progress")
            if (root.objType === "status_pill") return I18n.t("lockscreen.editor.sec.div_status_pill", "Status Indicator")
            if (root.objType === "notif_badge") return I18n.t("lockscreen.editor.sec.div_notif", "Notifications Behavior")
            if (root.objType === "notif_list") return I18n.t("lockscreen.editor.notif.div_list", "Notifications Container")
            if (root.objType === "notif_icon") return I18n.t("lockscreen.editor.notif.div_icon", "Notification Media Role")
            return I18n.t("lockscreen.editor.sec.div_widget_settings", "Widget Settings")
        }
        iconName: root.objType === "shape" ? "crop.svg" : (root.isWallpaperMask ? "wallpaper.svg" : "settings.svg")
        expanded: true

        PasswordShapesSection {
            visible: root.objType === "password_input"
            stateRef: root.stateRef
        }
        AuthFeedbackSection {
            visible: root.objType === "auth_feedback"
            stateRef: root.stateRef
        }
        ShapeGeometrySection {
            visible: root.objType === "shape"
            stateRef: root.stateRef
        }
        MediaArtSection {
            visible: WidgetRegistry.isMediaArt(root.objType)
            stateRef: root.stateRef
        }
        Loader {
            Layout.fillWidth: true
            visible: root.isWallpaperMask
            active: visible
            sourceComponent: WallpaperMaskSection {
                stateRef: root.stateRef
                screenName: root.screenName
                wallpaperPath: root.wallpaperPath
            }
        }
        Loader {
            Layout.fillWidth: true
            visible: root.objType === "password_submit"
            active: visible
            sourceComponent: PasswordSubmitSection { stateRef: root.stateRef }
        }
        Loader {
            Layout.fillWidth: true
            visible: WidgetRegistry.isPowerButton(root.objType)
            active: visible
            sourceComponent: PowerButtonSection { stateRef: root.stateRef }
        }
        Loader {
            Layout.fillWidth: true
            visible: WidgetRegistry.isMediaButton(root.objType)
            active: visible
            sourceComponent: MediaButtonSection { stateRef: root.stateRef }
        }
        Loader {
            Layout.fillWidth: true
            visible: root.objType === "progress_widget"
            active: visible
            sourceComponent: ProgressWidgetSection { stateRef: root.stateRef }
        }
        Loader {
            Layout.fillWidth: true
            visible: root.objType === "status_pill"
            active: visible
            sourceComponent: StatusPillSection { stateRef: root.stateRef }
        }
        SquishySwitch {
            visible: root.objType === "notif_badge"
            label: I18n.t("lockscreen.editor.sec.hide_no_notifs", "Hide when no notifications")
            checked: root.stateRef ? root.stateRef.hideWhenEmpty : false
            onToggled: val => {
                if (root.stateRef) root.stateRef.hideWhenEmpty = val
            }
        }
        Loader {
            Layout.fillWidth: true
            visible: root.objType === "notif_list"
            active: visible
            sourceComponent: NotifListSection { stateRef: root.stateRef }
        }
        Loader {
            Layout.fillWidth: true
            visible: root.objType === "notif_icon"
            active: visible
            sourceComponent: NotifIconSection { stateRef: root.stateRef }
        }
    }

    // =========================================================================
    // TIPOGRAFIA Y FORMATO
    // =========================================================================
    InspectorCard {
        visible: root.hasTypography
        title: I18n.t("lockscreen.editor.sec.typo_format", "Typography & Format")
        iconName: "text-fields.svg"
        expanded: true

        TypographySection {
            stateRef: root.stateRef
        }
    }

    // =========================================================================
    // COLOR Y CONTORNO
    // =========================================================================
    InspectorCard {
        visible: root.hasAppearance
        title: I18n.t("lockscreen.editor.sec.color_stroke", "Color & Border")
        iconName: "format-highlight.svg"
        expanded: true

        AppearanceSection {
            stateRef: root.stateRef
        }
    }

    // =========================================================================
    // POSICION, ESCALA Y PIVOTE
    // =========================================================================
    InspectorCard {
        visible: !root.isWallpaperMask
        title: I18n.t("lockscreen.editor.sec.pos_scale_pivot", "Position, Scale & Pivot")
        iconName: "center-focus.svg"
        expanded: !root.hasWidgetSpecificCard && !root.hasTypography

        // Tira compacta de alineación rápida SVG
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { mode: "left",     icon: "align-horizontal-left.svg" },
                    { mode: "center_h", icon: "align-horizontal-center.svg" },
                    { mode: "right",    icon: "align-horizontal-right.svg" },
                    { mode: "top",      icon: "align-vertical-top.svg" },
                    { mode: "center_v", icon: "align-vertical-center.svg" },
                    { mode: "bottom",   icon: "align-vertical-bottom.svg" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    height: 26
                    radius: 6
                    color: alHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: alHov.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    HoverHandler { id: alHov }
                    Image {
                        anchors.centerIn: parent
                        width: 13; height: 13
                        source: Theme.iconsPath + modelData.icon
                        sourceSize: Qt.size(13, 13)
                        layer.enabled: root.visible
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: alHov.hovered ? Theme.accent : Theme.text }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.alignSelectedObjects(modelData.mode)
                    }
                }
            }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.sec.pos_x", "X Position")
            propertyKey: "posX"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.posX : 0
            from: Math.min(-Math.round(root.screenWidth * 2), Math.floor((root.stateRef ? root.stateRef.posX : 0) - 200))
            to: Math.max(Math.round(root.screenWidth * 3), Math.ceil((root.stateRef ? root.stateRef.posX : 0) + 200))
            stepSize: 1; suffix: " px"
            onValueModified: val => { if (root.stateRef) root.stateRef.posX = val }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.sec.pos_y", "Y Position")
            propertyKey: "posY"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.posY : 0
            from: Math.min(-Math.round(root.screenHeight * 2), Math.floor((root.stateRef ? root.stateRef.posY : 0) - 200))
            to: Math.max(Math.round(root.screenHeight * 3), Math.ceil((root.stateRef ? root.stateRef.posY : 0) + 200))
            stepSize: 1; suffix: " px"
            onValueModified: val => { if (root.stateRef) root.stateRef.posY = val }
        }

        // Posicionamiento Responsivo (Ratio % vs Ancla a Bordes) — solo objetos top-level
        ColumnLayout {
            id: anchorSectionCol
            Layout.fillWidth: true
            spacing: 6
            visible: Boolean(root.stateRef && (!root.stateRef.selectedObject || !root.stateRef.selectedObject.groupId))
            property string hoveredAnchorCode: ""
            readonly property bool isAnchorMixed: Boolean(root.stateRef && root.stateRef.mixedFields && (root.stateRef.mixedFields.positionMode || root.stateRef.mixedFields.anchorX || root.stateRef.mixedFields.anchorY))

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: I18n.t("lockscreen.editor.sec.pos_mode", "Anchor Mode")
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }

                Rectangle {
                    visible: anchorSectionCol.isAnchorMixed
                    implicitWidth: mixedAncTxt.implicitWidth + 8
                    height: 16
                    radius: 4
                    color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.2)
                    border.color: Theme.warning
                    border.width: 1
                    Text {
                        id: mixedAncTxt
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.sec.mixed", "Mixed")
                        color: Theme.warning
                        font { family: Theme.fontFamily; pixelSize: 8; bold: true }
                    }
                }

                Item { Layout.fillWidth: true }

                Repeater {
                    model: [
                        { id: "ratio",  label: I18n.t("lockscreen.editor.sec.pm_ratio", "Ratio %") },
                        { id: "anchor", label: I18n.t("lockscreen.editor.sec.pm_anchor", "Edge Anchor") }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: !anchorSectionCol.isAnchorMixed && (root.stateRef ? (root.stateRef.positionMode ?? "ratio") : "ratio") === modelData.id
                        implicitWidth: pmTxt.implicitWidth + 14
                        height: 22
                        radius: 6
                        color: isCur ? Theme.accent : (pmHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1
                        HoverHandler { id: pmHov }
                        Text {
                            id: pmTxt
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isCur ? Theme.surface : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: isCur }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.stateRef && (root.stateRef.selectedObjectId || (root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 0))) {
                                    root.stateRef.setObjectPositionMode("", modelData.id)
                                }
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                visible: root.stateRef && root.stateRef.positionMode === "anchor"

                ColumnLayout {
                    spacing: 3
                    Layout.alignment: Qt.AlignTop

                    GridLayout {
                        columns: 3
                        rowSpacing: 4
                        columnSpacing: 4

                        component ScreenAnchorBtn: Rectangle {
                            id: saBtn
                            required property real aX
                            required property real aY
                            required property string code
                            readonly property bool isSel: {
                                var curX = (root.stateRef && root.stateRef.anchorX !== undefined) ? root.stateRef.anchorX : 0.5
                                var curY = (root.stateRef && root.stateRef.anchorY !== undefined) ? root.stateRef.anchorY : 0.5
                                return Math.abs(curX - aX) < 0.05 && Math.abs(curY - aY) < 0.05
                            }
                            implicitWidth: 22; implicitHeight: 22
                            width: 22; height: 22; radius: 5
                            color: isSel ? Theme.accent : (saHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                            border.color: isSel ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1
                            HoverHandler {
                                id: saHov
                                onHoveredChanged: {
                                    if (hovered) anchorSectionCol.hoveredAnchorCode = saBtn.code
                                    else if (anchorSectionCol.hoveredAnchorCode === saBtn.code) anchorSectionCol.hoveredAnchorCode = ""
                                }
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: saBtn.isSel ? 8 : 4; height: saBtn.isSel ? 8 : 4; radius: width * 0.5
                                color: saBtn.isSel ? Theme.surface : (saHov.hovered ? Theme.accent : Theme.muted)
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.stateRef && (root.stateRef.selectedObjectId || (root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 0))) {
                                        root.stateRef.setObjectAnchorPoint("", saBtn.aX, saBtn.aY, true)
                                    }
                                }
                            }
                        }

                        ScreenAnchorBtn { aX: 0.0; aY: 0.0; code: "TL" }
                        ScreenAnchorBtn { aX: 0.5; aY: 0.0; code: "TC" }
                        ScreenAnchorBtn { aX: 1.0; aY: 0.0; code: "TR" }
                        ScreenAnchorBtn { aX: 0.0; aY: 0.5; code: "ML" }
                        ScreenAnchorBtn { aX: 0.5; aY: 0.5; code: "C"  }
                        ScreenAnchorBtn { aX: 1.0; aY: 0.5; code: "MR" }
                        ScreenAnchorBtn { aX: 0.0; aY: 1.0; code: "BL" }
                        ScreenAnchorBtn { aX: 0.5; aY: 1.0; code: "BC" }
                        ScreenAnchorBtn { aX: 1.0; aY: 1.0; code: "BR" }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: {
                            if (anchorSectionCol.hoveredAnchorCode !== "") return anchorSectionCol.hoveredAnchorCode
                            var cx = (root.stateRef && root.stateRef.anchorX !== undefined) ? root.stateRef.anchorX : 0.5
                            var cy = (root.stateRef && root.stateRef.anchorY !== undefined) ? root.stateRef.anchorY : 0.5
                            var hCode = cx < 0.25 ? "L" : (cx > 0.75 ? "R" : "C")
                            var vCode = cy < 0.25 ? "T" : (cy > 0.75 ? "B" : "M")
                            return (vCode === "M" && hCode === "C") ? "C" : (vCode + hCode)
                        }
                        color: anchorSectionCol.hoveredAnchorCode !== "" ? Theme.accent : Theme.muted
                        font { family: "monospace"; pixelSize: 9; bold: true }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    KitchenSinkSlider {
                        label: I18n.t("lockscreen.editor.sec.anchor_off_x", "Anchor X Offset")
                        propertyKey: "anchorOffsetX"
                        allowExpressions: false
                        stateRef: root.stateRef
                        value: root.stateRef ? root.stateRef.anchorOffsetX : 0
                        from: Math.min(-1920, Math.floor((root.stateRef ? root.stateRef.anchorOffsetX : 0) - 200))
                        to: Math.max(1920, Math.ceil((root.stateRef ? root.stateRef.anchorOffsetX : 0) + 200))
                        stepSize: 1; suffix: " px"
                        onValueModified: val => { if (root.stateRef) root.stateRef.anchorOffsetX = val }
                    }

                    KitchenSinkSlider {
                        label: I18n.t("lockscreen.editor.sec.anchor_off_y", "Anchor Y Offset")
                        propertyKey: "anchorOffsetY"
                        allowExpressions: false
                        stateRef: root.stateRef
                        value: root.stateRef ? root.stateRef.anchorOffsetY : 0
                        from: Math.min(-1080, Math.floor((root.stateRef ? root.stateRef.anchorOffsetY : 0) - 200))
                        to: Math.max(1080, Math.ceil((root.stateRef ? root.stateRef.anchorOffsetY : 0) + 200))
                        stepSize: 1; suffix: " px"
                        onValueModified: val => { if (root.stateRef) root.stateRef.anchorOffsetY = val }
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignRight
                        implicitWidth: resetOffTxt.implicitWidth + 14
                        height: 20
                        radius: 5
                        color: resetOffHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: resetOffHov.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                        border.width: 1
                        HoverHandler { id: resetOffHov }
                        Text {
                            id: resetOffTxt
                            anchors.centerIn: parent
                            text: I18n.t("lockscreen.editor.sec.anchor_reset_0", "Reset (0, 0)")
                            color: resetOffHov.hovered ? Theme.accent : Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.stateRef) {
                                    root.stateRef.anchorOffsetX = 0
                                    root.stateRef.anchorOffsetY = 0
                                }
                            }
                        }
                    }
                }
            }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.sec.uniform_scale", "Uniform Scale")
            propertyKey: "uniformScale"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.uniformScale : 1.0
            from: 0.05
            to: Math.max(5.0, Math.ceil(((root.stateRef ? root.stateRef.uniformScale : 1.0) + 0.5) / 5.0) * 5.0)
            stepSize: (root.stateRef ? root.stateRef.uniformScale : 1.0) > 5.0 ? 0.25 : ((root.stateRef ? root.stateRef.uniformScale : 1.0) > 2.0 ? 0.1 : 0.05)
            decimals: 2; suffix: "x"
            onValueModified: val => { if (root.stateRef) root.stateRef.uniformScale = val }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            KitchenSinkSlider {
                Layout.fillWidth: true
                label: I18n.t("lockscreen.editor.sec.scale_x", "X Scale")
                propertyKey: "scaleX"
                stateRef: root.stateRef
                value: root.stateRef ? root.stateRef.scaleX : 1.0
                from: 0.05
                to: Math.max(5.0, Math.ceil(((root.stateRef ? root.stateRef.scaleX : 1.0) + 0.5) / 5.0) * 5.0)
                stepSize: 0.05; decimals: 2; suffix: "x"
                onValueModified: val => { if (root.stateRef) root.stateRef.scaleX = val }
            }

            KitchenSinkSlider {
                Layout.fillWidth: true
                label: I18n.t("lockscreen.editor.sec.scale_y", "Y Scale")
                propertyKey: "scaleY"
                stateRef: root.stateRef
                value: root.stateRef ? root.stateRef.scaleY : 1.0
                from: 0.05
                to: Math.max(5.0, Math.ceil(((root.stateRef ? root.stateRef.scaleY : 1.0) + 0.5) / 5.0) * 5.0)
                stepSize: 0.05; decimals: 2; suffix: "x"
                onValueModified: val => { if (root.stateRef) root.stateRef.scaleY = val }
            }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.sec.rotation", "Rotation")
            propertyKey: "rotation"
            stateRef: root.stateRef
            value: (root.stateRef && root.stateRef.rotation !== undefined) ? root.stateRef.rotation : 0
            from: -180; to: 180; stepSize: 1; suffix: "°"
            onValueModified: val => { if (root.stateRef) root.stateRef.rotation = val }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.sec.opacity", "Element Opacity")
            propertyKey: "elementOpacity"
            stateRef: root.stateRef
            value: (root.stateRef ? root.stateRef.elementOpacity : 1.0) * 100
            from: 0; to: 100; stepSize: 1; suffix: "%"
            onValueModified: val => { if (root.stateRef) root.stateRef.elementOpacity = val / 100.0 }
        }

        SectionDivider { label: I18n.t("lockscreen.editor.sec.pivot_anchor", "Pivot Point (Anchor)") }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            GridLayout {
                columns: 3
                rowSpacing: 4
                columnSpacing: 4

                component PivotAnchorBtn: Rectangle {
                    id: paBtn
                    required property real pX
                    required property real pY
                    readonly property bool isSel: {
                        var curX = (root.stateRef && root.stateRef.pivotX !== undefined) ? root.stateRef.pivotX : 0.5
                        var curY = (root.stateRef && root.stateRef.pivotY !== undefined) ? root.stateRef.pivotY : 0.5
                        return Math.abs(curX - pX) < 0.05 && Math.abs(curY - pY) < 0.05
                    }
                    implicitWidth: 24; implicitHeight: 24
                    width: 24; height: 24; radius: 5
                    color: isSel ? Theme.accent : (paHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                    border.color: isSel ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    HoverHandler { id: paHov }

                    Rectangle {
                        anchors.centerIn: parent
                        width: paBtn.isSel ? 8 : 4; height: paBtn.isSel ? 8 : 4; radius: width * 0.5
                        color: paBtn.isSel ? Theme.surface : (paHov.hovered ? Theme.accent : Theme.muted)
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.stateRef) return
                            if (root.stateRef.keepVisualPosOnPivotEdit) {
                                root.stateRef.setPivotKeepVisualPosition(paBtn.pX, paBtn.pY)
                            } else {
                                root.stateRef.pivotX = paBtn.pX
                                root.stateRef.pivotY = paBtn.pY
                            }
                        }
                    }
                }

                PivotAnchorBtn { pX: 0.0; pY: 0.0 }
                PivotAnchorBtn { pX: 0.5; pY: 0.0 }
                PivotAnchorBtn { pX: 1.0; pY: 0.0 }
                PivotAnchorBtn { pX: 0.0; pY: 0.5 }
                PivotAnchorBtn { pX: 0.5; pY: 0.5 }
                PivotAnchorBtn { pX: 1.0; pY: 0.5 }
                PivotAnchorBtn { pX: 0.0; pY: 1.0 }
                PivotAnchorBtn { pX: 0.5; pY: 1.0 }
                PivotAnchorBtn { pX: 1.0; pY: 1.0 }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                SquishySwitch {
                    label: I18n.t("lockscreen.editor.sec.lock_visual_pos", "Lock visual position")
                    checked: root.stateRef ? root.stateRef.keepVisualPosOnPivotEdit : false
                    onToggled: val => { if (root.stateRef) root.stateRef.keepVisualPosOnPivotEdit = val }
                }

                KitchenSinkSlider {
                    label: I18n.t("lockscreen.editor.sec.pivot_x", "X Pivot")
                    propertyKey: "pivotX"
                    stateRef: root.stateRef
                    value: (root.stateRef && root.stateRef.pivotX !== undefined ? root.stateRef.pivotX : 0.5) * 100
                    from: -50; to: 150; stepSize: 1; suffix: "%"
                    onValueModified: val => {
                        if (!root.stateRef) return
                        var nX = Number((val / 100.0).toFixed(4))
                        if (root.stateRef.keepVisualPosOnPivotEdit) {
                            root.stateRef.setPivotKeepVisualPosition(nX, (root.stateRef.pivotY !== undefined ? root.stateRef.pivotY : 0.5))
                        } else {
                            root.stateRef.pivotX = nX
                        }
                    }
                }

                KitchenSinkSlider {
                    label: I18n.t("lockscreen.editor.sec.pivot_y", "Y Pivot")
                    propertyKey: "pivotY"
                    stateRef: root.stateRef
                    value: (root.stateRef && root.stateRef.pivotY !== undefined ? root.stateRef.pivotY : 0.5) * 100
                    from: -50; to: 150; stepSize: 1; suffix: "%"
                    onValueModified: val => {
                        if (!root.stateRef) return
                        var nY = Number((val / 100.0).toFixed(4))
                        if (root.stateRef.keepVisualPosOnPivotEdit) {
                            root.stateRef.setPivotKeepVisualPosition((root.stateRef.pivotX !== undefined ? root.stateRef.pivotX : 0.5), nY)
                        } else {
                            root.stateRef.pivotY = nY
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 28
            radius: 7
            color: rstTHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
            border.width: 1
            HoverHandler { id: rstTHov }
            RowLayout {
                anchors.centerIn: parent
                spacing: 6
                Image {
                    width: 12; height: 12
                    source: Theme.iconsPath + "refresh.svg"
                    sourceSize: Qt.size(12, 12)
                    layer.enabled: root.visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }
                Text {
                    text: I18n.t("lockscreen.editor.sec.reset_transform", "Reset Transform")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.stateRef) root.stateRef.resetActiveObjectTransform()
            }
        }
    }

    // =========================================================================
    // IDENTIDAD, PANTALLA Y FOCO
    // =========================================================================
    InspectorCard {
        title: I18n.t("lockscreen.editor.sec.screen_identity", "Screen & Identity")
        iconName: "monitor.svg"
        expanded: false

        Text {
            text: I18n.t("lockscreen.editor.sec.alias_label", "Symbolic alias (ID for actions & prop())")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
        }

        Rule9TextInput {
            text: root.stateRef ? (root.stateRef.alias ?? "") : ""
            placeholder: I18n.t("lockscreen.editor.sec.alias_ph", "e.g. player_bg, clock…")
            showClearBtn: true
            onTextModified: newText => {
                if (root.stateRef) root.stateRef.setAlias(newText)
            }
        }

        Text {
            text: I18n.t("lockscreen.editor.sec.target_screen", "Target Screen")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 5

            component TargetScreenChip: Rectangle {
                id: tsChip
                required property string screenId
                required property string label
                readonly property bool isCur: (root.stateRef ? (root.stateRef.targetScreen ?? "all") : "all") === screenId
                height: 24
                implicitWidth: tsTxt.implicitWidth + 14
                radius: 6
                color: isCur ? Theme.accent : (tsHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                HoverHandler { id: tsHov }
                Text {
                    id: tsTxt
                    anchors.centerIn: parent
                    text: tsChip.label
                    color: tsChip.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: tsChip.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!root.stateRef) return
                        root.stateRef.targetScreen = tsChip.screenId
                        root.stateRef.setObjectTargetScreen(root.stateRef.selectedObjectId, tsChip.screenId)
                    }
                }
            }

            TargetScreenChip { screenId: "all"; label: I18n.t("lockscreen.editor.sec.scr_all", "All") }
            TargetScreenChip { screenId: "primary"; label: I18n.t("lockscreen.editor.sec.scr_primary", "Primary") }
            TargetScreenChip { screenId: "secondary"; label: I18n.t("lockscreen.editor.sec.scr_secondary", "Secondary") }
            TargetScreenChip { screenId: "landscape"; label: I18n.t("lockscreen.editor.sec.scr_landscape", "Landscape") }
            TargetScreenChip { screenId: "portrait"; label: I18n.t("lockscreen.editor.sec.scr_portrait", "Portrait") }
            Repeater {
                model: Quickshell.screens ?? []
                delegate: TargetScreenChip {
                    required property var modelData
                    screenId: modelData ? modelData.name : ""
                    label: modelData ? modelData.name : ""
                }
            }
        }

        Text {
            text: I18n.t("lockscreen.editor.sec.focus_rule", "Focus Rule")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: [
                    { id: "always", label: I18n.t("lockscreen.editor.sec.focus_always", "Always") },
                    { id: "focused_only", label: I18n.t("lockscreen.editor.sec.focus_focused", "Focused") },
                    { id: "ambient_only", label: I18n.t("lockscreen.editor.sec.focus_ambient", "Ambient") }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isCur: (root.stateRef ? (root.stateRef.focusMode ?? "always") : "always") === modelData.id
                    Layout.fillWidth: true
                    height: 24
                    radius: 6
                    color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        color: isCur ? Theme.surface : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: isCur }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.stateRef) return
                            root.stateRef.focusMode = modelData.id
                            root.stateRef.setObjectFocusMode(root.stateRef.selectedObjectId, modelData.id)
                        }
                    }
                }
            }
        }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.sec.auto_dpi", "Proportional Scaling (Auto DPI)")
            checked: root.stateRef ? root.stateRef.responsiveScale : true
            onToggled: val => {
                if (!root.stateRef) return
                root.stateRef.responsiveScale = val
                root.stateRef.setObjectResponsiveScale(root.stateRef.selectedObjectId, val)
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: root.stateRef && root.stateRef.responsiveScale

            Text {
                text: I18n.t("lockscreen.editor.sec.scale_mode", "Scaling Criterion")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: [
                        { id: "fitMin", label: I18n.t("lockscreen.editor.sec.sm_fit", "Auto Fit") },
                        { id: "height", label: I18n.t("lockscreen.editor.sec.sm_height", "Height") },
                        { id: "width",  label: I18n.t("lockscreen.editor.sec.sm_width", "Width") },
                        { id: "none",   label: I18n.t("lockscreen.editor.sec.sm_none", "1:1 DPI") }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: (root.stateRef ? (root.stateRef.scaleMode ?? "fitMin") : "fitMin") === modelData.id
                        Layout.fillWidth: true
                        height: 22
                        radius: 6
                        color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isCur ? Theme.surface : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: isCur }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.stateRef) return
                                root.stateRef.scaleMode = modelData.id
                                root.stateRef.setObjectScaleMode(root.stateRef.selectedObjectId, modelData.id)
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: {
                    var scrs = Quickshell.screens ?? []
                    var cur = root.stateRef ? (root.stateRef.targetScreen ?? "all") : "all"
                    var list = []
                    for (var i = 0; i < scrs.length; i++) {
                        if (scrs[i] && scrs[i].name !== cur) list.push(scrs[i].name)
                    }
                    return list
                }
                delegate: Rectangle {
                    required property string modelData
                    Layout.fillWidth: true
                    height: 26
                    radius: 6
                    color: dupScrHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                    border.width: 1
                    HoverHandler { id: dupScrHov }
                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 4
                        Image {
                            width: 11; height: 11
                            source: Theme.iconsPath + "content-copy.svg"
                            sourceSize: Qt.size(11, 11)
                            layer.enabled: root.visible
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                        }
                        Text {
                            text: I18n.t("lockscreen.editor.sec.dup_to_prefix", "Duplicate to %1").replace("%1", modelData)
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.duplicateObjectToScreen(root.stateRef.selectedObjectId, modelData)
                    }
                }
            }
        }
    }
}
