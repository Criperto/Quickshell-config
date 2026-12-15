import QtQuick
import Quickshell
import CripertoShell 1.0

Item {
    id: root

    property var widgetId: ""
    property var widgetConfig: ({})
    property bool isVertical: false
    property ShellScreen screenScopeData: null
    property var mainBarRef: null
    property var mediaRef: null
    property bool barVisibleToUser: true

    readonly property string style: (widgetConfig && widgetConfig.style) ? String(widgetConfig.style) : "space"
    readonly property int spacerSize: Math.max(4, parseInt((widgetConfig && widgetConfig.size !== undefined) ? widgetConfig.size : 10, 10) || 10)

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

    implicitWidth: isVertical ? BarStyleConfig.barHeight : spacerSize
    implicitHeight: isVertical ? spacerSize : BarStyleConfig.barHeight
    width: implicitWidth
    height: implicitHeight

    Rectangle {
        visible: root.style === "line"
        anchors.centerIn: parent
        width: root.isVertical ? Math.max(10, Math.round(BarStyleConfig.barHeight * 0.5)) : 1
        height: root.isVertical ? 1 : Math.max(10, Math.round(BarStyleConfig.barHeight * 0.5))
        color: Theme.tint(Theme.text, 0.16)
    }

    Rectangle {
        visible: root.style === "dot"
        anchors.centerIn: parent
        width: 4
        height: 4
        radius: 2
        color: Theme.tint(Theme.text, 0.35)
    }
}
