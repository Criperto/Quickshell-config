import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell.Widgets
import "NotificationClustering.js" as NotifCluster

ColumnLayout {
    id: notifSection
    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: 10

    property Item panelRoot
    readonly property color panelAccentTextColor: Theme.readableOn(Theme.accent, Theme.surface, 4.5)
    readonly property color accentTextColor: Theme.readableOn(Theme.accent, BarStyleConfig.appletBgColor, 4.5)

    property int draggingNid: -1
    property real draggingOffset: 0
    property bool clearingAll: false

    property var _indexCache: ({})
    property string activeExpandedGroupKey: ""
    property bool _dirtyWhileHidden: false

    ListModel { id: groupedNotifModel }
    readonly property alias groupedNotifModel: groupedNotifModel

    function toggleGroupExpanded(key) {
        if (!key) return
        var k = String(key)
        if (notifSection.activeExpandedGroupKey === k) {
            notifSection.activeExpandedGroupKey = ""
        } else {
            notifSection.activeExpandedGroupKey = k
        }
    }

    function rebuildGroupedModel() {
        var result = NotifCluster.buildGroupedEntries(
            NotificationStore.model, notifSection.activeExpandedGroupKey)
        notifSection._indexCache = result.indexCache
        if (notifSection.activeExpandedGroupKey !== result.keepExpandedKey) {
            notifSection.activeExpandedGroupKey = result.keepExpandedKey
        }
        NotifCluster.syncGroupedModel(groupedNotifModel, result.entries)
    }

    function applyInPlaceNotifUpdate(nid) {
        var sIdx = NotificationStore.findStoredIndex(nid)
        if (sIdx < 0) return

        var gIdx = _indexCache[nid]
        if (gIdx === undefined || gIdx < 0 || gIdx >= groupedNotifModel.count) {
            gIdx = -1
            for (var i = 0; i < groupedNotifModel.count; i++) {
                if (groupedNotifModel.get(i).latestNotifId === nid) {
                    gIdx = i
                    break
                }
            }
        }
        if (gIdx < 0) {
            if (!syncDebounceTimer.running) syncDebounceTimer.start()
            return
        }

        var gItem = groupedNotifModel.get(gIdx)
        var sItem = NotificationStore.model.get(sIdx)
        var gHasProg = (gItem.progressValue !== undefined && gItem.progressValue >= 0)
        var sHasProg = (sItem.progressValue !== undefined && sItem.progressValue >= 0)

        if (gItem.count === 1 && gItem.latestNotifId === nid && gHasProg === sHasProg) {
            var fields = ["summary", "bodyRaw", "bodyPlain", "progressValue", "imgSrc", "appIcon", "urgency", "defaultIdentifier", "actionButtons"]
            for (var f = 0; f < fields.length; f++) {
                var key = fields[f]
                if (gItem[key] !== sItem[key]) {
                    groupedNotifModel.setProperty(gIdx, key, sItem[key])
                }
            }
            return
        }

        if (!syncDebounceTimer.running) syncDebounceTimer.start()
    }

    onVisibleChanged: {
        if (visible && _dirtyWhileHidden) {
            _dirtyWhileHidden = false
            rebuildGroupedModel()
        }
    }

    Connections {
        target: NotificationStore.model
        function onCountChanged() {
            if (NotificationStore.isBatchDismissing) return
            if (!notifSection.visible) {
                notifSection._dirtyWhileHidden = true
                return
            }
            notifSection.rebuildGroupedModel()
        }
    }

    Connections {
        target: NotificationStore
        function onIsBatchDismissingChanged() {
            if (!NotificationStore.isBatchDismissing) {
                if (!notifSection.visible) {
                    notifSection._dirtyWhileHidden = true
                    return
                }
                notifSection.rebuildGroupedModel()
            }
        }
        function onNotifUpdated(nid) {
            if (NotificationStore.isBatchDismissing) return
            if (!notifSection.visible) {
                notifSection._dirtyWhileHidden = true
                return
            }
            notifSection.applyInPlaceNotifUpdate(nid)
        }
    }

    Timer {
        id: syncDebounceTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (!notifSection.visible) {
                notifSection._dirtyWhileHidden = true
                return
            }
            notifSection.rebuildGroupedModel()
        }
    }

    Component.onCompleted: notifSection.rebuildGroupedModel()

    property int draggingListIndex: {
        if (draggingNid === -1) return -1
        var idx = _indexCache[draggingNid]
        return idx !== undefined ? idx : -1
    }

    readonly property bool isRecordingMuted: NotifOsdConfig.dndWhileRecording && RecordingState.recording
    readonly property bool hasDndSwitch: !SidePanelConfig.hasDndTile
    readonly property bool hasClearBtn: !isRecordingMuted && NotificationStore.model.count > 0

    Timer {
        id: clearAllTimer
        interval: 250 + Math.min(NotificationStore.model.count, 8) * 45 + 50
        onTriggered: {
            NotificationStore.clearAll()
            notifSection.clearingAll = false
            notifSection.activeExpandedGroupKey = ""
        }
    }

    // Encabezado Notificaciones [Icon + Notificaciones] ... [DND] [Limpiar]
    Item {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.preferredHeight: 28

        Row {
            anchors.left: parent.left
            anchors.right: rightControls.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            BellSwingAnim {
                id: notifBellSwing
                watchDndOff: notifSection.visible
            }

            Image {
                width: 18; height: 18
                anchors.verticalCenter: parent.verticalCenter
                source: Theme.iconsPath + ((NotificationStore.doNotDisturb || isRecordingMuted) ? "notifications-off.svg" : "notifications.svg")
                sourceSize: Qt.size(18, 18)
                transformOrigin: Item.Top
                rotation: notifBellSwing.swingAngle
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: (NotificationStore.doNotDisturb || isRecordingMuted) ? Theme.muted : Theme.text
                }
            }

            Text {
                text: I18n.t("applets.notifications.title")
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle; bold: true }
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                width: Math.min(implicitWidth, parent.width - 26)
            }
        }

        // Switch DND y Botón Limpiar
        Row {
            id: rightControls
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            // Switch DND (se oculta con la misma animación que Limpiar si el botón "dnd" ya está en la grilla)
            Item {
                id: dndContainer
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                height: 22
                width: notifSection.hasDndSwitch ? dndRow.implicitWidth : 0
                opacity: notifSection.hasDndSwitch ? 1.0 : 0.0
                visible: opacity > 0.001 || width > 0.5

                Behavior on width {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.0
                        damping: 0.65
                        mass: 1.0
                        epsilon: 0.25
                    }
                }

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                Row {
                    id: dndRow
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5

                    Text {
                        text: I18n.t("applets.notifications.dnd")
                        color: NotificationStore.doNotDisturb ? Theme.success : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                        anchors.verticalCenter: parent.verticalCenter
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 200 }
                        }
                    }

                    Rectangle {
                        width: 34; height: 18; radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        color: NotificationStore.doNotDisturb
                            ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.85)
                            : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 200 }
                        }

                        Rectangle {
                            width: 12; height: 12; radius: 6
                            color: NotificationStore.doNotDisturb ? Theme.textOn(Theme.success) : Theme.text
                            anchors.verticalCenter: parent.verticalCenter
                            x: NotificationStore.doNotDisturb ? parent.width - width - 3 : 3
                            Behavior on x {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: dndContainer.opacity > 0.5
                            onClicked: NotificationStore.doNotDisturb = !NotificationStore.doNotDisturb
                        }
                    }
                }
            }

            // Contenedor expandible para el Botón Limpiar
            Item {
                id: clearBtnContainer
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                height: 22
                width: notifSection.hasClearBtn ? (clearBtn.implicitWidth + (notifSection.hasDndSwitch ? 8 : 0)) : 0
                opacity: notifSection.hasClearBtn ? 1.0 : 0.0
                visible: opacity > 0.001 || width > 0.5

                Behavior on width {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.0
                        damping: 0.65
                        mass: 1.0
                        epsilon: 0.25
                    }
                }

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    id: clearBtn
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 22
                    implicitWidth: clearLabel.implicitWidth + 16
                    radius: 8
                    scale: clearMa.pressed ? 0.94 : 1
                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                    }
                    color: clearMa.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                        : clearHov.containsMouse
                          ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                          : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 80 }
                    }

                    Rectangle {
                        id: clearFlash
                        anchors.fill: parent; radius: 8
                        color: Theme.accent; opacity: 0
                    }
                    SequentialAnimation {
                        id: clearFlashAnim
                        NumberAnimation { target: clearFlash; property: "opacity"; to: 0.30; duration: 60 }
                        NumberAnimation { target: clearFlash; property: "opacity"; to: 0; duration: 180 }
                    }

                    Text {
                        id: clearLabel
                        anchors.centerIn: parent
                        text: I18n.t("common.actions.clear")
                        color: notifSection.panelAccentTextColor
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                    }
                    HoverHandler { id: clearHov }
                    MouseArea {
                        id: clearMa
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        enabled: clearBtnContainer.opacity > 0.5
                        onClicked: {
                            if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                                clearAllTimer.stop()
                                NotificationStore.clearAll()
                                notifSection.clearingAll = false
                                notifSection.activeExpandedGroupKey = ""
                                return
                            }
                            clearFlashAnim.restart()
                            if (!notifSection.clearingAll) {
                                notifSection.clearingAll = true
                                clearAllTimer.start()
                            }
                        }
                    }
                }
            }
        }
    }

    // Área de lista de notificaciones
    ClippingRectangle {
        id: listArea
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 16
        color: "transparent"

        // Estado vacío o notificaciones ocultas por grabación
        Column {
            anchors.centerIn: parent
            visible: isRecordingMuted || NotificationStore.model.count === 0
            spacing: 7
            Image {
                width: 28; height: 28
                anchors.horizontalCenter: parent.horizontalCenter
                source: Theme.iconsPath + (isRecordingMuted ? "notifications-off.svg" : "notifications.svg")
                sourceSize: Qt.size(28, 28)
                opacity: 0.22
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.text
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: isRecordingMuted ? I18n.t("applets.notifications.hidden_recording") : I18n.t("applets.notifications.empty")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
            }
        }

        // Lista con agrupación y swipe to dismiss
        ListView {
            id: notifListView
            anchors.fill: parent
            visible: !isRecordingMuted && NotificationStore.model.count > 0
            model: notifSection.groupedNotifModel
            spacing: 8
            clip: true
            readonly property bool _sbVis: notifSb.isShowing
            readonly property int firstVisibleIndex: indexAt(2, contentY + 2)

            ScrollBar.vertical: CustomScrollBar {
                id: notifSb
                anchors.right: parent.right
                anchors.rightMargin: 16
            }

            add: Transition {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220; easing.type: Easing.OutCubic }
            }
            addDisplaced: Transition {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { property: "y"; duration: 200; easing.type: Easing.OutCubic }
            }
            removeDisplaced: Transition {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { property: "y"; duration: 200; easing.type: Easing.OutCubic }
            }

            // Delegate de tarjeta con agrupación y arrastre
            delegate: Item {
                id: notifDel
                transform: Translate { x: baseCenter + dragX + adjX }

                property real baseCenter: 16
                property real dragX: 0
                property real adjX: {
                    if (notifSection.draggingListIndex === -1) return 0
                    if (notifSection.draggingNid === notifDel.itemId) return 0
                    var dist = Math.abs(notifDel.listIndex - notifSection.draggingListIndex)
                    var factor = dist === 1 ? 0.35 : 0.0
                    var offset = notifSection.draggingOffset * factor
                    var limit = notifDel.width / 8
                    if (offset > limit) offset = limit
                    if (offset < -limit) offset = -limit
                    return offset
                }

                Behavior on adjX {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation { spring: 7.0; damping: 0.80; mass: 1.0; epsilon: 0.25 }
                }
                Behavior on dragX {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (typeof dragHandler !== "undefined" && !dragHandler.active) && !dismissSwipeAnim.running
                    SpringAnimation { spring: 7.0; damping: 0.80; mass: 1.0; epsilon: 0.25 }
                }

                // Roles del modelo con nombres protegidos contra shadowing
                readonly property int    itemId:        (model && model.latestNotifId !== undefined) ? model.latestNotifId : ((model && model.notifId !== undefined) ? model.notifId : -1)
                readonly property string itemGroupKey:  (model && model.groupKey) ? String(model.groupKey) : ""
                readonly property int    itemCount:     (model && model.count !== undefined) ? model.count : 1
                readonly property bool   itemIsGroup:   itemCount > 1
                readonly property var    itemNidList:   {
                    var raw = (model && model.nidListJson) ? model.nidListJson : "[]"
                    try { return JSON.parse(raw) } catch(e) { return [] }
                }
                readonly property var    groupItems:    {
                    var raw = (model && model.itemsJson) ? model.itemsJson : "[]"
                    try { return JSON.parse(raw) } catch(e) { return [] }
                }
                readonly property bool   isExpanded:    itemIsGroup && (notifSection.activeExpandedGroupKey === itemGroupKey)

                onItemIdChanged: {
                    if (typeof notifDel !== "undefined" && !dismissSwipeAnim.running) {
                        notifDel.dragX = 0
                    }
                }
                property bool   clearAnimMode: false
                readonly property bool isSidepanelLeft: SidePanelConfig.position === "izquierda"
                readonly property real dismissDistance: (notifDel.width * 1.35 + 120)
                property int    listIndex:     index
                readonly property int animIndex: listIndex - (ListView.view.firstVisibleIndex >= 0 ? ListView.view.firstVisibleIndex : 0)
                property string itemSummary:   (model && model.summary) || ""
                property string itemBody:      (model && model.bodyPlain) || ""
                property string itemAppName:   (model && model.appName) || ""
                property string itemAppIcon:   (model && model.appIcon) || ""
                property string itemTimestamp: (model && model.timestamp) || ""
                property int    itemUrgency:   (model && model.urgency !== undefined) ? model.urgency : 1
                property string itemDefId:     (model && model.defaultIdentifier) || ""
                property var    itemBtns:      {
                    var rawBtns = (model && model.actionButtons) ? model.actionButtons : null
                    if (!rawBtns) return []
                    try { return JSON.parse(rawBtns || "[]") } catch(e) { return [] }
                }
                property string itemImgSrc:    (model && model.imgSrc) || ""
                property int    itemProgress:  (model && model.progressValue !== undefined) ? model.progressValue : -1

                width:  ListView.view.width - 32 - (ListView.view._sbVis ? 8 : 0)

                property bool ready: false
                Component.onCompleted: ready = true

                readonly property real headerH: Math.max(22, (typeof headerRow !== "undefined" && headerRow.implicitHeight > 0) ? headerRow.implicitHeight : 24)
                readonly property real chromeHeight: 8 + headerH + 6 + 8
                readonly property real cardCollapsedHeight: chromeHeight + ((typeof collapsedContentCol !== "undefined" && collapsedContentCol.implicitHeight > 0) ? collapsedContentCol.implicitHeight : 0)
                readonly property real cardExpandedHeight: chromeHeight + ((typeof expandedContentCol !== "undefined" && expandedContentCol.implicitHeight > 0) ? expandedContentCol.implicitHeight : 0)

                readonly property real targetDeckHeight: (itemIsGroup && !isExpanded) ? (itemCount >= 3 ? 6 : 4) : 0
                property real deckHeight: targetDeckHeight
                Behavior on deckHeight {
                    enabled: notifDel.ready && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }

                readonly property real targetHeight: isExpanded
                    ? cardExpandedHeight
                    : (cardCollapsedHeight + targetDeckHeight)

                height: targetHeight

                Behavior on height {
                    enabled: notifDel.ready && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring:  10.00
                        damping: 0.65
                        mass:    1.00
                        epsilon: 0.25
                    }
                }

                opacity: Math.max(0, 1 - (Math.abs(notifDel.dragX) / (notifDel.width * 0.85)))

                // Indicadores visuales de tarjetas apiladas debajo (Deck con Scissor Cutout)
                Item {
                    id: deckArea
                    z: -1
                    visible: notifDel.itemIsGroup && notifDel.deckHeight > 0.01
                    anchors.top: cardRect.bottom
                    anchors.topMargin: -1
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    height: Math.ceil(notifDel.deckHeight) + 1
                    clip: true

                    // Tarjeta Deck 1 (inmediatamente debajo de cardRect)
                    Rectangle {
                        z: -1
                        visible: opacity > 0.001
                        opacity: notifDel.deckHeight > 1.0 ? 1.0 : (notifDel.deckHeight / 1.0)
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 120 }
                        }
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 16
                        height: 24
                        y: 3 - height
                        radius: cardRect.radius
                        color: Qt.rgba(
                            BarStyleConfig.appletBgColor.r,
                            BarStyleConfig.appletBgColor.g,
                            BarStyleConfig.appletBgColor.b,
                            Math.min(1.0, BarStyleConfig.effectiveAppletOpacity + 0.06))
                        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                        border.width: 1
                    }

                    // Tarjeta Deck 2 (segunda tarjeta más profunda, para grupos >= 3)
                    Rectangle {
                        z: -2
                        visible: notifDel.itemCount >= 3 && opacity > 0.001
                        opacity: notifDel.deckHeight > 3.0 ? 1.0 : Math.max(0, (notifDel.deckHeight - 1.0) / 2.0)
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 120 }
                        }
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 32
                        height: 24
                        y: 6 - height
                        radius: cardRect.radius
                        color: Qt.rgba(
                            BarStyleConfig.appletBgColor.r,
                            BarStyleConfig.appletBgColor.g,
                            BarStyleConfig.appletBgColor.b,
                            Math.min(1.0, BarStyleConfig.effectiveAppletOpacity + 0.03))
                        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09)
                        border.width: 1
                    }
                }

                DragHandler {
                    id: dragHandler
                    enabled: !notifDel.isExpanded
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false

                    onTranslationChanged: {
                        var tx = translation.x
                        var maxDrag = notifDel.width * 1.5
                        if (tx > maxDrag) tx = maxDrag
                        if (tx < -maxDrag) tx = -maxDrag

                        notifDel.dragX = tx
                        notifSection.draggingOffset = tx
                    }

                    onActiveChanged: {
                        if (active) {
                            notifSection.draggingNid = notifDel.itemId
                        } else {
                            notifSection.draggingNid = -1
                            notifSection.draggingOffset = 0

                            if (Math.abs(notifDel.dragX) > notifDel.width / 8) {
                                if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                                    if (notifDel.itemIsGroup) {
                                        NotificationStore.dismissGroup(notifDel.itemNidList)
                                    } else {
                                        NotificationStore.dismissNotif(notifDel.itemId)
                                    }
                                    return
                                }
                                var dir = notifDel.dragX > 0 ? 1 : -1
                                dismissSwipeAnim.to = dir * notifDel.dismissDistance
                                dismissSwipeAnim.restart()
                            } else {
                                notifDel.dragX = 0
                            }
                        }
                    }
                }

                NumberAnimation {
                    id: dismissSwipeAnim
                    target: notifDel
                    property: "dragX"
                    duration: 250
                    easing.type: Easing.OutCubic
                    onFinished: {
                        if (!notifDel.clearAnimMode) {
                            if (notifDel.itemIsGroup) {
                                NotificationStore.dismissGroup(notifDel.itemNidList)
                            } else {
                                NotificationStore.dismissNotif(notifDel.itemId)
                            }
                        }
                    }
                }

                Connections {
                    target: notifSection
                    function onClearingAllChanged() {
                        if (notifSection.clearingAll) {
                            clearStaggerTimer.start()
                        } else {
                            notifDel.clearAnimMode = false
                        }
                    }
                }
                Timer {
                    id: clearStaggerTimer
                    interval: Math.max(0, notifDel.animIndex) * 45
                    onTriggered: {
                        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) return
                        notifDel.clearAnimMode = true
                        var outDir = notifDel.isSidepanelLeft ? -1 : 1
                        dismissSwipeAnim.to = outDir * notifDel.dismissDistance
                        dismissSwipeAnim.restart()
                    }
                }

                // Tarjeta principal con recorte de bordes (clip: true)
                Rectangle {
                    id: cardRect
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: Math.max(0, notifDel.height - notifDel.deckHeight)
                    radius: 12
                    clip: true
                    color: Qt.rgba(
                        BarStyleConfig.appletBgColor.r,
                        BarStyleConfig.appletBgColor.g,
                        BarStyleConfig.appletBgColor.b,
                        Math.min(1.0, BarStyleConfig.effectiveAppletOpacity + 0.10))

                    border.color: itemUrgency === 2
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.7)
                        : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                    border.width: 1

                    // Cabecera fija: Icono + Nombre + Badge Urgencia + Timestamp + X
                    RowLayout {
                        id: headerRow
                        anchors {
                            left:  parent.left;  leftMargin:  10
                            right: parent.right; rightMargin: 10
                            top:   parent.top;   topMargin:   8
                        }
                        spacing: 6
                        opacity: Math.max(0, 1 - (Math.abs(notifDel.dragX) / (notifDel.width * 0.70)))

                            NotificationIconBadge {
                                imgSrc: notifDel.itemImgSrc
                                appIcon: notifDel.itemAppIcon
                                iconSize: 22
                                badgedBoxSize: 30
                                badgeSize: 16
                                badgeRadius: 4
                                asynchronous: false
                                cache: true
                            }

                            Text {
                                Layout.fillWidth: true
                                text:  notifDel.itemAppName
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
                                elide: Text.ElideRight
                            }

                            // Badge de Urgencia
                            Rectangle {
                                visible: notifDel.itemUrgency === 2 || notifDel.itemUrgency === 0
                                height: 18
                                width:  urgText.implicitWidth + 12
                                radius: 6

                                color: notifDel.itemUrgency === 2
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                    : (notifDel.itemUrgency === 1
                                        ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                                        : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.15))

                                border.color: notifDel.itemUrgency === 2
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.50)
                                    : (notifDel.itemUrgency === 1
                                        ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.25)
                                        : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.30))
                                border.width: 1

                                Text {
                                    id: urgText
                                    anchors.centerIn: parent
                                    text: notifDel.itemUrgency === 2
                                        ? I18n.t("applets.notifications.urgent")
                                        : (notifDel.itemUrgency === 1
                                            ? I18n.t("osd.urgency_normal")
                                            : I18n.t("osd.urgency_low"))
                                    color: notifDel.itemUrgency === 2
                                        ? notifSection.accentTextColor
                                        : (notifDel.itemUrgency === 1 ? Theme.text : Theme.muted)
                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeCaption; bold: true }
                                }
                            }

                            Text {
                                text:    notifDel.itemTimestamp
                                color:   Theme.text
                                opacity: 0.65
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                            }

                            // Botón X de descarte
                            Rectangle {
                                width: 20; height: 20; radius: 10
                                color: xHov.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10) : "transparent"
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 80 }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: "×"; font.pixelSize: Math.round(15 * Theme.fontSizeScale)
                                    font.family: Theme.fontFamily
                                    color: xHov.containsMouse ? Theme.text : Theme.muted
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        ColorAnimation { duration: 80 }
                                    }
                                }
                                HoverHandler { id: xHov }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                                            if (notifDel.itemIsGroup) {
                                                NotificationStore.dismissGroup(notifDel.itemNidList)
                                            } else {
                                                NotificationStore.dismissNotif(notifDel.itemId)
                                            }
                                            return
                                        }
                                        var outDir = notifDel.isSidepanelLeft ? -1 : 1
                                        dismissSwipeAnim.to = outDir * notifDel.dismissDistance
                                        dismissSwipeAnim.restart()
                                    }
                                }
                            }
                    }

                    // CONTENEDOR DE CONTENIDO DINÁMICO (Clipped)
                    Item {
                        id: contentArea
                        clip: true
                        anchors {
                            left: parent.left; leftMargin: 10
                            right: parent.right; rightMargin: 10
                            top: headerRow.bottom; topMargin: 6
                            bottom: parent.bottom; bottomMargin: 8
                        }
                        opacity: Math.max(0, 1 - (Math.abs(notifDel.dragX) / (notifDel.width * 0.70)))

                        // CONTENIDO COLAPSADO (Notificación líder)
                        Column {
                            id: collapsedContentCol
                            width: parent.width
                            anchors.top: parent.top
                            spacing: 6
                            opacity: notifDel.isExpanded ? 0.0 : 1.0
                            visible: opacity > 0.001
                            enabled: !notifDel.isExpanded

                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                            }

                            // Resumen
                            Text {
                                width:   parent.width
                                visible: notifDel.itemSummary !== ""
                                text:    notifDel.itemSummary
                                color:   Theme.text
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide:   Text.ElideRight
                            }

                            // Cuerpo
                            Text {
                                width:   parent.width
                                visible: notifDel.itemBody !== ""
                                text:    notifDel.itemBody
                                color:   Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.72)
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                wrapMode: Text.WordWrap
                                maximumLineCount: 3
                                elide:   Text.ElideRight
                            }

                            // Progreso (si aplica)
                            NotificationProgressBar {
                                visible: notifDel.itemProgress >= 0
                                width: parent.width
                                rowHeight: 14
                                barHeight: 6
                                barRadius: 3
                                labelPixelSize: Theme.fontSizeSmall
                                progressValue: notifDel.itemProgress
                            }

                            // Botones de acción
                            Flow {
                                width: parent.width
                                spacing: 8
                                visible: notifDel.itemBtns.length > 0 || notifDel.itemDefId !== ""

                                NotificationActionButton {
                                    visible: notifDel.itemDefId !== ""
                                    text: I18n.t("common.actions.open")
                                    textColor: notifSection.accentTextColor
                                    onClicked: NotificationStore.invokeAction(notifDel.itemId, notifDel.itemDefId)
                                }

                                Repeater {
                                    model: notifDel.itemBtns
                                    delegate: NotificationActionButton {
                                        required property var modelData
                                        text: modelData.text || ""
                                        textColor: notifSection.accentTextColor
                                        onClicked: NotificationStore.invokeAction(notifDel.itemId, modelData.identifier)
                                    }
                                }
                            }

                            // Botón cápsula: "+N notificaciones similares · Ver todas ⌄"
                            Rectangle {
                                visible: notifDel.itemIsGroup
                                width: parent.width
                                height: 28
                                radius: 8
                                color: groupFooterHov.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
                                border.color: groupFooterHov.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                                border.width: 1

                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 100 }
                                }
                                Behavior on border.color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 100 }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Image {
                                        width: 13; height: 13
                                        source: Theme.iconsPath + "notifications.svg"
                                        sourceSize: Qt.size(13, 13)
                                        opacity: groupFooterHov.containsMouse ? 0.9 : 0.6
                                        layer.enabled: visible
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: notifSection.accentTextColor
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "+" + (notifDel.itemCount - 1) + " " + I18n.t("applets.notifications.similar_count", "notificaciones similares")
                                        color: groupFooterHov.containsMouse ? Theme.text : Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: I18n.t("applets.notifications.expand", "Ver todas")
                                        color: notifSection.accentTextColor
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                                    }

                                    Image {
                                        width: 12; height: 12
                                        source: Theme.iconsPath + "chevron-down.svg"
                                        sourceSize: Qt.size(12, 12)
                                        rotation: notifDel.isExpanded ? 180 : 0
                                        Behavior on rotation {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                        }
                                        layer.enabled: visible
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: notifSection.accentTextColor
                                        }
                                    }
                                }

                                HoverHandler { id: groupFooterHov }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: notifSection.toggleGroupExpanded(notifDel.itemGroupKey)
                                }
                            }
                        }

                        // CONTENIDO EXPANDIDO (Sub-tarjetas individuales)
                        Column {
                            id: expandedContentCol
                            visible: notifDel.itemIsGroup
                            width: parent.width
                            anchors.top: parent.top
                            spacing: 6
                            topPadding: 2
                            opacity: notifDel.isExpanded ? 1.0 : 0.0
                            enabled: notifDel.isExpanded

                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                            }

                                // Lista de todas las sub-tarjetas individuales del grupo
                                Repeater {
                                    model: notifDel.groupItems
                                    delegate: Rectangle {
                                        id: childCard
                                        width: expandedContentCol.width
                                        height: childCol.implicitHeight + 16
                                        radius: 10
                                        color: childCardHov.containsMouse
                                            ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.065)
                                            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.035)
                                        border.color: modelData.urgency === 2
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                                            : (childCardHov.containsMouse
                                                ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                                                : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08))
                                        border.width: 1
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            ColorAnimation { duration: 80 }
                                        }
                                        Behavior on border.color {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            ColorAnimation { duration: 80 }
                                        }

                                        HoverHandler { id: childCardHov }

                                        readonly property var childBtns: {
                                            try { return JSON.parse(modelData.actionButtons || "[]") } catch(e) { return [] }
                                        }

                                        readonly property int childNotifId: (modelData && modelData.notifId !== undefined) ? modelData.notifId : -1

                                        property real dragX: 0
                                        transform: Translate { x: childCard.dragX }
                                        opacity: Math.max(0, 1 - (Math.abs(childCard.dragX) / (childCard.width * 0.85)))

                                        Behavior on dragX {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (typeof childDragHandler !== "undefined" && !childDragHandler.active) && !childDismissAnim.running
                                            SpringAnimation { spring: 7.0; damping: 0.80; mass: 1.0; epsilon: 0.25 }
                                        }

                                        DragHandler {
                                            id: childDragHandler
                                            target: null
                                            xAxis.enabled: true
                                            yAxis.enabled: false

                                            onTranslationChanged: {
                                                var tx = translation.x
                                                var maxDrag = childCard.width * 1.5
                                                if (tx > maxDrag) tx = maxDrag
                                                if (tx < -maxDrag) tx = -maxDrag
                                                childCard.dragX = tx
                                            }

                                            onActiveChanged: {
                                                if (!active) {
                                                    if (Math.abs(childCard.dragX) > childCard.width / 8) {
                                                        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                                                            NotificationStore.dismissNotif(childCard.childNotifId)
                                                            return
                                                        }
                                                        var dir = childCard.dragX > 0 ? 1 : -1
                                                        childDismissAnim.to = dir * (childCard.width * 1.35 + 80)
                                                        childDismissAnim.restart()
                                                    } else {
                                                        childCard.dragX = 0
                                                    }
                                                }
                                            }
                                        }

                                        NumberAnimation {
                                            id: childDismissAnim
                                            target: childCard
                                            property: "dragX"
                                            duration: 250
                                            easing.type: Easing.OutCubic
                                            onFinished: {
                                                NotificationStore.dismissNotif(childCard.childNotifId)
                                            }
                                        }

                                        Column {
                                            id: childCol
                                            anchors {
                                                left: parent.left; leftMargin: 10
                                                right: parent.right; rightMargin: 10
                                                top: parent.top; topMargin: 8
                                            }
                                            spacing: 5

                                            // Cabecera del hijo: Título + Timestamp + Botón X
                                            RowLayout {
                                                width: parent.width
                                                spacing: 6

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.summary || ""
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                                    elide: Text.ElideRight
                                                    visible: (modelData.summary || "") !== ""
                                                }

                                                Text {
                                                    text: modelData.timestamp || ""
                                                    color: Theme.muted
                                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                                }

                                                Rectangle {
                                                    width: 20; height: 20; radius: 10
                                                    color: childXHov.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
                                                    Behavior on color {
                                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                        ColorAnimation { duration: 80 }
                                                    }
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "×"
                                                        font.pixelSize: Math.round(14 * Theme.fontSizeScale)
                                                        font.family: Theme.fontFamily
                                                        color: childXHov.containsMouse ? Theme.text : Theme.muted
                                                        Behavior on color {
                                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                            ColorAnimation { duration: 80 }
                                                        }
                                                    }
                                                    HoverHandler { id: childXHov }
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                                                                NotificationStore.dismissNotif(childCard.childNotifId)
                                                                return
                                                            }
                                                            var outDir = notifDel.isSidepanelLeft ? -1 : 1
                                                            childDismissAnim.to = outDir * (childCard.width * 1.35 + 80)
                                                            childDismissAnim.restart()
                                                        }
                                                    }
                                                }
                                            }

                                            // Cuerpo individual
                                            Text {
                                                width: parent.width
                                                visible: (modelData.bodyPlain || "") !== ""
                                                text: modelData.bodyPlain || ""
                                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.78)
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 3
                                                elide: Text.ElideRight
                                            }

                                            // Barra de progreso individual
                                            NotificationProgressBar {
                                                visible: modelData.progressValue !== undefined && modelData.progressValue >= 0
                                                width: parent.width
                                                rowHeight: 12
                                                barHeight: 5
                                                barRadius: 2.5
                                                labelPixelSize: Theme.fontSizeSmall
                                                animateWidth: false
                                                progressValue: modelData.progressValue !== undefined ? modelData.progressValue : -1
                                            }

                                            // Botones de acción individuales
                                            Flow {
                                                width: parent.width
                                                spacing: 6
                                                visible: (childCard.childBtns.length > 0) || (modelData.defaultIdentifier && modelData.defaultIdentifier !== "")

                                                NotificationActionButton {
                                                    visible: Boolean(modelData.defaultIdentifier && modelData.defaultIdentifier !== "")
                                                    text: I18n.t("common.actions.open")
                                                    buttonHeight: 22
                                                    horizontalPadding: 14
                                                    buttonRadius: 6
                                                    textColor: notifSection.accentTextColor
                                                    fontPixelSize: Theme.fontSizeSmall
                                                    animatePressScale: false
                                                    flashOnClick: false
                                                    onClicked: NotificationStore.invokeAction(modelData.notifId, modelData.defaultIdentifier)
                                                }

                                                Repeater {
                                                    model: childCard.childBtns
                                                    delegate: NotificationActionButton {
                                                        required property var modelData
                                                        text: modelData.text || ""
                                                        buttonHeight: 22
                                                        horizontalPadding: 14
                                                        buttonRadius: 6
                                                        textColor: notifSection.accentTextColor
                                                        fontPixelSize: Theme.fontSizeSmall
                                                        animatePressScale: false
                                                        flashOnClick: false
                                                        onClicked: NotificationStore.invokeAction(childCard.childNotifId, modelData.identifier)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Botón inferior para contraer grupo
                                Rectangle {
                                    width: parent.width
                                    height: 24
                                    radius: 6
                                    color: collapseHov.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        ColorAnimation { duration: 80 }
                                    }
                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text {
                                            text: I18n.t("applets.notifications.collapse", "Contraer grupo")
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                        }
                                        Image {
                                            width: 12; height: 12
                                            anchors.verticalCenter: parent.verticalCenter
                                            source: Theme.iconsPath + "chevron-down.svg"
                                            sourceSize: Qt.size(12, 12)
                                            rotation: 180
                                            layer.enabled: visible
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: Theme.muted
                                            }
                                        }
                                    }
                                    HoverHandler { id: collapseHov }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: notifSection.toggleGroupExpanded(notifDel.itemGroupKey)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
