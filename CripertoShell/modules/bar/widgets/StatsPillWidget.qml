import QtQuick
import Quickshell
import CripertoShell 1.0

Rectangle {
    id: root

    property var widgetId: ""
    property var widgetConfig: ({})
    property bool isVertical: false
    property ShellScreen screenScopeData: null
    property var mainBarRef: null
    property var mediaRef: null
    property bool barVisibleToUser: true

    readonly property int _effBarHeight: (mainBarRef && mainBarRef._effHeight > 0) ? mainBarRef._effHeight : BarStyleConfig.barHeight
    property string _registeredConsumerId: ""
    readonly property string _instanceUid: Math.random().toString(36).slice(2, 10)
    readonly property string _consumerId: "stats_"
        + ((screenScopeData && screenScopeData.name) ? screenScopeData.name : "noscr")
        + "_" + (widgetId ? String(widgetId) : "noid")
        + "_" + _instanceUid
    readonly property bool _shouldTrack: visible && (Window.window ? Window.window.visible : false) && !GamemodeService.gamemodeActive

    readonly property string pillStyle: (widgetConfig && widgetConfig.style) ? String(widgetConfig.style) : "inline"
    readonly property bool compactLabels: Boolean(widgetConfig && widgetConfig.compactLabels)
    readonly property bool showCpu: !widgetConfig || widgetConfig.showCpu !== false
    readonly property bool showRam: !widgetConfig || widgetConfig.showRam !== false
    readonly property bool showRamDetail: Boolean(widgetConfig && widgetConfig.showRamDetail)
    readonly property bool showTemp: Boolean(widgetConfig && widgetConfig.showTemp)
    readonly property bool showNetDown: (widgetConfig && widgetConfig.showNetDown !== undefined)
        ? Boolean(widgetConfig.showNetDown)
        : Boolean(widgetConfig && widgetConfig.showNet)
    readonly property bool showNetUp: Boolean(widgetConfig && widgetConfig.showNetUp)
    readonly property int _fontPx: Math.max(9, Math.round(Theme.fontSizeSmall * (root._effBarHeight / 30.0)))

    function _syncConsumerRegistration() {
        var want = _shouldTrack ? _consumerId : ""
        if (_registeredConsumerId === want) return
        if (_registeredConsumerId !== "") {
            SystemStatsService.unregisterConsumer(_registeredConsumerId)
        }
        _registeredConsumerId = want
        if (_registeredConsumerId !== "") {
            SystemStatsService.registerConsumer(_registeredConsumerId)
        }
    }

    on_ShouldTrackChanged: _syncConsumerRegistration()
    on_ConsumerIdChanged: _syncConsumerRegistration()

    Component.onCompleted: _syncConsumerRegistration()

    Component.onDestruction: {
        if (_registeredConsumerId !== "") {
            SystemStatsService.unregisterConsumer(_registeredConsumerId)
            _registeredConsumerId = ""
        }
    }

    function formatNet(kbps) {
        var v = Number(kbps) || 0
        if (v >= 1024) return (v / 1024).toFixed(1) + "M"
        return Math.round(v) + "K"
    }

    function formatRamGb(mb) {
        var v = Number(mb) || 0
        return (v / 1024.0).toFixed(1) + "G"
    }

    visible: showCpu || showRam || showRamDetail || showTemp || showNetDown || showNetUp
    implicitWidth: isVertical
        ? Math.max(root._effBarHeight, statsGrid.implicitWidth + 6)
        : (statsGrid.implicitWidth + (pillStyle === "inline" ? 8 : 16))
    implicitHeight: isVertical
        ? (statsGrid.implicitHeight + 8)
        : (pillStyle === "inline" ? root._effBarHeight : Math.max(18, Math.round(root._effBarHeight * (24.0 / 30.0))))
    width: implicitWidth
    height: implicitHeight
    radius: pillStyle === "inline" ? Theme.radiusSm : (isVertical ? Theme.radiusSm : Math.round(height / 2))
    color: {
        if (pillStyle === "tinted") {
            return Theme.tint(Theme.accent, 0.16)
        }
        if (pillStyle === "pill") {
            return Theme.tint(Theme.text, 0.08)
        }
        return "transparent"
    }

    Grid {
        id: statsGrid
        anchors.centerIn: parent
        columns: root.isVertical ? 1 : 6
        spacing: root.isVertical ? 2 : 7
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        Text {
            visible: root.showCpu
            text: (root.isVertical || root.compactLabels ? "C " : "CPU ") + Math.round(SystemStatsService.cpuPct) + "%"
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }

        Text {
            visible: root.showRam
            text: (root.isVertical || root.compactLabels ? "R " : "RAM ") + Math.round(SystemStatsService.ramPct) + "%"
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }

        Text {
            visible: root.showRamDetail
            text: (root.showRam ? "" : (root.isVertical || root.compactLabels ? "R " : "RAM ")) + root.formatRamGb(SystemStatsService.ramUsedMb)
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }

        Text {
            visible: root.showTemp && SystemStatsService.hasTemp
            text: Math.round(SystemStatsService.cpuTemp) + ((root.isVertical || root.compactLabels) ? "°" : "°C")
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }

        Text {
            visible: root.showNetDown
            text: "↓" + root.formatNet(SystemStatsService.netRxKbps)
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }

        Text {
            visible: root.showNetUp
            text: "↑" + root.formatNet(SystemStatsService.netTxKbps)
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: false
        cursorShape: Qt.PointingHandCursor
        onClicked: ConfigAppState.select("thispc")
    }
}
