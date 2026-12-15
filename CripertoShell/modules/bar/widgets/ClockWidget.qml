import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Text {
    id: clockBtn

    property var widgetConfig: ({})
    property bool isVertical: false

    readonly property bool use24Hour: (widgetConfig && widgetConfig.use24Hour !== undefined) ? !!widgetConfig.use24Hour : true
    readonly property bool showSeconds: (widgetConfig && widgetConfig.showSeconds !== undefined) ? !!widgetConfig.showSeconds : false
    readonly property bool showDate: (widgetConfig && widgetConfig.showDate !== undefined) ? !!widgetConfig.showDate : false
    readonly property string dateFormat: (widgetConfig && widgetConfig.dateFormat) ? String(widgetConfig.dateFormat) : "ddd d MMM"
    readonly property string customFormat: (widgetConfig && widgetConfig.customFormat) ? String(widgetConfig.customFormat) : ""

    readonly property string timeFormat: {
        if (isVertical) {
            return use24Hour ? "hh\nmm" : "hh\nmm\nap"
        }
        if (customFormat !== "") {
            return customFormat
        }
        var tFmt = use24Hour
            ? (showSeconds ? "hh:mm:ss" : "hh:mm")
            : (showSeconds ? "hh:mm:ss AP" : "hh:mm AP")
        return showDate ? (dateFormat + " · " + tFmt) : tFmt
    }

    anchors.verticalCenter: !isVertical && parent ? parent.verticalCenter : undefined
    anchors.horizontalCenter: isVertical && parent ? parent.horizontalCenter : undefined
    leftPadding: isVertical ? 0 : 7
    horizontalAlignment: isVertical ? Text.AlignHCenter : Text.AlignLeft
    text: Qt.formatDateTime(clock.date, timeFormat)
    color: Theme.text
    font { family: Theme.fontFamily; pixelSize: Math.max(10, Math.round(Theme.fontSizeTitleLarge * (BarStyleConfig.barHeight / 30.0))); bold: true }

    SystemClock {
        id: clock
        precision: (clockBtn.showSeconds && clockBtn.visible && (clockBtn.Window.window ? clockBtn.Window.window.visible : false))
            ? SystemClock.Seconds
            : SystemClock.Minutes
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                ConfigAppState.select("datetime")
            }
        }
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                SidePanelConfig.openWithSubmenu("calendar")
            }
        }
    }
}
