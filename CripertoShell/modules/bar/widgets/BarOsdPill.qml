import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    property ShellScreen screenScopeData: null
    property bool isVertical: false

    readonly property bool isBarVisible: (screenScopeData && screenScopeData.name)
        ? (BarStyleConfig.barVisibleByScreen[screenScopeData.name] !== undefined
            ? BarStyleConfig.barVisibleByScreen[screenScopeData.name]
            : (!BarStyleConfig.autoHide))
        : true

    readonly property string osdType: OsdManager.active
    property string lastOsdType: "volume"
    onOsdTypeChanged: {
        if (osdType !== "") lastOsdType = osdType
    }
    readonly property string effectiveType: osdType !== "" ? osdType : lastOsdType

    readonly property bool shouldShow: BarStyleConfig.osdMode === "center_bar"
        && osdType !== ""
        && isBarVisible

    readonly property bool isSlider: effectiveType === "volume" || effectiveType === "brightness"
    readonly property real sliderValue: effectiveType === "volume"
        ? Math.max(0, Math.min(1, OsdManager.volume))
        : (effectiveType === "brightness" ? Math.max(0, Math.min(1, OsdManager.brightness)) : 0)

    readonly property int pillHeight: Math.max(16, Math.round(BarStyleConfig.barHeight * (22.0 / 30.0)))
    readonly property int targetWidth: isSlider
        ? Math.max(130, Math.round(160 * (BarStyleConfig.barHeight / 30.0)))
        : Math.min(280, Math.max(96, Math.ceil(textRow.implicitWidth + 24)))

    width: shouldShow ? targetWidth : 0
    height: BarStyleConfig.barHeight
    opacity: shouldShow ? 1.0 : 0.0
    visible: opacity > 0.005 || width > 1

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

    Behavior on width {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    ClippingRectangle {
        id: pillBg
        anchors.centerIn: parent
        width: parent.width
        height: root.pillHeight
        radius: height / 2
        color: Theme.tint(Theme.surface, 0.92)
        border.width: 1
        border.color: Theme.tint(Theme.text, 0.12)

        scale: root.shouldShow ? 1.0 : 0.92
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        // Modo slider (Volumen / Brillo)
        RowLayout {
            id: sliderRow
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8
            visible: root.isSlider

            Image {
                id: sliderIcon
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                source: {
                    if (root.effectiveType === "volume") {
                        if (OsdManager.muted || OsdManager.volume <= 0.0) return Theme.iconsPath + "audio-volume-muted.svg"
                        if (OsdManager.volume < 0.34) return Theme.iconsPath + "audio-volume-low.svg"
                        if (OsdManager.volume < 0.67) return Theme.iconsPath + "audio-volume-medium.svg"
                        return Theme.iconsPath + "audio-volume-high.svg"
                    }
                    if (OsdManager.brightness < 0.25) return Theme.iconsPath + "brightness-empty.svg"
                    if (OsdManager.brightness < 0.70) return Theme.iconsPath + "brightness-medium.svg"
                    return Theme.iconsPath + "brightness-full.svg"
                }
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: (root.effectiveType === "volume" && OsdManager.muted) ? Theme.muted : Theme.accent
                }
            }

            Rectangle {
                id: track
                Layout.fillWidth: true
                Layout.preferredHeight: 5
                radius: height / 2
                color: Theme.tint(Theme.text, 0.16)

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    radius: parent.radius
                    width: Math.max(0, Math.min(parent.width, Math.round(parent.width * root.sliderValue)))
                    color: (root.effectiveType === "volume" && OsdManager.muted) ? Theme.muted : Theme.accent

                    Behavior on width {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                    }
                }
            }

            Text {
                text: Math.round(root.sliderValue * 100) + "%"
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(Theme.fontSizeCaption * (BarStyleConfig.barHeight / 30.0)))
                font.bold: true
            }
        }

        // Modo texto (CapsLock / Keyboard Layout / Bluetooth / USB)
        RowLayout {
            id: textRow
            anchors.centerIn: parent
            spacing: 7
            visible: !root.isSlider

            Image {
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                source: {
                    if (root.effectiveType === "bluetooth") return OsdManager.btDeviceIcon || (Theme.iconsPath + "bluetooth.svg")
                    if (root.effectiveType === "usb") return OsdManager.usbDeviceIcon || (Theme.iconsPath + "cable.svg")
                    return Theme.iconsPath + "keyboard.svg"
                }
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: {
                        if (root.effectiveType === "capslock") return OsdManager.capsOn ? Theme.accent : Theme.text
                        if (root.effectiveType === "bluetooth") return OsdManager.btConnected ? Theme.accent : Theme.muted
                        if (root.effectiveType === "usb") return OsdManager.usbConnected ? Theme.accent : Theme.muted
                        return Theme.accent
                    }
                }
            }

            Text {
                text: {
                    if (root.effectiveType === "capslock") {
                        return OsdManager.capsOn
                            ? I18n.t("osd.capslock_on", "Caps Lock ON")
                            : I18n.t("osd.capslock_off", "Caps Lock OFF")
                    }
                    if (root.effectiveType === "kblayout") {
                        return OsdManager.translateLayout(OsdManager.currentLayout)
                    }
                    if (root.effectiveType === "bluetooth") {
                        return OsdManager.btText !== "" ? OsdManager.btText : "Bluetooth"
                    }
                    if (root.effectiveType === "usb") {
                        return OsdManager.usbText !== "" ? OsdManager.usbText : "USB"
                    }
                    return ""
                }
                color: (root.effectiveType === "capslock" && OsdManager.capsOn) ? Theme.accent : Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(10, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0)))
                font.bold: true
                elide: Text.ElideRight
                Layout.maximumWidth: 220
            }
        }
    }
}
