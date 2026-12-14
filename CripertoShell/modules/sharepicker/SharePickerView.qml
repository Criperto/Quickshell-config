// SharePickerView.qml — Vista del selector de pantalla/ventana/workspace/área
// embebida dentro del stage de OverviewApplet (o standalone fallback).

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import CripertoShell 1.0

Item {
    id: root

    property ShellScreen targetScreen: null
    property real maxWidth: 980
    property real maxHeight: 620
    property int tileRadius: 12
    property bool windowVisible: true

    readonly property real _headerSpacings: headerRow.spacing * 2
    readonly property real _tabsWidth: Math.min(maxWidth, Math.min(440, Math.max(160, maxWidth - titleRow.implicitWidth - _headerSpacings - 8)))
    readonly property real _minWidth: Math.min(maxWidth, Math.max(320, Math.ceil(titleRow.implicitWidth + _tabsWidth + _headerSpacings + 8)))
    readonly property real _desiredWidth: {
        var tab = SharePickerState.activeTab
        if (tab === "screens") {
            var cnt = (SharePickerState.outputs || []).length
            if (cnt <= 1) return Math.max(_minWidth, 660)
            if (cnt === 2) return Math.max(_minWidth, 760)
            return Math.max(_minWidth, 940)
        }
        if (tab === "windows") return Math.max(_minWidth, 940)
        if (tab === "workspaces") return Math.max(_minWidth, wsPickerGrid.implicitWidth + wsVbar.reservedSpace)
        return _minWidth
    }
    readonly property real _targetWidth: Math.min(maxWidth, Math.max(_minWidth, _desiredWidth))

    // Altura dinámica acotada entre mínimos y máximos del viewport disponible
    readonly property real _headerFooterHeight: headerRow.implicitHeight + (searchRow.visible ? (searchRow.implicitHeight + 10) : 0) + footerRow.implicitHeight + 24
    readonly property real _minBodyHeight: 200
    readonly property real _maxBodyHeight: Math.max(_minBodyHeight, maxHeight - _headerFooterHeight)
    readonly property real _bodyDesiredHeight: {
        var tab = SharePickerState.activeTab
        if (tab === "screens") return Math.max(_minBodyHeight, Math.min(_maxBodyHeight, Math.min(400, screensFlow.implicitHeight + 8)))
        if (tab === "windows") return Math.max(240, Math.min(_maxBodyHeight, Math.min(500, windowsFlow.implicitHeight + 8)))
        if (tab === "workspaces") return Math.max(_minBodyHeight, Math.min(_maxBodyHeight, wsPickerGrid.implicitHeight))
        return Math.max(_minBodyHeight, Math.min(_maxBodyHeight, 220))
    }
    readonly property real _targetHeight: Math.min(maxHeight, Math.max(300, _headerFooterHeight + _bodyDesiredHeight))

    implicitWidth: _targetWidth
    implicitHeight: _targetHeight

    property string _rawFilter: ""
    property string _debouncedFilter: ""

    onWindowVisibleChanged: {
        if (!windowVisible) OverviewState.hideTooltip()
    }

    Connections {
        target: SharePickerState
        function onActiveChanged() {
            if (SharePickerState.active) {
                root._rawFilter = ""
                root._debouncedFilter = ""
                if (windowSearchField && windowSearchField.text !== "") {
                    windowSearchField.text = ""
                }
            }
        }
    }

    Timer {
        id: searchDebounce
        interval: 80
        repeat: false
        onTriggered: {
            if (root._debouncedFilter !== root._rawFilter) {
                root._debouncedFilter = root._rawFilter
            }
        }
    }

    // Mapa O(1) de Quickshell.screens por nombre
    readonly property var screenByName: {
        var map = ({})
        var list = (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens : []
        for (var i = 0; i < list.length; i++) {
            var s = list[i]
            if (s && s.name) map[s.name] = s
        }
        return map
    }

    // Mapa O(1) de Hyprland.toplevels por dirección normalizada
    readonly property var toplevelByAddr: {
        var _ver = HyprlandEvents.windowStructureChanged
        var map = ({})
        var list = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        for (var i = 0; i < list.length; i++) {
            var t = list[i]
            if (!t || !t.address) continue
            var a = OverviewState.normalizeAddr(String(t.address).toLowerCase())
            if (a) map[a] = t
        }
        return map
    }

    // Mapa O(1) de workspaces reportados por XDPH (para resolver workspace-id / kind exacto)
    readonly property var xdphWsById: {
        var map = ({})
        var list = SharePickerState.workspaces || []
        for (var i = 0; i < list.length; i++) {
            var ws = list[i]
            if (!ws) continue
            if (ws.id !== undefined) map[String(ws.id)] = ws
            if (ws.name !== undefined) map[String(ws.name)] = ws
        }
        return map
    }

    // Lista pre-filtrada de ventanas
    readonly property var filteredWindows: {
        var wins = SharePickerState.windows || []
        var q = root._debouncedFilter.trim()
        if (q === "") return wins
        var out = []
        for (var i = 0; i < wins.length; i++) {
            var w = wins[i]
            if (OverviewState.matchTokens(w.searchHay, q)) {
                out.push(w)
            }
        }
        return out
    }

    function _switchTab(tab) {
        if (SharePickerState.activeTab !== tab) {
            SharePickerState.activeTab = tab
            OverviewState.hideTooltip()
        }
    }

    readonly property var _tabOrder: ["screens", "windows", "workspaces", "region"]

    function _stepTab(delta) {
        var idx = _tabOrder.indexOf(SharePickerState.activeTab)
        if (idx < 0) idx = 0
        var next = (idx + delta + _tabOrder.length) % _tabOrder.length
        _switchTab(_tabOrder[next])
    }

    function _selectWorkspaceById(wsId) {
        var key = String(wsId)
        var entry = root.xdphWsById[key]
        if (entry) {
            SharePickerState.selectItem(entry.kind || "workspace-id", String(entry.id || key))
        } else {
            SharePickerState.selectItem("workspace-id", key)
        }
    }

    Keys.onPressed: (event) => {
        var searchFocused = windowSearchField && windowSearchField.inputActiveFocus
        if (event.key === Qt.Key_1 && !searchFocused) {
            _switchTab("screens"); event.accepted = true
        } else if (event.key === Qt.Key_2 && !searchFocused) {
            _switchTab("windows"); event.accepted = true
        } else if (event.key === Qt.Key_3 && !searchFocused) {
            _switchTab("workspaces"); event.accepted = true
        } else if (event.key === Qt.Key_4 && !searchFocused) {
            _switchTab("region"); event.accepted = true
        } else if (event.key === Qt.Key_Left && !searchFocused) {
            _stepTab(-1); event.accepted = true
        } else if (event.key === Qt.Key_Right && !searchFocused) {
            _stepTab(1); event.accepted = true
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && SharePickerState.activeTab === "region") {
            SharePickerState.selectRegion(); event.accepted = true
        }
    }

    ColumnLayout {
        id: outerCol
        anchors.fill: parent
        spacing: 12

        // Header: icono + título + SettingsSegmentedPicker (enum de settings)
        RowLayout {
            id: headerRow
            Layout.fillWidth: true
            spacing: 14

            RowLayout {
                id: titleRow
                spacing: 8

                Rectangle {
                    width: 28
                    height: 28
                    radius: Math.min(8, root.tileRadius)
                    color: Theme.tint(Theme.accent, 0.18)
                    border.width: 1
                    border.color: Theme.tint(Theme.accent, 0.35)

                    QsIcon {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: Theme.iconsPath + "cast.svg"
                        color: Theme.accent
                    }
                }

                Text {
                    text: I18n.t("overview.share_picker_title", "Share screen")
                    color: Theme.text
                    font {
                        family: Theme.fontFamilyDisplay
                        pixelSize: Theme.fontSizeTitleLarge
                        bold: true
                    }
                }
            }

            Item { Layout.fillWidth: true }

            SettingsSegmentedPicker {
                id: tabSegmented
                Layout.fillWidth: false
                Layout.preferredWidth: root._tabsWidth
                Layout.maximumWidth: root._tabsWidth
                barHeight: 34
                barRadius: Math.max(6, Math.min(12, root.tileRadius))
                indicatorRadius: Math.max(4, barRadius - 2)
                labelPixelSize: Theme.fontSizeBodySecondary
                options: [
                    { value: "screens",    label: I18n.t("overview.share_picker_tab_screens", "Screens") },
                    { value: "windows",    label: I18n.t("overview.share_picker_tab_windows", "Windows") },
                    { value: "workspaces", label: I18n.t("overview.share_picker_tab_workspaces", "Workspaces") },
                    { value: "region",     label: I18n.t("overview.share_picker_tab_region", "Area") }
                ]
                currentValue: SharePickerState.activeTab
                onSelected: val => root._switchTab(val)
            }
        }

        // Filtro rápido solo en la pestaña Ventanas (con fade de opacidad)
        Item {
            id: searchRow
            Layout.fillWidth: true
            implicitHeight: 38
            readonly property bool _wantVisible: SharePickerState.activeTab === "windows" && (SharePickerState.windows || []).length > 0
            opacity: _wantVisible ? 1.0 : 0.0
            visible: _wantVisible || opacity > 0.01

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            QsSearchField {
                id: windowSearchField
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(420, parent.width)
                height: 38
                placeholderText: I18n.t("overview.share_picker_search_windows", "Filter windows...")
                onTextEdited: {
                    root._rawFilter = text
                    searchDebounce.restart()
                }
                onCleared: {
                    root._rawFilter = ""
                    root._debouncedFilter = ""
                    searchDebounce.stop()
                }
            }
        }

        // Cuerpo principal según pestaña activa (cada vista con fade de opacidad)
        Item {
            id: bodyArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            // 1) PANTALLAS
            Flickable {
                id: screensScroll
                anchors.fill: parent
                opacity: SharePickerState.activeTab === "screens" ? 1.0 : 0.0
                visible: opacity > 0.01
                contentWidth: Math.max(0, width - screensVbar.reservedSpace)
                contentHeight: screensFlow.implicitHeight
                clip: true
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                ScreencopyScheduler {
                    id: screenCaptureScheduler
                    repeater: screensRepeater
                    active: root.windowVisible && SharePickerState.active && SharePickerState.activeTab === "screens" && screensRepeater.count > 0
                    perWindowIntervalMs: 250
                    minTickIntervalMs: 60
                }

                Flow {
                    id: screensFlow
                    width: screensScroll.contentWidth
                    spacing: 12

                    readonly property int itemCount: (SharePickerState.outputs || []).length
                    readonly property int cols: itemCount <= 1 ? 1 : Math.max(1, Math.min(3, Math.floor((width + spacing) / 240)))
                    readonly property real cardWidth: itemCount <= 1
                        ? Math.min(360, Math.max(220, width - 32))
                        : Math.max(200, Math.floor((width - spacing * (cols - 1)) / cols))
                    leftPadding: itemCount === 1 ? Math.max(0, Math.floor((width - cardWidth) / 2)) : 0

                    Repeater {
                        id: screensRepeater
                        model: SharePickerState.outputs || []

                        delegate: Rectangle {
                            id: screenCard
                            required property var modelData

                            readonly property var shellScreen: root.screenByName[modelData.name] || null
                            readonly property var hyprMon: HyprlandEvents.getMonitor(modelData.name)
                            readonly property int refreshHz: (hyprMon && hyprMon.refreshRate) ? Math.round(hyprMon.refreshRate) : 0
                            readonly property bool hovered: screenMa.containsMouse

                            // Contrato ScreencopyScheduler
                            property double lastCaptureMs: 0
                            readonly property bool canRefresh: SharePickerState.activeTab === "screens" && root.windowVisible && SharePickerState.active && screenPreview.captureSource !== null && screenPreview.hasContent
                            readonly property bool isPriorityThumb: hovered
                            function refreshThumb() {
                                if (screenPreview.captureSource && screenPreview.hasContent && !screenPreview.live) {
                                    screenPreview.captureFrame()
                                }
                            }

                            readonly property real cardAspect: (modelData.width > 0 && modelData.height > 0)
                                ? Math.max(0.42, Math.min(0.85, modelData.height / modelData.width))
                                : 0.56

                            width: screensFlow.cardWidth
                            height: Math.round(width * cardAspect) + 46
                            radius: root.tileRadius
                            color: hovered ? Theme.tint(Theme.accent, 0.14) : Theme.tint(Theme.surface, 0.55)
                            border.width: hovered ? 2 : 1
                            border.color: hovered ? Theme.accent : Theme.borderDefault

                            Behavior on border.color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: Theme.animFast }
                            }
                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: Theme.animFast }
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 8

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Math.max(4, root.tileRadius - 4)
                                    color: Theme.tint(Theme.color8, 0.25)
                                    clip: true

                                    readonly property real _dpr: (Window.window && Window.window.Screen && Window.window.Screen.devicePixelRatio > 0)
                                        ? Window.window.Screen.devicePixelRatio : 1.0

                                    ScreencopyView {
                                        id: screenPreview
                                        anchors.fill: parent
                                        live: false
                                        paintCursor: false
                                        smooth: true
                                        constraintSize: Qt.size(
                                            Math.max(1, Math.round(parent.width * parent._dpr)),
                                            Math.max(1, Math.round(parent.height * parent._dpr))
                                        )
                                        captureSource: (SharePickerState.activeTab === "screens" && root.windowVisible && SharePickerState.active && screenCard.shellScreen)
                                            ? screenCard.shellScreen : null

                                        onCaptureSourceChanged: screenCard.lastCaptureMs = (captureSource !== null) ? Date.now() : 0
                                        onHasContentChanged: if (hasContent) screenCard.lastCaptureMs = Date.now()
                                    }

                                    QsIcon {
                                        anchors.centerIn: parent
                                        width: 32
                                        height: 32
                                        source: Theme.iconsPath + "monitor.svg"
                                        color: Theme.muted
                                        visible: !screenPreview.hasContent
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    QsIcon {
                                        width: 14
                                        height: 14
                                        source: Theme.iconsPath + "monitor.svg"
                                        color: screenCard.hovered ? Theme.accent : Theme.muted
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: screenCard.modelData.name
                                        color: Theme.text
                                        elide: Text.ElideRight
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBody
                                            bold: true
                                        }
                                    }

                                    Text {
                                        text: screenCard.modelData.width + "×" + screenCard.modelData.height
                                            + (screenCard.refreshHz > 0 ? (" · " + screenCard.refreshHz + " Hz") : "")
                                        color: Theme.muted
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeSmall
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: screenMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: SharePickerState.selectItem("screen", screenCard.modelData.name)
                            }
                        }
                    }
                }

                ScrollBar.vertical: CustomScrollBar {
                    id: screensVbar
                    thickness: 6
                }

                Text {
                    anchors.centerIn: parent
                    visible: screensRepeater.count === 0
                    text: I18n.t("overview.share_picker_empty_screens", "No monitors detected")
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
                }
            }

            // 2) VENTANAS
            Flickable {
                id: windowsScroll
                anchors.fill: parent
                opacity: SharePickerState.activeTab === "windows" ? 1.0 : 0.0
                visible: opacity > 0.01
                contentWidth: Math.max(0, width - windowsVbar.reservedSpace)
                contentHeight: windowsFlow.implicitHeight
                clip: true
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                ScreencopyScheduler {
                    id: windowCaptureScheduler
                    repeater: windowsRepeater
                    active: root.windowVisible && SharePickerState.active && SharePickerState.activeTab === "windows" && windowsRepeater.count > 0
                    perWindowIntervalMs: 200
                    minTickIntervalMs: 50
                }

                Flow {
                    id: windowsFlow
                    width: windowsScroll.contentWidth
                    spacing: 10

                    readonly property int cols: Math.max(2, Math.min(4, Math.floor((width + spacing) / 190)))
                    readonly property real cardWidth: Math.max(150, Math.floor((width - spacing * (cols - 1)) / cols))

                    Repeater {
                        id: windowsRepeater
                        model: root.filteredWindows

                        delegate: Rectangle {
                            id: winCard
                            required property var modelData

                            readonly property var toplevel: modelData.address ? (root.toplevelByAddr[modelData.address] || null) : null
                            readonly property var freshInfo: modelData.address ? (OverviewState.clientsByAddr[modelData.address] || null) : null
                            readonly property int wsId: (freshInfo && freshInfo.workspace && freshInfo.workspace.id !== undefined)
                                ? freshInfo.workspace.id : -1
                            readonly property bool hovered: winMa.containsMouse

                            // Contrato ScreencopyScheduler
                            property double lastCaptureMs: 0
                            readonly property bool canRefresh: SharePickerState.activeTab === "windows" && root.windowVisible && SharePickerState.active && winPreview.captureSource !== null && winPreview.hasContent
                            readonly property bool isPriorityThumb: hovered
                            function refreshThumb() {
                                if (winPreview.captureSource && winPreview.hasContent && !winPreview.live) {
                                    winPreview.captureFrame()
                                }
                            }

                            width: windowsFlow.cardWidth
                            height: Math.round(width * 0.60) + 46
                            radius: root.tileRadius
                            color: hovered ? Theme.tint(Theme.accent, 0.14) : Theme.tint(Theme.surface, 0.55)
                            border.width: hovered ? 2 : 1
                            border.color: hovered ? Theme.accent : Theme.borderDefault

                            Behavior on border.color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: Theme.animFast }
                            }
                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: Theme.animFast }
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 7
                                spacing: 7

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Math.max(4, root.tileRadius - 4)
                                    color: Theme.tint(Theme.color8, 0.30)
                                    clip: true

                                    readonly property real _dpr: (Window.window && Window.window.Screen && Window.window.Screen.devicePixelRatio > 0)
                                        ? Window.window.Screen.devicePixelRatio : 1.0

                                    ScreencopyView {
                                        id: winPreview
                                        anchors.fill: parent
                                        live: false
                                        paintCursor: false
                                        smooth: true
                                        constraintSize: Qt.size(
                                            Math.max(1, Math.round(parent.width * parent._dpr)),
                                            Math.max(1, Math.round(parent.height * parent._dpr))
                                        )
                                        captureSource: (SharePickerState.activeTab === "windows" && root.windowVisible && SharePickerState.active && winCard.toplevel && winCard.toplevel.wayland)
                                            ? winCard.toplevel.wayland : null

                                        onCaptureSourceChanged: winCard.lastCaptureMs = (captureSource !== null) ? Date.now() : 0
                                        onHasContentChanged: if (hasContent) winCard.lastCaptureMs = Date.now()
                                    }

                                    AppIcon {
                                        id: winCenterIcon
                                        anchors.centerIn: parent
                                        width: Math.max(24, Math.min(48, Math.round(parent.height * 0.48)))
                                        height: width
                                        renderScale: 1.0
                                        appClass: winCard.modelData.windowClass
                                        visible: windowsScroll.visible && !winPreview.hasContent
                                    }

                                    Rectangle {
                                        visible: winCard.wsId >= 0
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.margins: 5
                                        width: Math.max(20, wsBadgeText.implicitWidth + 10)
                                        height: 18
                                        radius: 6
                                        color: Theme.tint(Theme.surface, 0.85)
                                        border.width: 1
                                        border.color: Theme.borderDefault

                                        Text {
                                            id: wsBadgeText
                                            anchors.centerIn: parent
                                            text: BarStyleConfig.formatWorkspaceLabel(winCard.wsId)
                                            color: Theme.text
                                            font {
                                                family: Theme.fontFamilyDisplay
                                                pixelSize: Theme.fontSizeSmall
                                                bold: true
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    AppIcon {
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                        width: 16
                                        height: 16
                                        renderScale: 1.0
                                        appClass: winCard.modelData.windowClass
                                        visible: windowsScroll.visible
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0

                                        Text {
                                            Layout.fillWidth: true
                                            text: winCard.modelData.title || winCard.modelData.windowClass
                                            color: Theme.text
                                            elide: Text.ElideRight
                                            font {
                                                family: Theme.fontFamily
                                                pixelSize: Theme.fontSizeBodySecondary
                                                bold: true
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: winCard.modelData.windowClass
                                            color: Theme.muted
                                            elide: Text.ElideRight
                                            visible: text !== ""
                                            font {
                                                family: Theme.fontFamily
                                                pixelSize: Theme.fontSizeCaption
                                            }
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: winMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: {
                                    var tip = winCard.modelData.title || winCard.modelData.windowClass
                                    if (tip && winCard.Window.window) {
                                        var pt = winCard.mapToItem(winCard.Window.window.contentItem, winCard.width / 2, 0)
                                        OverviewState.showTooltip(tip, pt.x, pt.y)
                                    }
                                }
                                onPositionChanged: {
                                    if (OverviewState.tooltipVisible && winCard.Window.window) {
                                        var pt = winCard.mapToItem(winCard.Window.window.contentItem, winCard.width / 2, 0)
                                        OverviewState.updateTooltipPos(pt.x, pt.y)
                                    }
                                }
                                onExited: OverviewState.hideTooltip()
                                onClicked: {
                                    OverviewState.hideTooltip()
                                    SharePickerState.selectItem("window", winCard.modelData.handle)
                                }
                            }
                        }
                    }
                }

                ScrollBar.vertical: CustomScrollBar {
                    id: windowsVbar
                    thickness: 6
                }

                Text {
                    anchors.centerIn: parent
                    visible: windowsRepeater.count === 0
                    text: I18n.t("overview.share_picker_empty_windows", "No shareable windows")
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
                }
            }

            // 3) WORKSPACES — Reutiliza WorkspaceGrid del Overview (todos los workspaces, vacíos incluidos)
            Flickable {
                id: workspacesScroll
                anchors.fill: parent
                opacity: SharePickerState.activeTab === "workspaces" ? 1.0 : 0.0
                visible: opacity > 0.01
                contentWidth: Math.max(0, width - wsVbar.reservedSpace)
                contentHeight: wsPickerGrid.implicitHeight
                clip: true
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                WorkspaceGrid {
                    id: wsPickerGrid
                    pickerMode: true
                    targetScreen: root.targetScreen
                    windowVisible: root.windowVisible && SharePickerState.active && SharePickerState.activeTab === "workspaces"
                    tileRadius: root.tileRadius
                    maxWidth: Math.max(80, root.maxWidth - (wsVbar.thickness + wsVbar.gap))
                    x: Math.max(0, Math.round((workspacesScroll.width - wsVbar.reservedSpace - width) / 2))
                    width: Math.min(implicitWidth, Math.max(0, workspacesScroll.width - wsVbar.reservedSpace))
                    height: implicitHeight
                    onWorkspaceSelected: wsId => root._selectWorkspaceById(wsId)
                }

                ScrollBar.vertical: CustomScrollBar {
                    id: wsVbar
                    thickness: 6
                }
            }

            // 4) ÁREA / REGIÓN (sin subfondo, confirmación directa vía qs-slurp)
            Item {
                id: regionView
                anchors.fill: parent
                opacity: SharePickerState.activeTab === "region" ? 1.0 : 0.0
                visible: opacity > 0.01

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(460, parent.width - 32)
                    spacing: 10

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 44
                        height: 44
                        radius: 12
                        color: Theme.tint(Theme.accent, 0.16)
                        border.width: 1
                        border.color: Theme.tint(Theme.accent, 0.35)

                        QsIcon {
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            source: Theme.iconsPath + "crop.svg"
                            color: Theme.accent
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: I18n.t("overview.share_picker_region_title", "Select screen area")
                        color: Theme.text
                        font {
                            family: Theme.fontFamilyDisplay
                            pixelSize: Theme.fontSizeTitleLarge
                            bold: true
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: I18n.t("overview.share_picker_region_desc", "This dialog will hide while you draw a rectangle or click a window.")
                        color: Theme.muted
                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeBody
                        }
                    }

                    QsButton {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 4
                        variant: "solid"
                        size: "md"
                        icon: Theme.iconsPath + "crop.svg"
                        text: I18n.t("overview.share_picker_region_cta", "Choose area")
                        onClicked: SharePickerState.selectRegion()
                    }
                }
            }
        }

        // Footer: Cancelar (mismo estilo pill SettingsActionButton de modules/settings)
        RowLayout {
            id: footerRow
            Layout.fillWidth: true
            spacing: 12

            Item { Layout.fillWidth: true }

            SettingsActionButton {
                implicitHeight: 32
                btnColor: Theme.muted
                textColor: Theme.text
                fontSize: Theme.fontSizeBody
                text: I18n.t("overview.share_picker_cancel", "Cancel")
                onClicked: SharePickerState.cancel()
            }
        }
    }
}
