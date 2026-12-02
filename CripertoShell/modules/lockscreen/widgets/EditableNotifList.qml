import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell.Widgets
import CripertoShell 1.0
import ".."
import "."

WidgetWrapper {
    id: root

    property var listData: null
    property var context: null
    objectData: listData

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 360) : 360
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 340) : 340
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real minScale: Math.min(effScaleX, effScaleY)

    contentWidth: Math.max(80, Math.round(baseW * effScaleX))
    contentHeight: Math.max(60, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    // Configuración del widget notif_list
    readonly property string templateGroupId: effectiveData ? String(effectiveData.templateGroupId || "") : ""
    readonly property string flowDirection: effectiveData ? String(effectiveData.flowDirection || "top_to_bottom") : "top_to_bottom"
    readonly property real cardSpacing: effectiveData ? Math.max(0, Number(effectiveData.cardSpacing ?? 10)) : 10
    readonly property int maxItems: effectiveData ? Math.max(0, Math.round(Number(effectiveData.maxItems ?? 10))) : 10
    readonly property string stackEffect: effectiveData ? String(effectiveData.stackEffect || "list") : "list"
    readonly property string dismissMode: effectiveData ? String(effectiveData.dismissMode || "swipe") : "swipe"
    readonly property real swipeThreshold: effectiveData ? Math.max(0.1, Math.min(0.85, Number(effectiveData.swipeThreshold ?? 0.35))) : 0.35
    readonly property string privacyOverride: effectiveData ? String(effectiveData.privacyOverride || "inherit") : "inherit"
    readonly property bool hideWhenEmpty: effectiveData ? Boolean(effectiveData.hideWhenEmpty) : false

    readonly property bool isHorizontalFlow: flowDirection === "left_to_right" || flowDirection === "right_to_left"
    readonly property bool allowDismissNow: (!root.isEditMode || root.isInteractivePreview)
        && (typeof LockscreenConfig === "undefined" || LockscreenConfig.allowNotifDismissOnLock === true)
        && root.dismissMode !== "none"
    readonly property bool swipeEnabled: allowDismissNow && (dismissMode === "swipe" || dismissMode === "both")
    readonly property bool buttonEnabled: (root.isEditMode || allowDismissNow) && (dismissMode === "button" || dismissMode === "both")

    readonly property string effectivePrivacyMode: {
        if (privacyOverride !== "inherit") return privacyOverride
        if (typeof LockscreenConfig !== "undefined" && LockscreenConfig.notifPrivacyMode) {
            return String(LockscreenConfig.notifPrivacyMode)
        }
        return "hide_body"
    }

    // Resolución reactiva de hijos del grupo plantilla
    readonly property var templateChildren: {
        var _mr = root.stateRef ? root.stateRef.metaRevision : 0
        var objs = (root.stateRef && root.stateRef.objects) ? root.stateRef.objects : []
        if (!root.templateGroupId || root.templateGroupId === "") return []
        var list = []
        for (var i = 0; i < objs.length; i++) {
            var o = objs[i]
            if (o && o.groupId === root.templateGroupId && o.type !== "group" && o.type !== "wallpaper_mask") {
                list.push(o)
            }
        }
        list.sort(function(a, b) { return (a.zIndex ?? 0) - (b.zIndex ?? 0) })
        return list
    }

    readonly property bool hasTemplateGroup: templateChildren.length > 0

    // Bounding box del grupo plantilla para renderizar tarjetas en escala nativa
    readonly property var templateBounds: {
        var _mr = root.stateRef ? root.stateRef.metaRevision : 0
        if (!hasTemplateGroup) {
            return { cx: 0, cy: 0, w: Math.min(340, Math.max(220, baseW - 8)), h: 82 }
        }
        var minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity
        for (var i = 0; i < templateChildren.length; i++) {
            var c = templateChildren[i]
            var isSel = root.isEditMode && root.stateRef && root.stateRef.selectedObjectId === c.id
            var ox = isSel ? Number(root.stateRef.groupOffsetX ?? 0) : Number(c.groupOffsetX ?? 0)
            var oy = isSel ? Number(root.stateRef.groupOffsetY ?? 0) : Number(c.groupOffsetY ?? 0)
            var sx = isSel ? Number(root.stateRef.scaleX ?? 1) * Number(root.stateRef.uniformScale ?? 1) : Number(c.scaleX ?? 1) * Number(c.uniformScale ?? 1)
            var sy = isSel ? Number(root.stateRef.scaleY ?? 1) * Number(root.stateRef.uniformScale ?? 1) : Number(c.scaleY ?? 1) * Number(c.uniformScale ?? 1)
            var bw = isSel ? Number(root.stateRef.baseWidth ?? (c.baseWidth ?? 200)) : Number(c.baseWidth ?? 200)
            var bh = isSel ? Number(root.stateRef.baseHeight ?? (c.baseHeight ?? 36)) : Number(c.baseHeight ?? 36)
            var cw = bw * sx
            var ch = bh * sy
            minX = Math.min(minX, ox - cw * 0.5)
            maxX = Math.max(maxX, ox + cw * 0.5)
            minY = Math.min(minY, oy - ch * 0.5)
            maxY = Math.max(maxY, oy + ch * 0.5)
        }
        return {
            cx: (minX + maxX) * 0.5,
            cy: (minY + maxY) * 0.5,
            w: Math.max(80, maxX - minX),
            h: Math.max(36, maxY - minY)
        }
    }

    readonly property real tplScale: isHorizontalFlow
        ? Math.min(minScale, (root.contentHeight - 4) / Math.max(1, templateBounds.h))
        : Math.min(minScale, Math.max(80, Math.round(root.contentWidth - vbar.reservedSpace)) / Math.max(1, templateBounds.w))
    readonly property real cardW: isHorizontalFlow
        ? Math.max(80, Math.round(templateBounds.w * tplScale))
        : Math.max(80, Math.round(root.contentWidth - (vbar.isShowing ? vbar.reservedSpace : 0)))
    readonly property real cardH: Math.max(20, Math.round(templateBounds.h * tplScale))

    // Modelo unificado con privacidad aplicada (En Editor muestra demo, en Runtime/Probar muestra LockEnv.lockNotifications incluyendo leídas)
    ListModel { id: cardsModel }
    property var _dismissingIds: ({})

    function redactEntry(raw, idx) {
        var mode = root.effectivePrivacyMode
        var appN = String(raw.appName || "")
        var sum = String(raw.summary || "")
        var bod = String(raw.bodyPlain || raw.bodyRaw || "")
        var img = String(raw.imgSrc || "")
        var appIc = String(raw.appIcon || "")

        var outApp = appN !== "" ? appN : I18n.t("lockscreen.notif.hidden_unknown", "Unknown")
        var outTitle = sum !== "" ? sum : outApp
        var outContent = bod
        var outImg = img

        if (mode === "hide_body") {
            outContent = I18n.t("lockscreen.notif.hidden_content", "Hidden content, unlock to read")
            outImg = ""
        } else if (mode === "count_only") {
            outApp = I18n.t("lockscreen.notif.hidden_unknown", "Unknown")
            outTitle = I18n.t("lockscreen.notif.hidden_unknown", "Unknown")
            outContent = I18n.t("lockscreen.notif.hidden_content", "Hidden content, unlock to read")
            outImg = ""
            appIc = ""
        }

        return {
            "notifId": raw.notifId,
            "appName": outApp,
            "title": outTitle,
            "content": outContent,
            "appIcon": appIc,
            "imgSrc": outImg,
            "timestamp": String(raw.timestamp || Qt.formatTime(new Date(), "hh:mm")),
            "urgency": Number(raw.urgency !== undefined ? raw.urgency : 1),
            "index": idx
        }
    }

    function syncCards() {
        var lang_ = I18n.currentLanguage
        var desired = []
        if (root.isEditMode && !root.isInteractivePreview) {
            var demos = [
                { notifId: -1, appName: "Discord", appIcon: "discord", summary: "Ana", bodyPlain: I18n.t("lockscreen.notif.demo_1", "Sent you the new lockscreen preset"), imgSrc: "", timestamp: "15:42", urgency: 1 },
                { notifId: -2, appName: "Spotify", appIcon: "spotify", summary: I18n.t("lockscreen.notif.demo_2_title", "Now Playing"), bodyPlain: "Daft Punk - Instant Crush", imgSrc: "", timestamp: "15:39", urgency: 0 },
                { notifId: -3, appName: "System", appIcon: "dialog-information", summary: I18n.t("lockscreen.notif.demo_3_title", "Update Ready"), bodyPlain: I18n.t("lockscreen.notif.demo_3_body", "Restart to apply pending updates"), imgSrc: "", timestamp: "15:20", urgency: 2 }
            ]
            var targetDemoCount = LockEnv.hasSimOverride("notifCount")
                ? Math.max(0, Math.min(20, LockEnv.notifCount))
                : demos.length
            var dLimit = root.maxItems > 0 ? Math.min(targetDemoCount, root.maxItems) : targetDemoCount
            for (var d = 0; d < dLimit; d++) {
                var baseDemo = demos[d % demos.length]
                var rowDemo = (d < demos.length) ? baseDemo : {
                    notifId: -(d + 1),
                    appName: baseDemo.appName,
                    appIcon: baseDemo.appIcon,
                    summary: baseDemo.summary + " #" + (d + 1),
                    bodyPlain: baseDemo.bodyPlain,
                    imgSrc: "",
                    timestamp: baseDemo.timestamp,
                    urgency: baseDemo.urgency
                }
                desired.push(redactEntry(rowDemo, d))
            }
        } else {
            var srcList = LockEnv.lockNotifications || []
            var total = srcList.length
            var limit = root.maxItems > 0 ? Math.min(total, root.maxItems) : total
            for (var i = 0; i < limit; i++) {
                var row = srcList[i]
                if (!row) continue
                if (root._dismissingIds[String(row.notifId)]) continue
                desired.push(redactEntry(row, desired.length))
            }
        }

        // In-place diff by notifId to preserve delegates, scroll position, and FBOs
        var desiredIds = {}
        for (var di = 0; di < desired.length; di++) desiredIds[String(desired[di].notifId)] = true
        for (var rm = cardsModel.count - 1; rm >= 0; rm--) {
            if (!desiredIds[String(cardsModel.get(rm).notifId)]) {
                cardsModel.remove(rm, 1)
            }
        }
        var roleKeys = ["appName", "title", "content", "appIcon", "imgSrc", "timestamp", "urgency", "index"]
        for (var ti = 0; ti < desired.length; ti++) {
            var entry = desired[ti]
            var eid = String(entry.notifId)
            var foundIdx = -1
            for (var fi = ti; fi < cardsModel.count; fi++) {
                if (String(cardsModel.get(fi).notifId) === eid) {
                    foundIdx = fi
                    break
                }
            }
            if (foundIdx === -1) {
                cardsModel.insert(ti, entry)
            } else {
                if (foundIdx !== ti) cardsModel.move(foundIdx, ti, 1)
                var cur = cardsModel.get(ti)
                for (var rk = 0; rk < roleKeys.length; rk++) {
                    var k = roleKeys[rk]
                    if (cur[k] !== entry[k]) cardsModel.setProperty(ti, k, entry[k])
                }
            }
        }
    }

    onIsEditModeChanged: syncCards()
    onIsInteractivePreviewChanged: syncCards()
    onMaxItemsChanged: syncCards()
    onEffectivePrivacyModeChanged: syncCards()
    Component.onCompleted: syncCards()

    Connections {
        target: LockEnv
        ignoreUnknownSignals: true
        function onLockNotificationsChanged() { root.syncCards() }
    }
    Connections {
        target: I18n
        function onCurrentLanguageChanged() { root.syncCards() }
    }

    readonly property bool isEmptyCollapsed: (!root.isEditMode || root.isInteractivePreview) && root.hideWhenEmpty && cardsModel.count === 0

    function performDismiss(nid) {
        if (!root.allowDismissNow) return
        var nKey = String(nid)
        var nextDis = Object.assign({}, root._dismissingIds)
        nextDis[nKey] = true
        root._dismissingIds = nextDis
        LockEnv.dismissLockNotification(nid)
        syncCards()
    }

    Item {
        id: listContainer
        x: Math.round(root.objPosX - root.contentWidth / 2)
        y: Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        opacity: root.isEmptyCollapsed ? 0.0 : root.objOpacity
        visible: root.visible && (root.isEditMode || opacity > 0.001)
        transformOrigin: Item.Center

        Behavior on opacity {
            enabled: LockEnv.animationsAllowed
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        transform: PerspectiveTransform {
            originX: root.contentWidth * root.objPivotX
            originY: root.contentHeight * root.objPivotY
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        // Guía visual en Editor (marco punteado + badge por fuera para no quitar espacio a las tarjetas)
        Rectangle {
            anchors.fill: parent
            visible: root.isEditMode && !root.isInteractivePreview
            radius: Math.round(12 * root.minScale)
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.14)
            border.color: root.isSelected ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            border.width: 1.5
            z: -1

            Rectangle {
                anchors.bottom: parent.top
                anchors.bottomMargin: 5
                anchors.left: parent.left
                anchors.leftMargin: 4
                height: 18
                width: edBadgeTxt.implicitWidth + 12
                radius: 6
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                border.color: Theme.accent
                border.width: 1

                Text {
                    id: edBadgeTxt
                    anchors.centerIn: parent
                    text: root.hasTemplateGroup
                        ? I18n.t("lockscreen.editor.notif.badge_tpl", "Notifications (Template)")
                        : I18n.t("lockscreen.editor.notif.badge_def", "Notifications (Default Card)")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }
            }
        }

        ListView {
            id: notifListView
            anchors.fill: parent
            anchors.topMargin: 0
            clip: true
            model: cardsModel
            orientation: root.isHorizontalFlow ? ListView.Horizontal : ListView.Vertical
            verticalLayoutDirection: (root.flowDirection === "bottom_to_top") ? ListView.BottomToTop : ListView.TopToBottom
            layoutDirection: (root.flowDirection === "right_to_left") ? Qt.RightToLeft : Qt.LeftToRight
            spacing: Math.round(root.cardSpacing * root.minScale)
            interactive: !root.isEditMode || root.isInteractivePreview
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: CustomScrollBar {
                id: vbar
                suppressed: root.isHorizontalFlow || (root.isEditMode && !root.isInteractivePreview)
            }

            delegate: Item {
                id: cardDelegate
                required property int index
                required property var notifId
                required property string appName
                required property string title
                required property string content
                required property string appIcon
                required property string imgSrc
                required property string timestamp
                required property int urgency

                width: root.cardW
                height: root.cardH

                readonly property var notifPayload: ({
                    notifId: cardDelegate.notifId,
                    appName: cardDelegate.appName,
                    title: cardDelegate.title,
                    content: cardDelegate.content,
                    appIcon: cardDelegate.appIcon,
                    imgSrc: cardDelegate.imgSrc,
                    timestamp: cardDelegate.timestamp,
                    urgency: cardDelegate.urgency,
                    index: cardDelegate.index
                })

                onNotifIdChanged: {
                    cardSurface.x = 0
                    cardSurface.y = 0
                    cardSurface._dismissing = false
                }

                Item {
                    id: cardSurface
                    width: parent.width
                    height: parent.height
                    property bool _dismissing: false

                    // Escala uniforme 1.0 para no deformar/achicar tarjetas inferiores; cascada solo atenúa opacidad respecto al viewport
                    readonly property real cascadeScale: 1.0
                    readonly property real viewportOffset: {
                        if (root.stackEffect !== "cascade") return 0.0
                        if (root.isHorizontalFlow) {
                            var stepX = Math.max(1, root.cardW + notifListView.spacing)
                            return Math.max(0.0, (cardDelegate.x - notifListView.contentX) / stepX)
                        }
                        var stepY = Math.max(1, root.cardH + notifListView.spacing)
                        return Math.max(0.0, (cardDelegate.y - notifListView.contentY) / stepY)
                    }
                    readonly property real cascadeAlpha: (root.stackEffect === "cascade")
                        ? Math.max(0.72, 1.0 - Math.min(viewportOffset, 4.0) * 0.07)
                        : 1.0
                    readonly property real swipeProgress: root.isHorizontalFlow
                        ? Math.min(1.0, Math.abs(y) / Math.max(1, height * root.swipeThreshold))
                        : Math.min(1.0, Math.abs(x) / Math.max(1, width * root.swipeThreshold))

                    scale: cascadeScale
                    transformOrigin: Item.Center
                    opacity: _dismissing ? 0.0 : (cascadeAlpha * (1.0 - swipeProgress * 0.45))

                    Behavior on opacity {
                        enabled: LockEnv.animationsAllowed
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        enabled: LockEnv.animationsAllowed
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    Behavior on x {
                        enabled: !swipeDrag.active && LockEnv.animationsAllowed
                        SpringAnimation { spring: 8.2; damping: 0.88; mass: 0.45; epsilon: 0.3 }
                    }
                    Behavior on y {
                        enabled: !swipeDrag.active && LockEnv.animationsAllowed
                        SpringAnimation { spring: 8.2; damping: 0.88; mass: 0.45; epsilon: 0.3 }
                    }

                    function triggerCardDismiss() {
                        if (_dismissing || !root.allowDismissNow) return
                        _dismissing = true
                        dismissCommitTimer.pendingId = cardDelegate.notifId
                        if (root.isHorizontalFlow) {
                            cardSurface.y = (cardSurface.y >= 0 ? 1 : -1) * (cardSurface.height + 24)
                        } else {
                            cardSurface.x = (cardSurface.x >= 0 ? 1 : -1) * (cardSurface.width + 24)
                        }
                        dismissCommitTimer.restart()
                    }

                    Timer {
                        id: dismissCommitTimer
                        property var pendingId: undefined
                        interval: 150
                        repeat: false
                        onTriggered: {
                            if (pendingId !== undefined) root.performDismiss(pendingId)
                        }
                    }

                    DragHandler {
                        id: swipeDrag
                        enabled: root.swipeEnabled && !cardSurface._dismissing
                        target: cardSurface
                        xAxis.enabled: !root.isHorizontalFlow
                        yAxis.enabled: root.isHorizontalFlow
                        onActiveChanged: {
                            if (!active && !cardSurface._dismissing) {
                                if (cardSurface.swipeProgress >= 1.0) {
                                    cardSurface.triggerCardDismiss()
                                } else {
                                    cardSurface.x = 0
                                    cardSurface.y = 0
                                }
                            }
                        }
                    }

                    // 1. Renderizado con Grupo Plantilla elegido por el usuario
                    Repeater {
                        model: root.hasTemplateGroup ? root.templateChildren : []
                        delegate: NotifCardChildRenderer {
                            required property var modelData
                            childData: modelData
                            notifItem: cardDelegate.notifPayload
                            stateRef: root.stateRef
                            tplCenterX: root.templateBounds.cx
                            tplCenterY: root.templateBounds.cy
                            cardW: cardSurface.width
                            cardH: cardSurface.height
                            cardScale: root.tplScale
                            isEditMode: root.isEditMode && !root.isInteractivePreview
                            dismissMode: root.dismissMode
                            allowDismissNow: root.allowDismissNow
                            scopeId: root.templateGroupId || "@"
                            onDismissRequested: nid => cardSurface.triggerCardDismiss()
                        }
                    }

                    // 2. Fallback elegante si no hay Grupo Plantilla vinculado todavía (perezoso)
                    Loader {
                        anchors.fill: parent
                        active: !root.hasTemplateGroup
                        sourceComponent: Component {
                            Rectangle {
                                anchors.fill: parent
                                radius: Math.round(14 * root.minScale)
                                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.78)
                                border.color: cardDelegate.urgency === 2
                                    ? Theme.danger
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                                border.width: 1

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: Math.round(10 * root.minScale)
                                    spacing: Math.round(10 * root.minScale)

                                    ClippingRectangle {
                                        id: defIconBox
                                        Layout.preferredWidth: Math.round(36 * root.minScale)
                                        Layout.preferredHeight: Math.round(36 * root.minScale)
                                        radius: Math.round(10 * root.minScale)
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)

                                        readonly property string srcUrl: {
                                            var img = cardDelegate.imgSrc
                                            if (img !== "" && !(img.startsWith("image://qsimage/") && typeof NotificationStore !== "undefined" && NotificationStore.isSecondaryProcess)) {
                                                return img.startsWith("/") ? ("file://" + img) : img
                                            }
                                            var ic = cardDelegate.appIcon
                                            if (ic !== "" && typeof NotificationStore !== "undefined" && NotificationStore.resolveIconUrl) {
                                                return String(NotificationStore.resolveIconUrl(ic) || "")
                                            }
                                            return ""
                                        }

                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: cardDelegate.imgSrc !== "" ? 0 : Math.round(6 * root.minScale)
                                            visible: defIconBox.srcUrl !== ""
                                            source: defIconBox.srcUrl
                                            sourceSize: Qt.size(64, 64)
                                            fillMode: cardDelegate.imgSrc !== "" ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                            asynchronous: true
                                            cache: false
                                        }
                                        CrispSvgIcon {
                                            anchors.centerIn: parent
                                            width: Math.max(6, Math.round(18 * root.minScale))
                                            height: Math.max(6, Math.round(18 * root.minScale))
                                            visible: defIconBox.srcUrl === ""
                                            source: Theme.iconsPath + "notifications.svg"
                                            colorizationColor: Theme.accent
                                            colorizeEnabled: true
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 2

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Text {
                                                text: cardDelegate.appName
                                                color: Theme.accent
                                                font { family: Theme.fontFamily; pixelSize: Math.max(5, Math.round(10 * root.minScale)); bold: true }
                                                elide: Text.ElideRight
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: cardDelegate.timestamp
                                                color: Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: Math.max(5, Math.round(10 * root.minScale)) }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: cardDelegate.title
                                            color: Theme.text
                                            font { family: Theme.fontFamily; pixelSize: Math.max(5, Math.round(12 * root.minScale)); bold: true }
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: cardDelegate.content
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: Math.max(5, Math.round(11 * root.minScale)) }
                                            elide: Text.ElideRight
                                            maximumLineCount: 2
                                            wrapMode: Text.Wrap
                                        }
                                    }

                                    Rectangle {
                                        visible: root.buttonEnabled
                                        Layout.preferredWidth: Math.round(24 * root.minScale)
                                        Layout.preferredHeight: Math.round(24 * root.minScale)
                                        Layout.alignment: Qt.AlignTop
                                        radius: Math.round(12 * root.minScale)
                                        color: defCloseHov.hovered
                                            ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.28)
                                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                        HoverHandler { id: defCloseHov }
                                        CrispSvgIcon {
                                            anchors.centerIn: parent
                                            width: Math.max(6, Math.round(12 * root.minScale))
                                            height: Math.max(6, Math.round(12 * root.minScale))
                                            source: Theme.iconsPath + "close.svg"
                                            colorizationColor: defCloseHov.hovered ? Theme.danger : Theme.text
                                            colorizeEnabled: true
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: cardSurface.triggerCardDismiss()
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
