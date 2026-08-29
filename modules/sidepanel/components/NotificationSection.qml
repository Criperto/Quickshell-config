import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell.Widgets

ColumnLayout {
    id: notifSection
    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: 10

    property Item panelRoot

    property int draggingNid: -1
    property real draggingOffset: 0
    property bool clearingAll: false

    property var _indexCache: ({})

    Connections {
        target: NotificationStore.model
        function onCountChanged() {
            var c = NotificationStore.model.count
            var cache = {}
            for (var i = 0; i < c; i++) {
                var item = NotificationStore.model.get(i)
                if (item) cache[item.notifId] = i
            }
            notifSection._indexCache = cache
        }
    }

    property int draggingListIndex: {
        if (draggingNid === -1) return -1
        var idx = _indexCache[draggingNid]
        return idx !== undefined ? idx : -1
    }

    Timer {
        id: _postDragGuard
        interval: 700
        running: false
        repeat: false
    }

    onDraggingNidChanged: {
        if (draggingNid === -1) {
            _postDragGuard.restart()
        }
    }

    readonly property bool isRecordingMuted: NotifOsdConfig.dndWhileRecording && RecordingState.recording
    readonly property bool hasClearBtn: !isRecordingMuted && NotificationStore.model.count > 0

    Timer {
        id: clearAllTimer
        interval: 250 + Math.min(NotificationStore.model.count, 8) * 45 + 50
        onTriggered: {
            NotificationStore.clearAll()
            notifSection.clearingAll = false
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

            Image {
                width: 18; height: 18
                anchors.verticalCenter: parent.verticalCenter
                source: Theme.iconsPath + ((NotificationStore.doNotDisturb || isRecordingMuted) ? "notifications-off.svg" : "notifications.svg")
                sourceSize: Qt.size(18, 18)
                layer.enabled: true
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

        // Switch DND y Botón Limpiar (animados suavemente con SpringAnimation sin rebote)
        Row {
            id: rightControls
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            // Switch DND
            Row {
                id: dndRow
                spacing: 5
                anchors.verticalCenter: parent.verticalCenter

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
                        color: Theme.text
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
                        onClicked: NotificationStore.doNotDisturb = !NotificationStore.doNotDisturb
                    }
                }
            }

            // Contenedor expandible para el Botón Limpiar (SpringAnimation para width, NumberAnimation para opacity)
            Item {
                id: clearBtnContainer
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                height: 22
                width: notifSection.hasClearBtn ? (clearBtn.implicitWidth + 8) : 0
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
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                    }
                    HoverHandler { id: clearHov }
                    MouseArea {
                        id: clearMa
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        enabled: clearBtnContainer.opacity > 0.5
                        onClicked: {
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

    // ── ÁREA DE LISTA DE NOTIFICACIONES ───────────────────────────
    ClippingRectangle {
        id: listArea
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 16
        color: "transparent"

        // ESTADO VACÍO O NOTIFICACIONES OCULTAS POR GRABACIÓN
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
                layer.enabled: true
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

        // LISTA CON SWIPE TO DISMISS
        ListView {
            id: notifListView
            anchors.fill: parent
            visible: !isRecordingMuted && NotificationStore.model.count > 0
            model: NotificationStore.model
            spacing: 6
            clip: true
            readonly property bool _sbVis: !GeneralConfig.hideScrollbars && (typeof notifSb !== "undefined" && notifSb.size < 1.0)
            readonly property int firstVisibleIndex: indexAt(2, contentY + 2)

            ScrollBar.vertical: ScrollBar {
                id: notifSb
                policy: GeneralConfig.hideScrollbars ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
                visible: !GeneralConfig.hideScrollbars && (size < 1.0)
                width: 4
                anchors.right: parent.right
                anchors.rightMargin: 16
                contentItem: Rectangle {
                    implicitWidth: 4
                    radius: 2
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                }
            }

            add: Transition {
                enabled: Theme.animationsEnabled
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 250 }
            }
            remove: Transition {
                enabled: Theme.animationsEnabled
                NumberAnimation { property: "opacity"; to: 0; duration: 250 }
            }
            addDisplaced: Transition {
                enabled: Theme.animationsEnabled
                NumberAnimation { property: "y"; duration: 250; easing.type: Easing.OutCubic }
            }
            removeDisplaced: Transition {
                enabled: Theme.animationsEnabled
                NumberAnimation { property: "y"; duration: 250; easing.type: Easing.OutCubic }
            }

            // DELEGATE DE TARJETA CON SWIPE / ARRASTRE
            delegate: Rectangle {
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
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (typeof dragHandler !== "undefined" && !dragHandler.active)
                    SpringAnimation { spring: 7.0; damping: 0.80; mass: 1.0; epsilon: 0.25 }
                }

                property int    itemId:        (typeof notifId !== "undefined") ? notifId : ((model && model.notifId !== undefined) ? model.notifId : -1)
                onItemIdChanged: {
                    if (typeof notifDel !== "undefined") {
                        notifDel.dragX = 0
                    }
                }
                property bool   clearAnimMode: false
                readonly property bool isSidepanelLeft: SidePanelConfig.position === "izquierda"
                readonly property real dismissDistance: (notifDel.width * 1.35 + 120)
                property int    listIndex:     index
                readonly property int animIndex: listIndex - (ListView.view.firstVisibleIndex >= 0 ? ListView.view.firstVisibleIndex : 0)
                property string itemSummary:   (typeof summary !== "undefined") ? summary : ((model && model.summary) || "")
                property string itemBody:      (typeof bodyPlain !== "undefined") ? bodyPlain : ((model && model.bodyPlain) || "")
                property string itemAppName:   (typeof appName !== "undefined") ? appName : ((model && model.appName) || "")
                property string itemAppIcon:   (typeof appIcon !== "undefined") ? appIcon : ((model && model.appIcon) || "")
                property string itemTimestamp: (typeof timestamp !== "undefined") ? timestamp : ((model && model.timestamp) || "")
                property int    itemUrgency:   (typeof urgency !== "undefined") ? urgency : ((model && model.urgency !== undefined) ? model.urgency : 1)
                property string itemDefId:     (typeof defaultIdentifier !== "undefined") ? defaultIdentifier : ((model && model.defaultIdentifier) || "")
                property var    itemBtns:      {
                    var rawBtns = (typeof actionButtons !== "undefined") ? actionButtons : (model ? model.actionButtons : null)
                    if (!rawBtns) return [];
                    try { return JSON.parse(rawBtns || "[]") } catch(e) { return [] }
                }
                property string itemImgSrc:    (model && model.imgSrc) || ""
                property int    itemProgress:  (model && model.progressValue !== undefined) ? model.progressValue : -1

                width:  ListView.view.width - 32 - (ListView.view._sbVis ? 8 : 0)
                height: notifItemCol.implicitHeight + 16
                opacity: Math.max(0, 1 - (Math.abs(notifDel.dragX) / (notifDel.width * 0.85)))

                radius: 10
                color: Qt.rgba(
                    BarStyleConfig.appletBgColor.r,
                    BarStyleConfig.appletBgColor.g,
                    BarStyleConfig.appletBgColor.b,
                    Math.min(1.0, BarStyleConfig.effectiveAppletOpacity + 0.10))

                border.color: itemUrgency === 2
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.7)
                    : "transparent"
                border.width: itemUrgency === 2 ? 1 : 0

                DragHandler {
                    id: dragHandler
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
                            var nidToDismiss = (model && model.notifId !== undefined) ? model.notifId : notifDel.itemId
                            NotificationStore.dismissNotif(nidToDismiss)
                        }
                    }
                }

                Connections {
                    target: notifSection
                    function onClearingAllChanged() {
                        if (notifSection.clearingAll) clearStaggerTimer.start()
                    }
                }
                Timer {
                    id: clearStaggerTimer
                    interval: Math.max(0, notifDel.animIndex) * 45
                    onTriggered: {
                        notifDel.clearAnimMode = true
                        var outDir = notifDel.isSidepanelLeft ? -1 : 1
                        dismissSwipeAnim.to = outDir * notifDel.dismissDistance
                        dismissSwipeAnim.restart()
                    }
                }

                Column {
                    id: notifItemCol
                    opacity: Math.max(0, 1 - (Math.abs(notifDel.dragX) / (notifDel.width * 0.70)))
                    anchors {
                        left:  parent.left;  leftMargin:  10
                        right: parent.right; rightMargin: 10
                        top:   parent.top;   topMargin:   8
                    }
                    spacing: 5

                    RowLayout {
                        width:   parent.width
                        spacing: 5

                        Item {
                            readonly property bool bothPresent: notifDel.itemImgSrc !== "" && notifDel.itemAppIcon !== ""
                            Layout.preferredWidth:  bothPresent ? 30 : 22
                            Layout.preferredHeight: bothPresent ? 30 : 22
                            Layout.alignment: Qt.AlignVCenter
                            visible: notifDel.itemImgSrc !== "" || notifDel.itemAppIcon !== ""

                            ClippingRectangle {
                                width: 22; height: 22
                                x: 0; y: 0
                                radius: 6; color: "transparent"
                                Image {
                                    anchors.fill: parent
                                    source: {
                                        var s = notifDel.itemImgSrc
                                        if (s !== "") {
                                            if (s.startsWith("/")) return "file://" + s
                                            return s
                                        }
                                        var ic = notifDel.itemAppIcon
                                        if (!ic || ic === "") return ""
                                        return NotificationStore.resolveIconUrl(ic)
                                    }
                                    sourceSize: Qt.size(22, 22)
                                    fillMode: Image.PreserveAspectCrop
                                    smooth: true
                                }
                            }

                            Rectangle {
                                visible: parent.bothPresent
                                width: 16; height: 16
                                anchors.right:  parent.right
                                anchors.bottom: parent.bottom
                                radius: 4; clip: true
                                color: Theme.surface
                                border.color: Qt.rgba(0, 0, 0, 0.35)
                                border.width: 1
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    source: {
                                        var ic = notifDel.itemAppIcon
                                        if (!ic || ic === "") return ""
                                        return NotificationStore.resolveIconUrl(ic)
                                    }
                                    sourceSize: Qt.size(16, 16)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }
                            }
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
                                    ? Theme.accent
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

                        Item {
                            width: 18; height: 18
                            Text {
                                anchors.centerIn: parent
                                text: "×"; font.pixelSize: Math.round(16 * Theme.fontSizeScale)
                                font.family: Theme.fontFamily
                                color: xHov.containsMouse ? Theme.text : Theme.muted
                                Behavior on color {
                                    enabled: Theme.animationsEnabled
                                    ColorAnimation { duration: 80 }
                                }
                            }
                            HoverHandler { id: xHov }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var nidToDismiss = (model && model.notifId !== undefined) ? model.notifId : notifDel.itemId
                                    NotificationStore.dismissNotif(nidToDismiss)
                                }
                            }
                        }
                    }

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

                    RowLayout {
                        visible: notifDel.itemProgress >= 0
                        width:   parent.width
                        height:  14
                        spacing: 6
                        Item {
                            Layout.fillWidth: true
                            height: 6
                            Layout.alignment: Qt.AlignVCenter
                            Rectangle {
                                anchors.fill: parent; radius: 3
                                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(100, notifDel.itemProgress)) / 100
                                    height: parent.height; radius: parent.radius
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: Theme.accent }
                                        GradientStop { position: 1.0; color: Theme.success }
                                    }
                                    Behavior on width {
                                        enabled: Theme.animationsEnabled
                                        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                    }
                                }
                            }
                        }
                        Text {
                            text:  notifDel.itemProgress + "%"
                            color: Theme.success
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                        }
                    }

                    Flow {
                        width:   parent.width
                        spacing: 8
                        visible: notifDel.itemBtns.length > 0 || notifDel.itemDefId !== ""

                        Rectangle {
                            visible: notifDel.itemDefId !== ""
                            height:  24
                            width:   openLabel.implicitWidth + 18
                            radius:  8
                            scale: openMa.pressed ? 0.94 : 1.0
                            Behavior on scale {
                                enabled: Theme.animationsEnabled
                                NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                            }
                            color: openMa.pressed
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                                : openHov.containsMouse
                                  ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                  : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                ColorAnimation { duration: 100 }
                            }
                            Rectangle { id: openFlash; anchors.fill: parent; radius: 8; color: Theme.accent; opacity: 0 }
                            SequentialAnimation {
                                id: openFlashAnim
                                NumberAnimation { target: openFlash; property: "opacity"; to: 0.35; duration: 60 }
                                NumberAnimation { target: openFlash; property: "opacity"; to: 0; duration: 200 }
                            }
                            Text {
                                id: openLabel; anchors.centerIn: parent
                                text: I18n.t("common.actions.open"); color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                            }
                            HoverHandler { id: openHov }
                            MouseArea {
                                id: openMa
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (Theme.animationsEnabled) openFlashAnim.restart()
                                    NotificationStore.invokeAction(notifDel.itemId, notifDel.itemDefId)
                                }
                            }
                        }

                        Repeater {
                            model: notifDel.itemBtns
                            delegate: Rectangle {
                                height:  24
                                width:   extraLabel.implicitWidth + 18
                                radius:  8
                                scale: extraMa.pressed ? 0.94 : 1.0
                                Behavior on scale {
                                    enabled: Theme.animationsEnabled
                                    NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                                }
                                color: extraMa.pressed
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                                    : extraHov.containsMouse
                                      ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                      : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                                Behavior on color {
                                    enabled: Theme.animationsEnabled
                                    ColorAnimation { duration: 100 }
                                }
                                Rectangle { id: extraFlash; anchors.fill: parent; radius: 8; color: Theme.accent; opacity: 0 }
                                SequentialAnimation {
                                    id: extraFlashAnim
                                    NumberAnimation { target: extraFlash; property: "opacity"; to: 0.35; duration: 60 }
                                    NumberAnimation { target: extraFlash; property: "opacity"; to: 0; duration: 200 }
                                }
                                Text {
                                    id: extraLabel; anchors.centerIn: parent
                                    text:  modelData.text || ""
                                    color: Theme.accent
                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                }
                                HoverHandler { id: extraHov }
                                MouseArea {
                                    id: extraMa
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (Theme.animationsEnabled) extraFlashAnim.restart()
                                        NotificationStore.invokeAction(notifDel.itemId, modelData.identifier)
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
