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

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

    width: isVertical ? BarStyleConfig.barHeight : Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
    height: isVertical ? Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)) : BarStyleConfig.barHeight
    radius: Theme.radiusSm
    color: trayMouse.containsMouse ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent"

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: Theme.animFast }
    }

    property real arrowAngle: 0
    property bool trayOpen: false
    property bool _ready: false

    Component.onCompleted: {
        _ready = true
    }

    Connections {
        target: SidePanelConfig
        function onRequestOpenWithSubmenu(name, param) {
            if (name === "tray") {
                root.trayOpen = SidePanelConfig.runtimePanelOpen ? !root.trayOpen : true
            } else {
                root.trayOpen = false
            }
        }
        function onRuntimePanelOpenChanged() {
            if (!SidePanelConfig.runtimePanelOpen) {
                root.trayOpen = false
            }
        }
    }

    onTrayOpenChanged: {
        if (!_ready) return
        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            openAnim.stop()
            closeAnim.stop()
            arrowAngle = trayOpen ? 180 : 0
            return
        }
        if (trayOpen) {
            closeAnim.stop()
            arrowAngle = 0
            openAnim.start()
        } else {
            openAnim.stop()
            arrowAngle = 180
            closeAnim.start()
        }
    }

    NumberAnimation {
        id: openAnim
        target: root
        property: "arrowAngle"
        from: 0
        to: 180
        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 0
        easing.type: Easing.InOutQuad
    }

    NumberAnimation {
        id: closeAnim
        target: root
        property: "arrowAngle"
        from: 180
        to: 360
        duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 0
        easing.type: Easing.InOutQuad
        onFinished: root.arrowAngle = 0
    }

    Image {
        width: Math.max(10, Math.round(BarStyleConfig.barHeight * (18.0 / 30.0)))
        height: width
        anchors.centerIn: parent
        source: Theme.iconsPath + "chevron-down.svg"
        sourceSize: Qt.size(width, height)
        rotation: root.arrowAngle

        layer.enabled: visible
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: Theme.text
        }
    }

    MouseArea {
        id: trayMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            SidePanelConfig.openWithSubmenu("tray")
        }
    }
}
