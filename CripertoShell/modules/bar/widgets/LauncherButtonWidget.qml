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

    readonly property int _barH: BarStyleConfig.barHeight
    readonly property string _iconName: (widgetConfig && widgetConfig.icon) ? String(widgetConfig.icon).trim() : "apps.svg"
    readonly property string _action: (widgetConfig && widgetConfig.action) ? String(widgetConfig.action) : "general-menu"
    readonly property string _customCmd: (widgetConfig && widgetConfig.customCommand) ? String(widgetConfig.customCommand).trim() : ""

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

    width: _barH
    height: _barH
    radius: Theme.radiusSm
    color: mouseArea.containsMouse ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent"

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: Theme.animFast }
    }

    Image {
        id: iconImg
        anchors.centerIn: parent
        width: Math.max(12, Math.round(root._barH * (18.0 / 30.0)))
        height: width
        source: {
            var ic = root._iconName || "apps.svg"
            if (ic.startsWith("/") || ic.startsWith("file://")) return ConfigIO.resolvePath(ic)
            return Theme.iconsPath + ic
        }
        sourceSize: Qt.size(width, height)

        layer.enabled: visible
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: Theme.text
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root._action === "applauncher") {
                Quickshell.execDetached(["qs", "-c", "CripertoShell", "ipc", "call", "panel", "launcher"])
            } else if (root._action === "wlogout") {
                Quickshell.execDetached(["qs", "-c", "CripertoShell", "ipc", "call", "panel", "wlogout"])
            } else if (root._action === "custom") {
                if (root._customCmd !== "") {
                    Quickshell.execDetached(["bash", "-c", root._customCmd])
                }
            } else {
                Quickshell.execDetached(["bash", ConfigIO.shellDir + "/scripts/runtime/general-menu.sh"])
            }
        }
    }
}
