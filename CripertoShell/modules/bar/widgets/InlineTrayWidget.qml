import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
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

    readonly property int maxIcons: Math.max(1, parseInt((widgetConfig && widgetConfig.maxIcons !== undefined) ? widgetConfig.maxIcons : 6, 10) || 6)
    readonly property bool showOverflowBtn: !widgetConfig || widgetConfig.showOverflowBtn !== false
    readonly property var allItems: (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : []
    readonly property int totalCount: allItems.length
    readonly property var visibleItems: totalCount > maxIcons ? allItems.slice(0, maxIcons) : allItems
    readonly property int overflowCount: Math.max(0, totalCount - maxIcons)
    readonly property int iconSz: Math.max(12, Math.round(BarStyleConfig.barHeight * (16.0 / 30.0)))

    // Construye un identificador único por ítem para abrir su menú en SidePanel sin colisiones
    function _trayItemKey(item, idx) {
        if (!item) return ""
        var idStr = item.id ? item.id.toString().trim() : ""
        if (idStr !== "") {
            var matches = 0
            for (var i = 0; i < allItems.length; i++) {
                if (allItems[i] && (allItems[i].id || "").toString().trim() === idStr) {
                    matches++
                    if (matches > 1) break
                }
            }
            if (matches === 1) return idStr
        }
        return "__idx:" + idx
    }

    visible: totalCount > 0
    implicitWidth: trayGrid.implicitWidth
    implicitHeight: trayGrid.implicitHeight
    width: implicitWidth
    height: implicitHeight

    Grid {
        id: trayGrid
        columns: root.isVertical ? 1 : 64
        spacing: 2

        Repeater {
            model: root.visibleItems

            delegate: Rectangle {
                required property var modelData
                required property int index
                width: root.iconSz + 6
                height: root.iconSz + 6
                radius: Theme.radiusSm
                color: "transparent"

                Image {
                    anchors.centerIn: parent
                    width: root.iconSz
                    height: root.iconSz
                    source: modelData ? modelData.icon : ""
                    sourceSize: Qt.size(root.iconSz, root.iconSz)
                    asynchronous: true
                    smooth: true
                }

                MouseArea {
                    id: itemMouse
                    anchors.fill: parent
                    hoverEnabled: false
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onClicked: (mouse) => {
                        if (!modelData) return
                        if (mouse.button === Qt.MiddleButton) {
                            if (typeof modelData.secondaryActivate === "function")
                                modelData.secondaryActivate()
                            return
                        }
                        if (mouse.button === Qt.LeftButton || mouse.button === Qt.RightButton) {
                            if (modelData.hasMenu || modelData.menu) {
                                SidePanelConfig.openWithSubmenu("tray", root._trayItemKey(modelData, index))
                            } else if (mouse.button === Qt.LeftButton && typeof modelData.activate === "function") {
                                modelData.activate()
                            } else {
                                SidePanelConfig.openWithSubmenu("tray", "__grid__")
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: overflowBtn
            visible: root.overflowCount > 0 && root.showOverflowBtn
            width: Math.max(root.iconSz + 6, overflowText.implicitWidth + 8)
            height: root.iconSz + 6
            radius: Theme.radiusSm
            color: Theme.tint(Theme.text, 0.08)

            Text {
                id: overflowText
                anchors.centerIn: parent
                text: "+" + root.overflowCount
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(Theme.fontSizeSmall * (BarStyleConfig.barHeight / 30.0)))
                font.bold: true
            }

            MouseArea {
                id: overflowMouse
                anchors.fill: parent
                hoverEnabled: false
                cursorShape: Qt.PointingHandCursor
                onClicked: SidePanelConfig.openWithSubmenu("tray", "__grid__")
            }
        }
    }
}
