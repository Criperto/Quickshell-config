import QtQuick
import QtQuick.Effects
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

    readonly property bool showIcon: !widgetConfig || widgetConfig.showIcon !== false
    readonly property bool showCondition: Boolean(widgetConfig && widgetConfig.showCondition)
    readonly property int iconSz: Math.max(12, Math.round(BarStyleConfig.barHeight * (16.0 / 30.0)))
    readonly property string tempText: (WeatherService.currentTemp !== undefined && !isNaN(WeatherService.currentTemp))
        ? (Math.round(WeatherService.currentTemp) + "°")
        : "--°"
    readonly property string fullText: (showCondition && !isVertical && WeatherService.conditionText)
        ? (tempText + " " + WeatherService.conditionText)
        : tempText

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

    visible: WeatherConfig.enabled
    implicitWidth: isVertical ? Math.max(BarStyleConfig.barHeight, layoutGrid.implicitWidth + 6) : (layoutGrid.implicitWidth + 12)
    implicitHeight: isVertical ? (layoutGrid.implicitHeight + 8) : Math.max(18, Math.round(BarStyleConfig.barHeight * (24.0 / 30.0)))
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusSm
    color: mouseArea.containsMouse ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent"

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: Theme.animFast }
    }

    Grid {
        id: layoutGrid
        anchors.centerIn: parent
        columns: root.isVertical ? 1 : 2
        spacing: root.isVertical ? 2 : 5
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        Image {
            id: weatherIcon
            visible: root.showIcon
            width: root.iconSz
            height: root.iconSz
            source: WeatherService.iconPath
            sourceSize: Qt.size(width, height)

            layer.enabled: visible && !WeatherConfig.useColoredIcons
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.text
            }
        }

        Text {
            id: tempLabel
            text: root.fullText
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(10, Math.round(Theme.fontSizeBody * (BarStyleConfig.barHeight / 30.0)))
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: SidePanelConfig.openWithSubmenu("calendar")
    }
}
