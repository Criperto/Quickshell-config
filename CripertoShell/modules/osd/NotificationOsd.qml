// NotificationOsd.qml — OSD lateral estilo KDE alineado con SidePanel y Hyprland
//
// Características:
//   • Posicionado a izquierda o derecha según SidePanelConfig.position
//   • Ancho acoplado al de las tarjetas de notificación del SidePanel (panelWidth - 32)
//   • Márgenes y radio sincronizados con HyprlandConfig (gapsOut, rounding) y barra (MediaPlayer)
//   • Tarjetas siempre completas (sin píldora colapsada)
//   • Deslizable solo hacia el borde de pantalla correspondiente, sin reducir width
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Scope {
    id: root

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen();
    }

    readonly property ShellScreen currentFocusedScreen: resolveFocusedScreen()
    readonly property bool isLeftSide: SidePanelConfig.position === "izquierda"
    readonly property bool barAtBottom: BarStyleConfig.barAtBottom
    readonly property bool barVisible: !(Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen)
    readonly property real sideMargin: HyprlandConfig.gapsOut
    readonly property real verticalGap: (barVisible && !BarStyleConfig.autoHide)
        ? (BarStyleConfig.effectiveExclusionZone + HyprlandConfig.gapsOut)
        : HyprlandConfig.gapsOut

    property int draggingNid: -1

    Connections {
        target: NotificationStore
        function onOsdItemRemoved(nid) {
            if (root.draggingNid === nid) {
                root.draggingNid = -1
            }
        }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: screenScope
            required property ShellScreen modelData

            readonly property bool isTargetScreen: {
                if (!screenScope.modelData) return false;
                var mode = NotifOsdConfig.monitorMode;
                if (mode === "all") return true;
                if (mode === "primary") {
                    var scrs = Quickshell.screens;
                    return (scrs && scrs.length > 0 && scrs[0].name === screenScope.modelData.name);
                }
                var foc = root.currentFocusedScreen;
                return foc ? (foc.name === screenScope.modelData.name) : true;
            }

            property bool _osdLinger: false
            Timer {
                id: osdLingerTimer
                interval: 400
                repeat: false
                onTriggered: screenScope._osdLinger = false
            }
            Connections {
                target: NotificationStore.osdModel
                function onCountChanged() {
                    if (NotificationStore.osdModel.count > 0) {
                        osdLingerTimer.stop()
                        screenScope._osdLinger = true
                    } else {
                        osdLingerTimer.restart()
                    }
                }
            }

            LazyLoader {
                active: screenScope.isTargetScreen && (NotificationStore.osdModel.count > 0 || screenScope._osdLinger)

                PanelWindow {
                    screen:                      screenScope.modelData
                    WlrLayershell.namespace:     "notif_osd"
                    WlrLayershell.layer:         WlrLayer.Overlay
                    WlrLayershell.exclusiveZone: -1
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    anchors.top: true; anchors.left: true; anchors.right: true; anchors.bottom: true
                    exclusiveZone: -1
                    exclusionMode: ExclusionMode.Ignore
                    color: "transparent"

                    ListView {
                        id: cardList
                        readonly property real targetCardWidth: Math.max(
                            240,
                            Math.min(
                                SidePanelConfig.panelWidth - 32,
                                screenScope.modelData
                                    ? (screenScope.modelData.width - root.sideMargin * 2)
                                    : (SidePanelConfig.panelWidth - 32)
                            )
                        )
                        width:       targetCardWidth
                        height:      contentHeight
                        clip:        false
                        spacing:     NotifOsdConfig.pillSpacing
                        model:       NotificationStore.osdModel
                        x:           root.isLeftSide ? root.sideMargin : (parent.width - width - root.sideMargin)
                        y:           root.barAtBottom
                            ? (parent.height - contentHeight - root.verticalGap)
                            : root.verticalGap
                        interactive: false

                        addDisplaced: Transition {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { property: "y"; duration: 150; easing.type: Easing.OutCubic }
                        }
                        removeDisplaced: Transition {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { property: "y"; duration: 150; easing.type: Easing.OutCubic }
                        }

                        delegate: Item {
                            id: del

                            property int    nid:               (model && model.notifId !== undefined) ? model.notifId : -1
                            property string appName:           (model && model.appName) || ""
                            property string appIcon:           (model && model.appIcon) || ""
                            property string summary:           (model && model.summary) || ""
                            property string bodyRaw:           (model && model.bodyRaw) || ""
                            property string bodyPlain:         (model && model.bodyPlain) || ""
                            property int    urgency:           (model && model.urgency !== undefined) ? model.urgency : 1
                            property string imgSrc:            (model && model.imgSrc) || ""
                            property int    progressValue:     (model && model.progressValue !== undefined) ? model.progressValue : -1
                            property string defaultIdentifier: (model && model.defaultIdentifier) || ""
                            property var    actionButtons: {
                                if (!model) return [];
                                try { return JSON.parse(model.actionButtons || "[]") } catch(e) { return [] }
                            }

                            onNidChanged: {
                                if (typeof card !== "undefined" && !dismissSwipeAnim.running) {
                                    card.dragX = 0
                                }
                            }

                            readonly property real slideDist: cardList.width + root.sideMargin + 24
                            property real collapseFactor: 1.0
                            property real entryOffsetX:   root.isLeftSide ? -slideDist : slideDist
                            property real exitOffsetX:    0

                            opacity: 0
                            width:   cardList.width
                            height:  card.height * collapseFactor

                            Component.onCompleted: addAnim.start()
                            ListView.onAdd: if (!addAnim.running && opacity < 1) addAnim.start()

                            SequentialAnimation {
                                id: addAnim
                                ParallelAnimation {
                                    NumberAnimation {
                                        target: del
                                        property: "opacity"
                                        from: 0; to: 1
                                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 240 : 0
                                        easing.type: Easing.OutCubic
                                    }
                                    NumberAnimation {
                                        target: del
                                        property: "entryOffsetX"
                                        from: root.isLeftSide ? -del.slideDist : del.slideDist
                                        to: 0
                                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 300 : 0
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }

                            ListView.delayRemove: removeAnim.running
                            ListView.onRemove: removeAnim.start()

                            SequentialAnimation {
                                id: removeAnim
                                ParallelAnimation {
                                    NumberAnimation {
                                        target: del
                                        property: "opacity"
                                        from: del.opacity; to: 0
                                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 0
                                        easing.type: Easing.InCubic
                                    }
                                    NumberAnimation {
                                        target: del
                                        property: "collapseFactor"
                                        from: 1; to: 0
                                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 240 : 0
                                        easing.type: Easing.InCubic
                                    }
                                    NumberAnimation {
                                        target: del
                                        property: "exitOffsetX"
                                        from: 0
                                        to: root.isLeftSide ? -del.slideDist : del.slideDist
                                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 240 : 0
                                        easing.type: Easing.InCubic
                                    }
                                }
                            }

                            Rectangle {
                                id: card

                                property real dragX: 0

                                width:  del.width
                                height: cardContent.implicitHeight + 20
                                radius: HyprlandConfig.rounding
                                clip:   true
                                opacity: Math.max(0, 1 - (Math.abs(dragX) / Math.max(1, width * 0.95)))

                                transform: Translate {
                                    x: del.entryOffsetX + del.exitOffsetX + card.dragX
                                }

                                Behavior on dragX {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                             && (typeof dragHandler !== "undefined" && !dragHandler.active)
                                             && !dismissSwipeAnim.running
                                    SpringAnimation { spring: 8.5; damping: 0.88; mass: 0.45; epsilon: 0.25 }
                                }

                                color: Qt.rgba(
                                    BarStyleConfig.appletBgColor.r,
                                    BarStyleConfig.appletBgColor.g,
                                    BarStyleConfig.appletBgColor.b,
                                    Math.min(1.0, BarStyleConfig.effectiveAppletOpacity + 0.10))

                                border.color: del.urgency === 2
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.7)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                                border.width: 1

                                HoverHandler {
                                    id: cardHov
                                    onHoveredChanged: {
                                        if (hovered) {
                                            NotificationStore.freezeOsdTimer(del.nid)
                                        } else if (!dragHandler.active) {
                                            NotificationStore.unfreezeOsdTimerIfExpiring(del.nid, 3000)
                                        }
                                    }
                                }

                                DragHandler {
                                    id: dragHandler
                                    target: null
                                    xAxis.enabled: true
                                    yAxis.enabled: false

                                    onTranslationChanged: {
                                        var maxDrag = del.slideDist
                                        var tx = root.isLeftSide
                                            ? Math.min(0, Math.max(-maxDrag, translation.x))
                                            : Math.max(0, Math.min(maxDrag, translation.x))
                                        card.dragX = tx
                                    }

                                    onActiveChanged: {
                                        if (active) {
                                            root.draggingNid = del.nid
                                            NotificationStore.freezeOsdTimer(del.nid)
                                        } else {
                                            root.draggingNid = -1
                                            if (Math.abs(card.dragX) > card.width * 0.25) {
                                                var dir = root.isLeftSide ? -1 : 1
                                                dismissSwipeAnim.to = dir * del.slideDist
                                                dismissSwipeAnim.restart()
                                            } else {
                                                card.dragX = 0
                                                if (!cardHov.hovered) {
                                                    NotificationStore.unfreezeOsdTimerIfExpiring(del.nid)
                                                }
                                            }
                                        }
                                    }
                                }

                                NumberAnimation {
                                    id: dismissSwipeAnim
                                    target: card
                                    property: "dragX"
                                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 200 : 0
                                    easing.type: Easing.OutCubic
                                    onFinished: NotificationStore.removeFromOsd(del.nid, false)
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: del.defaultIdentifier !== ""
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        if (Math.abs(card.dragX) > 5) return
                                        if (del.defaultIdentifier !== "") {
                                            NotificationStore.invokeAction(del.nid, del.defaultIdentifier)
                                        }
                                    }
                                }

                                Column {
                                    id: cardContent
                                    anchors {
                                        left:    parent.left
                                        right:   parent.right
                                        top:     parent.top
                                        margins: 10
                                    }
                                    spacing: 6

                                    // Cabecera: [ícono] [appName] [urgencia] [×]
                                    RowLayout {
                                        width: parent.width
                                        spacing: 6

                                        NotificationIconBadge {
                                            imgSrc: del.imgSrc
                                            appIcon: del.appIcon
                                            iconSize: 22
                                            badgedBoxSize: 30
                                            badgeSize: 16
                                            badgeRadius: 4
                                            imageFillMode: Image.PreserveAspectFit
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text:  del.appName
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            visible: del.urgency === 2 || del.urgency === 0
                                            width:   urgBadge.implicitWidth + 12
                                            height:  18
                                            radius:  6
                                            color: del.urgency === 2
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                                : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.15)
                                            border.color: del.urgency === 2
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.50)
                                                : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.30)
                                            border.width: 1

                                            Text {
                                                id: urgBadge
                                                anchors.centerIn: parent
                                                text: del.urgency === 2 ? I18n.t("applets.notifications.urgent") : I18n.t("osd.urgency_low")
                                                color: del.urgency === 2 ? Theme.accent : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeCaption; bold: true }
                                            }
                                        }

                                        Rectangle {
                                            width: 22; height: 22; radius: 11
                                            Layout.alignment: Qt.AlignVCenter
                                            color: closeHov.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10) : "transparent"
                                            Behavior on color {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                ColorAnimation { duration: 80 }
                                            }
                                            Text {
                                                anchors.centerIn: parent
                                                text: "×"
                                                color: closeHov.containsMouse ? Theme.text : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: Math.round(16 * Theme.fontSizeScale) }
                                                Behavior on color {
                                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    ColorAnimation { duration: 80 }
                                                }
                                            }
                                            HoverHandler { id: closeHov }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: NotificationStore.removeFromOsd(del.nid, false)
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 1
                                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                    }

                                    Text {
                                        width: parent.width
                                        text: del.summary
                                        color: Theme.text
                                        wrapMode: Text.WordWrap
                                        visible: del.summary !== ""
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                    }

                                    Text {
                                        width: parent.width
                                        text: del.bodyRaw
                                        textFormat: Text.StyledText
                                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.82)
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                        wrapMode: Text.WordWrap
                                        visible: del.bodyRaw !== ""
                                        lineHeight: 1.35
                                        onLinkActivated: Qt.openUrlExternally(link)
                                    }

                                    NotificationProgressBar {
                                        visible: del.progressValue >= 0
                                        width: parent.width
                                        rowHeight: 14
                                        barHeight: 6
                                        barRadius: 3
                                        labelPixelSize: Theme.fontSizeSmall
                                        progressValue: del.progressValue
                                    }

                                    Flow {
                                        width: parent.width
                                        spacing: 6
                                        visible: del.actionButtons.length > 0 || del.defaultIdentifier !== ""

                                        NotificationActionButton {
                                            visible: del.defaultIdentifier !== ""
                                            text: I18n.t("common.actions.open", "Abrir")
                                            buttonHeight: 26
                                            horizontalPadding: 18
                                            fontPixelSize: Theme.fontSizeBodySecondary
                                            onClicked: NotificationStore.invokeAction(del.nid, del.defaultIdentifier)
                                        }

                                        Repeater {
                                            model: del.actionButtons
                                            delegate: NotificationActionButton {
                                                required property var modelData
                                                text: modelData.text || ""
                                                buttonHeight: 26
                                                horizontalPadding: 18
                                                fontPixelSize: Theme.fontSizeBodySecondary
                                                onClicked: NotificationStore.invokeAction(del.nid, modelData.identifier || "")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    mask: Region { item: cardList }
                }
            }
        }
    }
}
