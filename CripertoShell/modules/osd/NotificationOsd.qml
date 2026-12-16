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

    function _cleanBodyRaw(raw: string): string {
        if (!raw) return "";
        return String(raw).replace(/^(?:\s|<br\s*\/?>)+|(?:\s|<br\s*\/?>)+$/gi, "");
    }

    readonly property ShellScreen currentFocusedScreen: resolveFocusedScreen()
    readonly property bool isLeftSide: SidePanelConfig.position === "izquierda"
    readonly property color accentTextColor: Theme.readableOn(Theme.accent, BarStyleConfig.appletBgColor, 4.5)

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

            readonly property string _scrName: (screenScope.modelData && screenScope.modelData.name) ? screenScope.modelData.name : ""
            readonly property var _scrCfg: BarStyleConfig.effectiveConfigForScreen(_scrName)
            readonly property string _effStyle: GamemodeService.gamemodeActive
                ? "bar"
                : ((_scrCfg && _scrCfg.barStyle) ? _scrCfg.barStyle : BarStyleConfig.effectiveBarStyle)
            readonly property string _effPos: (_scrCfg && _scrCfg.barPosition) ? _scrCfg.barPosition : BarStyleConfig.barPosition
            readonly property int _effHeight: (_scrCfg && _scrCfg.barHeight) ? _scrCfg.barHeight : BarStyleConfig.barHeight
            readonly property bool _effAutoHide: (_scrCfg && _scrCfg.autoHide !== undefined) ? !!_scrCfg.autoHide : BarStyleConfig.autoHide
            readonly property bool _barEnabledOnScreen: _scrName === "" || BarStyleConfig.isEnabledOnScreen(_scrName, Quickshell.screens)
            readonly property bool _isFloatingBar: _effStyle === "floating" || _effStyle === "islands" || _effStyle === "dynamic-island"
            readonly property bool barAtBottom: _effPos === "bottom"
            readonly property bool barAtLeft: _effPos === "left"
            readonly property bool barAtRight: _effPos === "right"
            readonly property bool _barOnHorizontalEdge: _effPos === "top" || _effPos === "bottom"
            readonly property bool barOnOsdEdge: barVisible && (root.isLeftSide ? barAtLeft : barAtRight)

            property int _fsTick: 0
            Connections {
                target: HyprlandEvents
                function onFullscreenChanged() { screenScope._fsTick++; }
            }

            readonly property var screenMonitor: {
                var _t = HyprlandEvents.monitorsVersion + screenScope._fsTick;
                return screenScope.modelData ? HyprlandEvents.getMonitor(screenScope.modelData) : null;
            }

            readonly property bool screenHasFullscreen: {
                var _t = HyprlandEvents.workspacesVersion + HyprlandEvents.monitorsVersion + screenScope._fsTick;
                var mon = screenScope.screenMonitor;
                if (mon && mon.activeWorkspace) {
                    return !!mon.activeWorkspace.hasFullscreen;
                }
                if (screenScope.modelData && root.currentFocusedScreen
                    && screenScope.modelData.name === root.currentFocusedScreen.name) {
                    return !!(Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen);
                }
                return false;
            }

            readonly property bool barVisible: !GamemodeService.gamemodeActive
                && !screenScope.screenHasFullscreen
                && !BarStyleConfig.forceHidden
                && !screenScope._effAutoHide
                && !WallpaperConfig.selectorActive
                && screenScope._barEnabledOnScreen

            readonly property int _barExclusion: {
                if (!barVisible) return 0;
                if (_isFloatingBar) {
                    var m = BarStyleConfig.effectiveFloatingMargin;
                    var g = HyprlandConfig.gapsOut;
                    var extraBottom = Math.round(m * 0.5) + 4;
                    return Math.max(0, _effHeight + (m * 2) + extraBottom - g);
                }
                return _effHeight;
            }

            readonly property real sideMargin: barOnOsdEdge
                ? (_barExclusion + HyprlandConfig.gapsOut)
                : HyprlandConfig.gapsOut

            property real verticalGap: (barVisible && _barOnHorizontalEdge)
                ? (_barExclusion + HyprlandConfig.gapsOut)
                : HyprlandConfig.gapsOut

            Behavior on verticalGap {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && osdWinLoader.active
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 0.25 }
            }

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
                id: osdWinLoader
                active: screenScope.isTargetScreen && (NotificationStore.osdModel.count > 0 || screenScope._osdLinger)

                PanelWindow {
                    id: osdWin
                    screen:                      screenScope.modelData
                    WlrLayershell.namespace:     "notif_osd"
                    WlrLayershell.layer:         WlrLayer.Overlay
                    WlrLayershell.exclusiveZone: -1
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    anchors.top: true; anchors.left: true; anchors.right: true; anchors.bottom: true
                    exclusiveZone: -1
                    exclusionMode: ExclusionMode.Ignore
                    color: "transparent"

                    readonly property bool _reportOsdRect: NotificationStore.osdModel.count > 0
                        && cardList.shiftAsideForPanel

                    Binding {
                        target: SidePanelConfig
                        property: "runtimeOsdX"
                        value: Math.round(cardList.x)
                        when: osdWin._reportOsdRect
                    }
                    Binding {
                        target: SidePanelConfig
                        property: "runtimeOsdY"
                        value: Math.round(cardList.y)
                        when: osdWin._reportOsdRect
                    }
                    Binding {
                        target: SidePanelConfig
                        property: "runtimeOsdW"
                        value: Math.round(cardList.width)
                        when: osdWin._reportOsdRect
                    }
                    Binding {
                        target: SidePanelConfig
                        property: "runtimeOsdH"
                        value: Math.round(cardList.height)
                        when: osdWin._reportOsdRect
                    }

                    ListView {
                        id: cardList
                        readonly property real targetCardWidth: Math.max(
                            240,
                            Math.min(
                                SidePanelConfig.panelWidth - 32,
                                screenScope.modelData
                                    ? (screenScope.modelData.width - screenScope.sideMargin * 2)
                                    : (SidePanelConfig.panelWidth - 32)
                            )
                        )
                        readonly property bool shiftAsideForPanel: SidePanelConfig.runtimePanelOpen
                            && screenScope.modelData
                            && SidePanelConfig.runtimePanelScreen === screenScope.modelData.name
                        readonly property real panelOffset: (screenScope.barOnOsdEdge ? screenScope._barExclusion : 0)
                            + SidePanelConfig.effectiveMargin
                            + SidePanelConfig.panelWidth
                            + HyprlandConfig.gapsOut
                        readonly property real baseX: root.isLeftSide
                            ? screenScope.sideMargin
                            : (parent.width - width - screenScope.sideMargin)
                        readonly property real shiftedX: root.isLeftSide
                            ? panelOffset
                            : (parent.width - width - panelOffset)
                        readonly property real minX: screenScope.sideMargin
                        readonly property real maxX: Math.max(screenScope.sideMargin, parent.width - width - screenScope.sideMargin)
                        readonly property real targetX: Math.max(minX, Math.min(maxX, shiftAsideForPanel ? shiftedX : baseX))

                        readonly property real maxListHeight: Math.max(120, (screenScope.modelData ? screenScope.modelData.height : parent.height) - screenScope.verticalGap * 2)

                        width:       targetCardWidth
                        height:      Math.min(contentHeight, maxListHeight)
                        clip:        contentHeight > maxListHeight
                        spacing:     0
                        model:       NotificationStore.osdModel
                        x:           targetX
                        y:           screenScope.barAtBottom
                            ? (parent.height - height - screenScope.verticalGap)
                            : screenScope.verticalGap
                        interactive: false

                        Behavior on x {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 0.25 }
                        }

                        addDisplaced: Transition {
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

                            readonly property real slideDist: cardList.width + screenScope.sideMargin + 24
                            readonly property int modelIndex: index
                            property int _lastValidIndex: modelIndex >= 0 ? modelIndex : 0
                            readonly property int effectiveIndex: modelIndex >= 0 ? modelIndex : _lastValidIndex
                            property real animatedGap: (effectiveIndex > 0) ? NotifOsdConfig.pillSpacing : 0
                            property real collapseFactor: 1.0
                            property real entryOffsetX:   root.isLeftSide ? -slideDist : slideDist
                            property real exitOffsetX:    0
                            property bool wasSwiped:      false

                            onModelIndexChanged: if (modelIndex >= 0) _lastValidIndex = modelIndex

                            Behavior on animatedGap {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                            }

                            opacity: 0
                            width:   cardList.width
                            height:  (card.height + animatedGap) * collapseFactor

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
                                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive && !del.wasSwiped) ? 200 : 0
                                        easing.type: Easing.InCubic
                                    }
                                    NumberAnimation {
                                        target: del
                                        property: "collapseFactor"
                                        from: 1; to: 0
                                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? (del.wasSwiped ? 150 : 220) : 0
                                        easing.type: del.wasSwiped ? Easing.OutCubic : Easing.InCubic
                                    }
                                    NumberAnimation {
                                        target: del
                                        property: "exitOffsetX"
                                        from: 0
                                        to: del.wasSwiped ? 0 : (root.isLeftSide ? -del.slideDist : del.slideDist)
                                        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive && !del.wasSwiped) ? 220 : 0
                                        easing.type: Easing.InCubic
                                    }
                                }
                            }

                            Rectangle {
                                id: card

                                property real dragX: 0

                                y:      del.animatedGap * del.collapseFactor
                                width:  del.width
                                height: cardContent.implicitHeight + 16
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
                                    SpringAnimation { spring: 7.0; damping: 0.80; mass: 1.0; epsilon: 0.25 }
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
                                    onFinished: {
                                        del.wasSwiped = true
                                        NotificationStore.removeFromOsd(del.nid, false)
                                    }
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
                                        left:        parent.left
                                        leftMargin:  10
                                        right:       parent.right
                                        rightMargin: 10
                                        top:         parent.top
                                        topMargin:   8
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
                                            color: Theme.text
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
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
                                                color: del.urgency === 2 ? root.accentTextColor : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeCaption; bold: true }
                                            }
                                        }

                                        Rectangle {
                                            width: 20; height: 20; radius: 10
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
                                                font { family: Theme.fontFamily; pixelSize: Math.round(15 * Theme.fontSizeScale) }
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
                                        text: root._cleanBodyRaw(del.bodyRaw)
                                        textFormat: Text.StyledText
                                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.72)
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                        wrapMode: Text.WordWrap
                                        visible: text !== ""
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
                                        spacing: 8
                                        visible: del.actionButtons.length > 0 || del.defaultIdentifier !== ""

                                        NotificationActionButton {
                                            visible: del.defaultIdentifier !== ""
                                            text: I18n.t("common.actions.open", "Abrir")
                                            textColor: root.accentTextColor
                                            onClicked: NotificationStore.invokeAction(del.nid, del.defaultIdentifier)
                                        }

                                        Repeater {
                                            model: del.actionButtons
                                            delegate: NotificationActionButton {
                                                required property var modelData
                                                text: modelData.text || ""
                                                textColor: root.accentTextColor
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
