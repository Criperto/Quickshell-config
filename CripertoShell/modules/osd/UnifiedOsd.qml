import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import CripertoShell 1.0

Scope {
    id: root

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen();
    }

    property string lastActiveOsd: "volume"
    readonly property string activeOsd: OsdManager.active !== "" ? OsdManager.active : lastActiveOsd
    property bool keepAlive: false

    onActiveOsdChanged: {
        if (OsdManager.active !== "") {
            lastActiveOsd = OsdManager.active
        }
    }

    Timer {
        id: closeTimer
        interval: 200
        onTriggered: root.keepAlive = false
    }

    Component.onDestruction: {
        closeTimer.stop()
    }

    property int _fsTick: 0
    Connections {
        target: HyprlandEvents
        function onFullscreenChanged() { root._fsTick++ }
    }

    readonly property bool isBarVisibleOnFocusedScreen: {
        var _t = HyprlandEvents.monitorsVersion + HyprlandEvents.workspacesVersion + root._fsTick;
        var scr = root.resolveFocusedScreen();
        var name = (scr && scr.name) ? scr.name : "";
        var mon = scr ? HyprlandEvents.getMonitor(scr) : Hyprland.focusedMonitor;
        var isFs = (mon && mon.activeWorkspace && mon.activeWorkspace.hasFullscreen)
            || (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen)
            ? true : false;
        if (isFs) return false;
        if (!name) return true;
        var vis = (typeof BarStyleConfig !== "undefined" && BarStyleConfig.barVisibleByScreen)
            ? BarStyleConfig.barVisibleByScreen[name]
            : undefined;
        return (vis !== undefined) ? Boolean(vis) : (typeof BarStyleConfig !== "undefined" ? !BarStyleConfig.autoHide : true);
    }

    readonly property bool barHandlesOsdOnFocusedScreen: {
        if (!isBarVisibleOnFocusedScreen) return false;
        var scr = root.resolveFocusedScreen();
        var scrName = (scr && scr.name) ? scr.name : "";
        var effCfg = BarStyleConfig.effectiveConfigForScreen(scrName);
        var effStyle = GamemodeService.gamemodeActive
            ? "bar"
            : ((effCfg && effCfg.barStyle) ? effCfg.barStyle : BarStyleConfig.effectiveBarStyle);
        var effPos = (effCfg && effCfg.barPosition) ? effCfg.barPosition : BarStyleConfig.barPosition;
        var isHorizontal = (effPos === "top" || effPos === "bottom");
        if (effStyle === "dynamic-island") return isHorizontal && !BarStyleConfig.editMode;
        if (BarStyleConfig.osdMode === "unified_osd") return false;
        if (BarStyleConfig.osdMode === "workspaces_morph") {
            return isHorizontal && !BarStyleConfig.hideWorkspaces && BarStyleConfig.hasWidgetType("workspaces", scrName);
        }
        if (BarStyleConfig.osdMode === "center_bar") {
            return BarStyleConfig.hasWidgetType("bar_osd", scrName);
        }
        return false;
    }

    readonly property bool shouldShowFloatingOsd: !barHandlesOsdOnFocusedScreen

    Connections {
        target: OsdManager
        function onActiveChanged() {
            if (OsdManager.active !== "") {
                if (root.shouldShowFloatingOsd) {
                    closeTimer.stop()
                    root.keepAlive = true
                }
            } else {
                closeTimer.restart()
            }
        }
    }

    LazyLoader {
        active: root.shouldShowFloatingOsd && (OsdManager.active !== "" || root.keepAlive)

        PanelWindow {
            id: osdWin
            screen:                  root.resolveFocusedScreen()
            WlrLayershell.namespace: GeneralConfig.osdOpacity < 50 ? "qsf-unified_osd" : "qs-unified_osd"
            WlrLayershell.layer:     WlrLayer.Overlay

            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            margins.bottom: GeneralConfig.effectiveOsdEdgeGap
            exclusiveZone:  0
            exclusionMode:  ExclusionMode.Ignore

            implicitHeight: 50
            color: "transparent"

            mask: Region {}

            ClippingRectangle {
                id: osdCard
                anchors.centerIn: parent
                height: 50
                radius: Math.min(height / 2, GeneralConfig.effectiveOsdRadius)

                Behavior on radius {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                readonly property real targetContentWidth: {
                    var act = root.activeOsd
                    if (act === "volume")     return volumeRow.implicitWidth
                    if (act === "brightness") return brightnessRow.implicitWidth
                    if (act === "capslock")   return capsRow.implicitWidth
                    if (act === "kblayout")   return kbRow.implicitWidth
                    if (act === "bluetooth")  return btRow ? btRow.implicitWidth : 200
                    if (act === "usb")        return usbRow ? usbRow.implicitWidth : 200
                    return 200
                }

                width: Math.min(targetContentWidth + 32, osdWin.screen ? Math.max(200, osdWin.screen.width - 32) : (targetContentWidth + 32))

                color: Theme.elevatedSurface(Theme.surface, 0.10, -0.06, GeneralConfig.osdOpacity / 100)

                // Fade-in / Fade-out del contenedor
                opacity: OsdManager.active !== "" ? 1.0 : 0.0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                // Transición suave de ancho entre OSDs
                Behavior on width {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                Item {
                    anchors.centerIn: parent
                    width: Math.min(osdCard.targetContentWidth, Math.max(0, osdCard.width - 32))
                    height: parent.height

                    // 1. volumen
                    RowLayout {
                        id: volumeRow
                        anchors.centerIn: parent
                        height: parent.height
                        spacing: 12

                        opacity: OsdManager.active === "volume" ? 1.0 : 0.0
                        visible: opacity > 0.001
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        QsIcon {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            width: 30
                            height: 30
                            source: OsdManager.volumeIconSource()
                            color: Theme.accent
                        }

                        Rectangle {
                            implicitWidth:  200
                            implicitHeight: 10
                            radius:         20
                            color: Theme.tint(Theme.accent, 0.5)

                            Rectangle {
                                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                implicitWidth: parent.width * Math.max(0.0, Math.min(1.0, OsdManager.volume))
                                radius: parent.radius
                                color: Theme.accent
                            }
                        }

                        Text {
                            text:  Math.round(OsdManager.volume * 100) + "%"
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle; bold: true }
                            Layout.preferredWidth: 42
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    // 2. brillo
                    RowLayout {
                        id: brightnessRow
                        anchors.centerIn: parent
                        height: parent.height
                        spacing: 12

                        opacity: OsdManager.active === "brightness" ? 1.0 : 0.0
                        visible: opacity > 0.001
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        QsIcon {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            width: 30
                            height: 30
                            source: OsdManager.brightnessIconSource()
                            color: Theme.accent
                        }

                        Rectangle {
                            implicitWidth:  200
                            implicitHeight: 10
                            radius:         20
                            color: Theme.tint(Theme.accent, 0.5)

                            Rectangle {
                                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                implicitWidth: parent.width * OsdManager.brightness
                                radius: parent.radius
                                color: Theme.accent
                            }
                        }

                        Text {
                            text:  Math.round(OsdManager.brightness * 100) + "%"
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle; bold: true }
                            Layout.preferredWidth: 42
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    // 3. caps lock
                    RowLayout {
                        id: capsRow
                        anchors.centerIn: parent
                        height: parent.height
                        spacing: 10

                        opacity: OsdManager.active === "capslock" ? 1.0 : 0.0
                        visible: opacity > 0.001
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        QsIcon {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            width: 26
                            height: 26
                            source: Theme.iconsPath + "keyboard.svg"
                            color: OsdManager.capsOn ? Theme.accent : Theme.tint(Theme.accent, 0.45)
                        }

                        Text {
                            text:              OsdManager.capsOn ? I18n.t("osd.capslock_on") : I18n.t("osd.capslock_off")
                            color:             Theme.text
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle; bold: true }
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    // 4. keyboard layout
                    RowLayout {
                        id: kbRow
                        anchors.centerIn: parent
                        height: parent.height
                        spacing: 10

                        opacity: OsdManager.active === "kblayout" ? 1.0 : 0.0
                        visible: opacity > 0.001
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        QsIcon {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            width: 26
                            height: 26
                            source: Theme.iconsPath + "keyboard.svg"
                            color: Theme.accent
                        }

                        Text {
                            text:              OsdManager.translateLayout(OsdManager.currentLayout)
                            color:             Theme.text
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle; bold: true }
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    // 5. BLUETOOTH (Icono CoD + Texto, sin icono derecho)
                    RowLayout {
                        id: btRow
                        anchors.centerIn: parent
                        height: parent.height
                        spacing: 10

                        opacity: OsdManager.active === "bluetooth" ? 1.0 : 0.0
                        visible: opacity > 0.001
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        QsIcon {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            width: 26
                            height: 26
                            source: OsdManager.btDeviceIcon
                            color: OsdManager.btConnected ? Theme.accent : Theme.muted
                        }

                        Text {
                            text:              OsdManager.btText
                            color:             Theme.text
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle; bold: true }
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    // 6. USB (Icono estándar USB-IF + Texto, sin icono derecho)
                    RowLayout {
                        id: usbRow
                        anchors.centerIn: parent
                        height: parent.height
                        spacing: 10

                        opacity: OsdManager.active === "usb" ? 1.0 : 0.0
                        visible: opacity > 0.001
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        QsIcon {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            width: 26
                            height: 26
                            source: OsdManager.usbDeviceIcon
                            color: OsdManager.usbConnected ? Theme.accent : Theme.muted
                        }

                        Text {
                            text:              OsdManager.usbText
                            color:             Theme.text
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle; bold: true }
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }
    }
}
