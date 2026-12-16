import QtQuick
import Quickshell
import Quickshell.Hyprland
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

    function _normalizeAddr(a) {
        var s = String(a || "").trim().toLowerCase()
        if (!s) return ""
        return s.startsWith("0x") ? s : ("0x" + s)
    }

    readonly property bool showIcon: !widgetConfig || widgetConfig.showIcon !== false
    readonly property string displayMode: (widgetConfig && widgetConfig.displayMode === undefined && widgetConfig.showClass === true)
        ? "class"
        : ((widgetConfig && widgetConfig.displayMode) ? String(widgetConfig.displayMode) : "app_name")
    readonly property int maxWidth: Math.max(60, parseInt((widgetConfig && widgetConfig.maxWidth !== undefined) ? widgetConfig.maxWidth : 220, 10) || 220)
    readonly property string fallbackText: (widgetConfig && widgetConfig.fallbackText) ? String(widgetConfig.fallbackText) : ""

    readonly property var activeToplevel: {
        var addr = _normalizeAddr(HyprlandEvents.activeWindowAddress)
        if (!addr) return null
        var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        var screenName = (screenScopeData && screenScopeData.name) ? String(screenScopeData.name) : ""
        for (var i = 0; i < tls.length; i++) {
            var t = tls[i]
            if (!t) continue
            var tAddr = _normalizeAddr(t.address)
            if (tAddr === addr) {
                if (screenName !== "" && t.monitor && t.monitor.name && String(t.monitor.name) !== screenName) {
                    return null
                }
                return t
            }
        }
        return null
    }

    readonly property string appClass: {
        if (!activeToplevel) return ""
        var ipc = activeToplevel.lastIpcObject
        if (ipc && ipc["class"]) return String(ipc["class"])
        if (activeToplevel.wayland && activeToplevel.wayland.appId) return String(activeToplevel.wayland.appId)
        return ""
    }

    readonly property string rawTitle: activeToplevel ? String(activeToplevel.title || "") : ""

    readonly property string appName: {
        if (!activeToplevel) return ""
        var _ver = AppService.appsVersion
        var cls = appClass
        var ttl = rawTitle
        var vInfo = (cls && OverviewState.virtualDesktopMap[cls])
            ? OverviewState.virtualDesktopMap[cls]
            : ((ttl && OverviewState.virtualDesktopMap[ttl]) ? OverviewState.virtualDesktopMap[ttl] : null)
        if (vInfo) {
            var vApp = AppService.appById(vInfo.desktopId)
            if (vApp && vApp.name) return String(vApp.name)
            return I18n.t(vInfo.fallbackKey, vInfo.fallbackName)
        }
        var matched = AppService.appByWindowClass(cls, ttl)
        if (matched && matched.name) return String(matched.name)
        if (cls) {
            var cleaned = cls.replace(/\.desktop$/i, "")
            var parts = cleaned.split(".")
            if (parts.length > 1 && parts[parts.length - 1].length >= 2) {
                cleaned = parts[parts.length - 1]
            }
            cleaned = cleaned.replace(/[-_]+/g, " ").trim()
            if (cleaned.length > 0) {
                return cleaned.charAt(0).toUpperCase() + cleaned.slice(1)
            }
            return cls
        }
        return ttl
    }

    readonly property string displayText: {
        if (!activeToplevel) return fallbackText
        if (displayMode === "class") return appClass || rawTitle
        if (displayMode === "title") return rawTitle || appName || appClass
        if (displayMode === "app_and_title") {
            if (appName && rawTitle && appName !== rawTitle) return appName + " · " + rawTitle
            return appName || rawTitle || appClass
        }
        return appName || rawTitle || appClass
    }

    readonly property int iconSz: Math.max(12, Math.round(BarStyleConfig.barHeight * (18.0 / 30.0)))

    visible: activeToplevel !== null || fallbackText !== ""
    implicitWidth: contentRow.implicitWidth + 8
    implicitHeight: isVertical ? contentRow.implicitHeight + 6 : BarStyleConfig.barHeight
    width: implicitWidth
    height: implicitHeight

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        AppIcon {
            id: appIcon
            visible: root.showIcon && appIcon.appClass !== ""
            width: root.iconSz
            height: root.iconSz
            anchors.verticalCenter: parent.verticalCenter
            appClass: (root.rawTitle && OverviewState.virtualDesktopMap[root.rawTitle]) ? root.rawTitle : root.appClass
        }

        Text {
            id: titleText
            visible: !root.isVertical && root.displayText !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.maxWidth)
            text: root.displayText
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(10, Math.round(Theme.fontSizeBody * (BarStyleConfig.barHeight / 30.0)))
            font.weight: Font.Medium
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }
}
