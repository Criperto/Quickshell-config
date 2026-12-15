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

    readonly property string _consumerId: "stats_" + (widgetId ? String(widgetId) : Math.random().toString(36).slice(2))
    readonly property bool _shouldTrack: visible && (Window.window ? Window.window.visible : false) && !GamemodeService.gamemodeActive

    readonly property bool showCpu: !widgetConfig || widgetConfig.showCpu !== false
    readonly property bool showRam: !widgetConfig || widgetConfig.showRam !== false
    readonly property bool showTemp: Boolean(widgetConfig && widgetConfig.showTemp)
    readonly property bool showNet: Boolean(widgetConfig && widgetConfig.showNet)
    readonly property int _fontPx: Math.max(9, Math.round(Theme.fontSizeSmall * (BarStyleConfig.barHeight / 30.0)))

    on_ShouldTrackChanged: {
        if (_shouldTrack) SystemStatsService.registerConsumer(_consumerId)
        else SystemStatsService.unregisterConsumer(_consumerId)
    }

    Component.onCompleted: {
        if (_shouldTrack) SystemStatsService.registerConsumer(_consumerId)
    }

    Component.onDestruction: {
        SystemStatsService.unregisterConsumer(_consumerId)
    }

    function formatNet(kbps) {
        var v = Number(kbps) || 0
        if (v >= 1024) return (v / 1024).toFixed(1) + "M"
        return Math.round(v) + "K"
    }

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

    visible: showCpu || showRam || showTemp || showNet
    implicitWidth: isVertical ? Math.max(BarStyleConfig.barHeight, statsGrid.implicitWidth + 6) : (statsGrid.implicitWidth + 14)
    implicitHeight: isVertical ? (statsGrid.implicitHeight + 8) : Math.max(18, Math.round(BarStyleConfig.barHeight * (24.0 / 30.0)))
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusSm
    color: mouseArea.containsMouse ? Theme.tint(Theme.text, Theme.ghostHover) : Theme.tint(Theme.text, 0.06)

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: Theme.animFast }
    }

    Grid {
        id: statsGrid
        anchors.centerIn: parent
        columns: root.isVertical ? 1 : 4
        spacing: root.isVertical ? 2 : 7
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        Text {
            visible: root.showCpu
            text: (root.isVertical ? "C " : "CPU ") + Math.round(SystemStatsService.cpuPct) + "%"
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }

        Text {
            visible: root.showRam
            text: (root.isVertical ? "R " : "RAM ") + Math.round(SystemStatsService.ramPct) + "%"
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }

        Text {
            visible: root.showTemp && SystemStatsService.hasTemp
            text: Math.round(SystemStatsService.cpuTemp) + "°"
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }

        Text {
            visible: root.showNet
            text: "↓" + root.formatNet(SystemStatsService.netRxKbps)
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: root._fontPx
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ConfigAppState.select("thispc")
    }
}
