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

    readonly property bool isBarVisibleOnFocusedScreen: {
        var scr = root.resolveFocusedScreen();
        var name = (scr && scr.name) ? scr.name : "";
        var isFs = (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) ? true : false;
        if (isFs) return false;
        if (!name) return true;
        var vis = (typeof BarStyleConfig !== "undefined" && BarStyleConfig.barVisibleByScreen)
            ? BarStyleConfig.barVisibleByScreen[name]
            : undefined;
        return (vis !== undefined) ? Boolean(vis) : (typeof BarStyleConfig !== "undefined" ? !BarStyleConfig.autoHide : true);
    }

    readonly property bool shouldShowFloatingOsd: !isBarVisibleOnFocusedScreen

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

                width: targetContentWidth + 32

                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Math.min(1.0, Theme.surface.hsvSaturation),
                    Math.min(1.0, Theme.surface.hsvValue + 0.1),
                    GeneralConfig.osdOpacity / 100
                )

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
                    width: osdCard.targetContentWidth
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

                        IconImage {
                            implicitSize: 30
                            Image {
                                id: volumeIcon
                                anchors.fill: parent
                                source:       OsdManager.volumeIconSource()
                                sourceSize:   Qt.size(30, 30)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.accent
                                }
                            }
                        }

                        Rectangle {
                            implicitWidth:  200
                            implicitHeight: 10
                            radius:         20
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.5)

                            Rectangle {
                                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                implicitWidth: parent.width * OsdManager.volume
                                radius: parent.radius
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 1.0)
                            }
                        }

                        Text {
                            text:  Math.round(OsdManager.volume * 100) + "%"
                            color: Theme.color1
                            font { family: Theme.fontFamily; pixelSize: 14; bold: true }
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

                        IconImage {
                            implicitSize: 30
                            Image {
                                id: brightnessIcon
                                anchors.fill: parent
                                source:       OsdManager.brightnessIconSource()
                                sourceSize:   Qt.size(30, 30)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.accent
                                }
                            }
                        }

                        Rectangle {
                            implicitWidth:  200
                            implicitHeight: 10
                            radius:         20
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.5)

                            Rectangle {
                                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                implicitWidth: parent.width * OsdManager.brightness
                                radius: parent.radius
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 1.0)
                            }
                        }

                        Text {
                            text:  Math.round(OsdManager.brightness * 100) + "%"
                            color: Theme.color1
                            font { family: Theme.fontFamily; pixelSize: 14; bold: true }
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

                        Image {
                            width:      26
                            height:     26
                            source:     Theme.iconsPath + "keyboard.svg"
                            sourceSize: Qt.size(26, 26)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: OsdManager.capsOn ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue * 0.45, Theme.accent.a)
                            }
                        }

                        Text {
                            text:              OsdManager.capsOn ? I18n.t("osd.capslock_on") : I18n.t("osd.capslock_off")
                            color:             Theme.text
                            font { family: Theme.fontFamily; pixelSize: 15; bold: true }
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

                        Image {
                            width:      26
                            height:     26
                            source:     Theme.iconsPath + "keyboard.svg"
                            sourceSize: Qt.size(26, 26)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: Theme.accent
                            }
                        }

                        Text {
                            text:              OsdManager.translateLayout(OsdManager.currentLayout)
                            color:             Theme.text
                            font { family: Theme.fontFamily; pixelSize: 15; bold: true }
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

                        Image {
                            width:      26
                            height:     26
                            source:     OsdManager.btDeviceIcon
                            sourceSize: Qt.size(26, 26)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: OsdManager.btConnected ? Theme.accent : Theme.muted
                            }
                        }

                        Text {
                            text:              OsdManager.btText
                            color:             Theme.text
                            font { family: Theme.fontFamily; pixelSize: 15; bold: true }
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

                        Image {
                            width:      26
                            height:     26
                            source:     OsdManager.usbDeviceIcon
                            sourceSize: Qt.size(26, 26)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: OsdManager.usbConnected ? Theme.accent : Theme.muted
                            }
                        }

                        Text {
                            text:              OsdManager.usbText
                            color:             Theme.text
                            font { family: Theme.fontFamily; pixelSize: 15; bold: true }
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }
    }
}
