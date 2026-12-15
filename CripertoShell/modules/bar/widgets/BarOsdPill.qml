import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    property var widgetId: ""
    property var widgetConfig: ({})
    property bool inBar: false
    property ShellScreen screenScopeData: null
    property var mainBarRef: null
    property var mediaRef: null
    property bool barVisibleToUser: true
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

    readonly property bool _suppressedByDynIsland: inBar && (
        (mainBarRef && mainBarRef.barEffectiveStyle !== undefined)
            ? mainBarRef.barEffectiveStyle === "dynamic-island"
            : BarStyleConfig.effectiveBarStyle === "dynamic-island"
    )
    readonly property bool shouldShow: BarStyleConfig.osdMode === "center_bar"
        && !_suppressedByDynIsland
        && osdType !== ""
        && isBarVisible

    readonly property string effectivePillStyle: (widgetConfig && widgetConfig.pillStyle && widgetConfig.pillStyle !== "inherit")
        ? String(widgetConfig.pillStyle)
        : BarStyleConfig.barOsdStyle
    readonly property bool showPercentage: !widgetConfig || widgetConfig.showPercentage !== false
    readonly property int cfgMaxWidth: (widgetConfig && widgetConfig.maxWidth !== undefined)
        ? Math.max(100, Number(widgetConfig.maxWidth))
        : 220

    readonly property bool isSlider: effectiveType === "volume" || effectiveType === "brightness"
    readonly property real sliderValue: effectiveType === "volume"
        ? Math.max(0, Math.min(1, OsdManager.volume))
        : (effectiveType === "brightness" ? Math.max(0, Math.min(1, OsdManager.brightness)) : 0)

    readonly property int pillHeight: effectivePillStyle === "inline"
        ? BarStyleConfig.barHeight
        : Math.max(16, Math.round(BarStyleConfig.barHeight * (22.0 / 30.0)))
    readonly property int targetWidth: isVertical
        ? BarStyleConfig.barHeight
        : (isSlider
            ? Math.min(cfgMaxWidth, Math.max(125, Math.round(156 * (BarStyleConfig.barHeight / 30.0))))
            : Math.min(cfgMaxWidth, Math.max(84, Math.ceil(textRow.implicitWidth + (effectivePillStyle === "inline" ? 8 : 22)))))
    readonly property int targetVerticalHeight: isSlider
        ? Math.max(76, Math.round(90 * (BarStyleConfig.barHeight / 30.0)))
        : Math.max(28, textRow.implicitHeight + 12)

    implicitWidth: shouldShow ? targetWidth : 0
    implicitHeight: isVertical ? (shouldShow ? targetVerticalHeight : 0) : BarStyleConfig.barHeight
    width: implicitWidth
    height: implicitHeight
    opacity: shouldShow ? 1.0 : 0.0
    visible: shouldShow || opacity > 0.005 || (isVertical ? height > 1 : width > 1)

    Behavior on width {
        enabled: !root.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Behavior on height {
        enabled: root.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
        height: root.isVertical ? parent.height : root.pillHeight
        radius: root.effectivePillStyle === "inline" ? 0 : (Math.min(width, height) / 2)
        color: {
            if (root.effectivePillStyle === "tinted") return Theme.tint(Theme.accent, 0.18)
            if (root.effectivePillStyle === "pill") return Theme.tint(Theme.text, 0.08)
            return "transparent"
        }
        border.width: root.effectivePillStyle === "inline" ? 0 : 1
        border.color: root.effectivePillStyle === "tinted"
            ? Theme.tint(Theme.accent, 0.35)
            : (root.effectivePillStyle === "pill" ? Theme.tint(Theme.text, 0.14) : "transparent")

        scale: root.shouldShow ? 1.0 : 0.94
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        // Modo vertical compacto (slider o icono)
        ColumnLayout {
            visible: root.isVertical
            anchors.centerIn: parent
            spacing: 4

            Image {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                source: {
                    if (root.effectiveType === "volume") {
                        if (OsdManager.muted || OsdManager.volume <= 0.0) return Theme.iconsPath + "audio-volume-muted.svg"
                        if (OsdManager.volume < 0.34) return Theme.iconsPath + "audio-volume-low.svg"
                        if (OsdManager.volume < 0.67) return Theme.iconsPath + "audio-volume-medium.svg"
                        return Theme.iconsPath + "audio-volume-high.svg"
                    }
                    if (root.effectiveType === "brightness") {
                        if (OsdManager.brightness < 0.25) return Theme.iconsPath + "brightness-empty.svg"
                        if (OsdManager.brightness < 0.70) return Theme.iconsPath + "brightness-medium.svg"
                        return Theme.iconsPath + "brightness-full.svg"
                    }
                    if (root.effectiveType === "bluetooth") return OsdManager.btDeviceIcon || (Theme.iconsPath + "bluetooth.svg")
                    if (root.effectiveType === "usb") return OsdManager.usbDeviceIcon || (Theme.iconsPath + "cable.svg")
                    return Theme.iconsPath + "keyboard.svg"
                }
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: (root.effectiveType === "volume" && OsdManager.muted) ? Theme.muted : Theme.accent
                }
            }

            Rectangle {
                visible: root.isSlider
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 5
                Layout.preferredHeight: 44
                radius: width / 2
                color: Theme.tint(Theme.text, 0.16)

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    radius: parent.radius
                    height: Math.max(0, Math.min(parent.height, Math.round(parent.height * root.sliderValue)))
                    color: (root.effectiveType === "volume" && OsdManager.muted) ? Theme.muted : Theme.accent
                }
            }
        }

        // Modo slider horizontal (Volumen / Brillo)
        RowLayout {
            id: sliderRow
            anchors.fill: parent
            anchors.leftMargin: root.effectivePillStyle === "inline" ? 4 : 10
            anchors.rightMargin: root.effectivePillStyle === "inline" ? 4 : 10
            spacing: 8
            visible: !root.isVertical && root.isSlider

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
                visible: root.showPercentage
                text: Math.round(root.sliderValue * 100) + "%"
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(Theme.fontSizeCaption * (BarStyleConfig.barHeight / 30.0)))
                font.bold: true
            }
        }

        // Modo texto horizontal (CapsLock / Keyboard Layout / Bluetooth / USB)
        RowLayout {
            id: textRow
            anchors.centerIn: parent
            spacing: 7
            visible: !root.isVertical && !root.isSlider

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
                Layout.maximumWidth: Math.max(60, root.cfgMaxWidth - 36)
            }
        }
    }
}
