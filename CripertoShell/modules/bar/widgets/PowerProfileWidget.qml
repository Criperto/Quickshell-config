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

    readonly property bool showLabel: Boolean(widgetConfig && widgetConfig.showLabel) && !isVertical
    readonly property var currentMode: CpuPowerService.modeForKey(CpuPowerService.currentProfile)
    readonly property string modeIcon: (currentMode && currentMode.icon) ? String(currentMode.icon) : "balance.svg"
    readonly property string modeLabel: {
        if (!currentMode) return CpuPowerService.currentProfile
        if (currentMode.labelKey) return I18n.t(currentMode.labelKey, currentMode.key)
        if (currentMode.label) return String(currentMode.label)
        return String(currentMode.key || CpuPowerService.currentProfile)
    }
    readonly property int iconSz: Math.max(12, Math.round(BarStyleConfig.barHeight * (16.0 / 30.0)))

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

    visible: CpuPowerService.available
    implicitWidth: isVertical ? BarStyleConfig.barHeight : (contentRow.implicitWidth + 10)
    implicitHeight: isVertical ? (contentRow.implicitHeight + 8) : Math.max(18, Math.round(BarStyleConfig.barHeight * (24.0 / 30.0)))
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusSm
    color: mouseArea.containsMouse ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent"

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: Theme.animFast }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 5

        Image {
            anchors.verticalCenter: parent.verticalCenter
            width: root.iconSz
            height: root.iconSz
            source: Theme.iconsPath + root.modeIcon
            sourceSize: Qt.size(width, height)

            layer.enabled: visible
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.text
            }
        }

        Text {
            visible: root.showLabel && root.modeLabel !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.modeLabel
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(10, Math.round(Theme.fontSizeSmall * (BarStyleConfig.barHeight / 30.0)))
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                var list = CpuPowerService.modes || []
                if (list.length === 0) return
                var cur = CpuPowerService.normalizeKey(CpuPowerService.currentProfile)
                var idx = -1
                for (var i = 0; i < list.length; i++) {
                    if (list[i].key === cur) {
                        idx = i
                        break
                    }
                }
                var nextIdx = (idx + 1) % list.length
                CpuPowerService.setProfile(list[nextIdx].key)
            } else {
                SidePanelConfig.openWithSubmenu("powerprofile")
            }
        }
    }
}
