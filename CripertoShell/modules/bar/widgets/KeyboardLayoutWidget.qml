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
    readonly property bool uppercase: !widgetConfig || widgetConfig.uppercase !== false
    readonly property int iconSz: Math.max(11, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))

    function formatLayoutCode(rawLayout) {
        var s = String(rawLayout || "").trim()
        if (!s) return "--"
        var low = s.toLowerCase()
        var code = ""
        if (low.indexOf("latin american") !== -1 || low === "latam") code = "LAT"
        else if (low.indexOf("spanish") !== -1 || low === "es") code = "ES"
        else if (low.indexOf("english (us)") !== -1 || low === "us" || low === "english") code = "US"
        else if (low.indexOf("english (uk)") !== -1 || low === "gb" || low === "uk") code = "UK"
        else if (low.indexOf("french") !== -1 || low === "fr") code = "FR"
        else if (low.indexOf("german") !== -1 || low === "de") code = "DE"
        else if (low.indexOf("portuguese") !== -1 || low === "pt") code = "PT"
        else if (low.indexOf("italian") !== -1 || low === "it") code = "IT"
        else if (low.indexOf("russian") !== -1 || low === "ru") code = "RU"
        else if (low.indexOf("japanese") !== -1 || low === "jp" || low === "ja") code = "JA"
        else if (low.indexOf("korean") !== -1 || low === "kr" || low === "ko") code = "KO"
        else if (low.indexOf("chinese") !== -1 || low === "cn" || low === "zh") code = "ZH"
        else {
            var clean = s.replace(/[^a-zA-Z0-9]/g, "")
            code = clean.length >= 2 ? clean.slice(0, Math.min(3, clean.length)) : s.slice(0, 2)
        }
        return root.uppercase ? code.toUpperCase() : code.toLowerCase()
    }

    readonly property string layoutCode: formatLayoutCode(HyprlandEvents.currentKbLayout)

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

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
            visible: root.showIcon
            width: root.iconSz
            height: root.iconSz
            source: Theme.iconsPath + "keyboard.svg"
            sourceSize: Qt.size(width, height)

            layer.enabled: visible
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.text
            }
        }

        Text {
            text: root.layoutCode
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(10, Math.round(Theme.fontSizeSmall * (BarStyleConfig.barHeight / 30.0)))
            font.bold: true
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"])
        }
    }
}
