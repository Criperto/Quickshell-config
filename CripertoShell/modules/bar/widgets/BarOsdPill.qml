import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Pipewire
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

    readonly property int _effBarHeight: (mainBarRef && mainBarRef._effHeight > 0) ? mainBarRef._effHeight : BarStyleConfig.barHeight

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

    readonly property string _rawStyle: (widgetConfig && widgetConfig.visualMode)
        ? String(widgetConfig.visualMode)
        : ((widgetConfig && widgetConfig.pillStyle)
            ? String(widgetConfig.pillStyle)
            : (inBar ? "workspaces_morph" : "inherit"))
    readonly property string effectiveStyle: (_rawStyle === "inherit") ? BarStyleConfig.barOsdStyle : _rawStyle
    readonly property bool isMorphStyle: effectiveStyle === "workspaces_morph"

    readonly property bool showPercentage: !widgetConfig || widgetConfig.showPercentage !== false
    readonly property int cfgSliderWidth: (widgetConfig && widgetConfig.sliderWidth !== undefined)
        ? Math.max(120, Math.min(300, Number(widgetConfig.sliderWidth) || 200))
        : 200
    readonly property int cfgMaxWidth: (widgetConfig && widgetConfig.maxWidth !== undefined)
        ? Math.max(120, Number(widgetConfig.maxWidth) || 240)
        : 240

    readonly property bool isSlider: effectiveType === "volume" || effectiveType === "brightness"
    readonly property real sliderValue: effectiveType === "volume"
        ? Math.max(0, Math.min(1, OsdManager.volume))
        : (effectiveType === "brightness" ? Math.max(0, Math.min(1, OsdManager.brightness)) : 0)

    readonly property int morphTrackHeight: Math.max(14, Math.round(root._effBarHeight * (20.0 / 30.0)))
    readonly property int pillHeight: (isMorphStyle || effectiveStyle === "inline")
        ? root._effBarHeight
        : Math.max(16, Math.round(root._effBarHeight * (22.0 / 30.0)))

    readonly property int targetWidth: {
        if (isVertical) return root._effBarHeight
        if (isMorphStyle) {
            if (isSlider) {
                var pctPart = showPercentage ? (8 + Math.ceil(morphPercentLabel.implicitWidth)) : 0
                return 18 + 8 + cfgSliderWidth + pctPart
            }
            return Math.min(cfgMaxWidth, Math.max(84, Math.ceil(textRow.implicitWidth + 12)))
        }
        if (isSlider) {
            return Math.max(120, cfgSliderWidth)
        }
        return Math.min(cfgMaxWidth, Math.max(84, Math.ceil(textRow.implicitWidth + (effectiveStyle === "inline" ? 10 : 22))))
    }
    readonly property int targetVerticalHeight: isSlider
        ? Math.max(76, Math.round(90 * (root._effBarHeight / 30.0)))
        : Math.max(28, verticalCol.implicitHeight + 12)

    width: isVertical ? root._effBarHeight : (shouldShow ? targetWidth : 0)
    height: isVertical ? (shouldShow ? targetVerticalHeight : 0) : root._effBarHeight
    implicitWidth: width
    implicitHeight: height
    clip: true
    opacity: shouldShow ? 1.0 : 0.0
    visible: shouldShow || opacity > 0.005 || (isVertical ? height > 0.5 : width > 0.5)

    Behavior on width {
        enabled: !root.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.5 }
    }

    Behavior on height {
        enabled: root.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.5 }
    }

    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    // ── Interacción compartida de Slider (Volumen / Brillo) ──
    property int _lastSentBrightness: -1
    property int _pendingBrightness: -1
    property int _pendingGammaPct: -1
    property bool _brightnessDepPrompted: false
    property double _lastBrightnessPromptMs: 0

    function _ensureBrightnessctl() {
        if (typeof DependencyService !== "undefined" && !DependencyService.has("brightnessctl")) {
            var now = Date.now()
            if (!_brightnessDepPrompted && (now - _lastBrightnessPromptMs > 1000)) {
                _brightnessDepPrompted = true
                _lastBrightnessPromptMs = now
                DependencyService.require("brightnessctl", "Brightness")
            }
            return false
        }
        return true
    }

    Timer {
        id: brightnessThrottleTimer
        interval: 35
        repeat: false
        onTriggered: {
            var pct = root._pendingBrightness
            if (pct >= 0 && pct !== root._lastSentBrightness) {
                if (!root._ensureBrightnessctl()) return
                root._lastSentBrightness = pct
                Quickshell.execDetached(["brightnessctl", "set", pct + "%"])
            }
        }
    }

    Timer {
        id: gammaPersistDebounce
        interval: 300
        repeat: false
        onTriggered: {
            if (root._pendingGammaPct >= 0) {
                DisplaysState.persistGamma(root._pendingGammaPct)
                root._pendingGammaPct = -1
            }
        }
    }

    Component.onDestruction: {
        brightnessThrottleTimer.stop()
        if (gammaPersistDebounce.running && _pendingGammaPct >= 0) {
            gammaPersistDebounce.stop()
            DisplaysState.persistGamma(_pendingGammaPct)
            _pendingGammaPct = -1
        }
    }

    function sendBrightnessThrottled(pct) {
        if (!_ensureBrightnessctl()) return
        if (pct === _lastSentBrightness) return
        _pendingBrightness = pct
        if (!brightnessThrottleTimer.running) {
            _lastSentBrightness = pct
            Quickshell.execDetached(["brightnessctl", "set", pct + "%"])
            brightnessThrottleTimer.start()
        }
    }

    function commitBrightness(pct) {
        brightnessThrottleTimer.stop()
        if (!_ensureBrightnessctl()) return
        _pendingBrightness = pct
        if (pct !== _lastSentBrightness) {
            _lastSentBrightness = pct
            Quickshell.execDetached(["brightnessctl", "set", pct + "%"])
        }
    }

    function applySliderFraction(frac) {
        var clamped = Math.max(0.0, Math.min(1.0, frac))
        var t = root.effectiveType
        if (t === "volume") {
            var sink = Pipewire.defaultAudioSink
            if (sink && sink.audio) {
                sink.audio.volume = AudioConfig.clampVolume(clamped)
            }
        } else if (t === "brightness") {
            var pct = Math.round(clamped * 100)
            if (OsdManager.hasPhysicalBacklight) {
                sendBrightnessThrottled(pct)
            } else {
                DisplaysState.updateGammaLive(pct)
            }
        }
        OsdManager.show(t)
    }

    function releaseSliderFraction(frac) {
        if (root.effectiveType === "brightness") {
            var clamped = Math.max(0.0, Math.min(1.0, frac))
            var pct = Math.round(clamped * 100)
            if (OsdManager.hasPhysicalBacklight) {
                commitBrightness(pct)
            } else {
                gammaPersistDebounce.stop()
                _pendingGammaPct = -1
                DisplaysState.persistGamma(pct)
            }
        }
        _brightnessDepPrompted = false
    }

    function handleSliderWheel(wheel, pressed) {
        if (wheel.angleDelta.y === 0) {
            wheel.accepted = false
            return
        }
        var t = root.effectiveType
        if (t === "volume") {
            var step = AudioConfig.scrollStep / 100.0
            var sink = Pipewire.defaultAudioSink
            if (sink && sink.audio) {
                var delta = (wheel.angleDelta.y > 0) ? step : -step
                sink.audio.volume = AudioConfig.clampVolume(sink.audio.volume + delta)
            } else {
                wheel.accepted = false
                return
            }
        } else if (t === "brightness") {
            var curB = OsdManager.brightness
            var nextB = (wheel.angleDelta.y > 0)
                ? Math.min(1.0, curB + 0.05)
                : Math.max(0.05, curB - 0.05)
            var pct = Math.round(nextB * 100)
            if (OsdManager.hasPhysicalBacklight) {
                if (!pressed) _brightnessDepPrompted = false
                sendBrightnessThrottled(pct)
            } else {
                DisplaysState.updateGammaLive(pct)
                _pendingGammaPct = pct
                gammaPersistDebounce.restart()
            }
        } else {
            wheel.accepted = false
            return
        }
        OsdManager.show(t)
    }

    Rectangle {
        id: pillBg
        anchors.centerIn: parent
        width: parent.width
        height: root.isVertical ? parent.height : root.pillHeight
        clip: true
        antialiasing: true
        radius: (root.isMorphStyle || root.effectiveStyle === "inline") ? 0 : (Math.min(width, height) / 2)
        color: {
            if (root.isMorphStyle || root.effectiveStyle === "inline") return "transparent"
            if (root.effectiveStyle === "tinted") return Theme.tint(Theme.accent, 0.18)
            if (root.effectiveStyle === "pill") return Theme.tint(Theme.text, 0.08)
            return "transparent"
        }
        border.width: (root.isMorphStyle || root.effectiveStyle === "inline") ? 0 : 1
        border.color: root.effectiveStyle === "tinted"
            ? Theme.tint(Theme.accent, 0.35)
            : (root.effectiveStyle === "pill" ? Theme.tint(Theme.text, 0.14) : "transparent")

        scale: root.isMorphStyle ? 1.0 : (root.shouldShow ? 1.0 : 0.94)
        Behavior on scale {
            enabled: !root.isMorphStyle && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        // Modo vertical compacto (slider o icono)
        ColumnLayout {
            id: verticalCol
            visible: root.isVertical
            anchors.centerIn: parent
            spacing: 4

            Image {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                source: {
                    if (root.effectiveType === "volume") return OsdManager.volumeIconSource()
                    if (root.effectiveType === "brightness") return OsdManager.brightnessIconSource()
                    if (root.effectiveType === "bluetooth") return OsdManager.btDeviceIcon || (Theme.iconsPath + "bluetooth.svg")
                    if (root.effectiveType === "usb") return OsdManager.usbDeviceIcon || (Theme.iconsPath + "cable.svg")
                    return Theme.iconsPath + "keyboard.svg"
                }
                sourceSize: Qt.size(14, 14)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: (root.effectiveType === "volume" && OsdManager.muted)
                        ? Theme.muted
                        : (root.isMorphStyle ? Theme.color9 : Theme.accent)
                }
            }

            Rectangle {
                visible: root.isSlider
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 5
                Layout.preferredHeight: 44
                radius: width / 2
                color: root.isMorphStyle ? Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.20) : Theme.tint(Theme.text, 0.16)

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    radius: parent.radius
                    height: Math.max(0, Math.min(parent.height, Math.round(parent.height * root.sliderValue)))
                    color: (root.effectiveType === "volume" && OsdManager.muted && !root.isMorphStyle)
                        ? Theme.muted
                        : (root.isMorphStyle ? Theme.color9 : Theme.accent)
                }
            }
        }

        // Modo slider horizontal Estilo Morph (estética exacta de WorkspacesWidget)
        RowLayout {
            id: morphSliderRow
            anchors.centerIn: parent
            width: root.targetWidth
            spacing: 8
            visible: !root.isVertical && root.isSlider && root.isMorphStyle

            Image {
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                source: root.effectiveType === "volume"
                    ? OsdManager.volumeIconSource()
                    : (root.effectiveType === "brightness" ? OsdManager.brightnessIconSource() : "")
                sourceSize: Qt.size(18, 18)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.color9
                }
            }

            Rectangle {
                id: morphTrack
                Layout.preferredWidth: root.cfgSliderWidth
                Layout.preferredHeight: root.morphTrackHeight
                radius: height / 2
                color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.20)

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    radius: parent.radius
                    width: Math.max(0, Math.min(parent.width, Math.round(parent.width * root.sliderValue)))
                    color: Theme.color9
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.topMargin: -Math.max(0, Math.round((root._effBarHeight - root.morphTrackHeight) / 2))
                    anchors.bottomMargin: -Math.max(0, Math.round((root._effBarHeight - root.morphTrackHeight) / 2))
                    enabled: root.shouldShow && root.isSlider && root.isMorphStyle && !root.isVertical
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true

                    onPressed: mouse => {
                        root._brightnessDepPrompted = false
                        root._lastBrightnessPromptMs = 0
                        root.applySliderFraction(mouse.x / Math.max(1, morphTrack.width))
                    }
                    onPositionChanged: mouse => {
                        if (pressed) root.applySliderFraction(mouse.x / Math.max(1, morphTrack.width))
                    }
                    onReleased: mouse => {
                        root.releaseSliderFraction(mouse.x / Math.max(1, morphTrack.width))
                    }
                    onCanceled: {
                        root._brightnessDepPrompted = false
                    }
                    onWheel: wheel => {
                        root.handleSliderWheel(wheel, pressed)
                    }
                }
            }

            Text {
                id: morphPercentLabel
                visible: root.showPercentage
                text: Math.round(root.sliderValue * 100) + "%"
                color: Theme.color9
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(root.morphTrackHeight * 0.65))
                font.bold: true
                verticalAlignment: Text.AlignVCenter
            }
        }

        // Modo slider horizontal (inline / pill / tinted)
        RowLayout {
            id: sliderRow
            anchors.centerIn: parent
            width: Math.max(40, root.targetWidth - (root.effectiveStyle === "inline" ? 8 : 20))
            height: parent.height
            spacing: 8
            visible: !root.isVertical && root.isSlider && !root.isMorphStyle

            Image {
                id: sliderIcon
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                source: root.effectiveType === "volume"
                    ? OsdManager.volumeIconSource()
                    : (root.effectiveType === "brightness" ? OsdManager.brightnessIconSource() : "")
                sourceSize: Qt.size(14, 14)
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

                MouseArea {
                    anchors.fill: parent
                    anchors.topMargin: -Math.max(4, Math.round((root._effBarHeight - track.height) / 2))
                    anchors.bottomMargin: -Math.max(4, Math.round((root._effBarHeight - track.height) / 2))
                    enabled: root.shouldShow && root.isSlider && !root.isMorphStyle && !root.isVertical
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true

                    onPressed: mouse => {
                        root._brightnessDepPrompted = false
                        root._lastBrightnessPromptMs = 0
                        root.applySliderFraction(mouse.x / Math.max(1, track.width))
                    }
                    onPositionChanged: mouse => {
                        if (pressed) root.applySliderFraction(mouse.x / Math.max(1, track.width))
                    }
                    onReleased: mouse => {
                        root.releaseSliderFraction(mouse.x / Math.max(1, track.width))
                    }
                    onCanceled: {
                        root._brightnessDepPrompted = false
                    }
                    onWheel: wheel => {
                        root.handleSliderWheel(wheel, pressed)
                    }
                }
            }

            Text {
                visible: root.showPercentage
                text: Math.round(root.sliderValue * 100) + "%"
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(Theme.fontSizeCaption * (root._effBarHeight / 30.0)))
                font.bold: true
            }
        }

        // Modo texto horizontal (CapsLock / Keyboard Layout / Bluetooth / USB)
        RowLayout {
            id: textRow
            anchors.centerIn: parent
            spacing: 8
            visible: !root.isVertical && !root.isSlider

            Image {
                Layout.preferredWidth: root.isMorphStyle ? 16 : 14
                Layout.preferredHeight: root.isMorphStyle ? 16 : 14
                source: {
                    if (root.effectiveType === "bluetooth") return OsdManager.btDeviceIcon || (Theme.iconsPath + "bluetooth.svg")
                    if (root.effectiveType === "usb") return OsdManager.usbDeviceIcon || (Theme.iconsPath + "cable.svg")
                    return Theme.iconsPath + "keyboard.svg"
                }
                sourceSize: root.isMorphStyle ? Qt.size(16, 16) : Qt.size(14, 14)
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
                font.pixelSize: root.isMorphStyle
                    ? Math.max(10, Math.round(root.morphTrackHeight * 0.65))
                    : Math.max(10, Math.round(Theme.fontSizeBodySecondary * (root._effBarHeight / 30.0)))
                font.bold: true
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
                Layout.maximumWidth: Math.max(60, root.cfgMaxWidth - ((root.effectiveType === "bluetooth" || root.effectiveType === "usb") ? 60 : 36))
            }

            Image {
                visible: root.effectiveType === "bluetooth" || root.effectiveType === "usb"
                Layout.preferredWidth: root.isMorphStyle ? 16 : 14
                Layout.preferredHeight: root.isMorphStyle ? 16 : 14
                source: {
                    if (root.effectiveType === "bluetooth") {
                        return Theme.iconsPath + (OsdManager.btConnected ? "bluetooth.svg" : "bluetooth-off.svg")
                    }
                    if (root.effectiveType === "usb") {
                        return Theme.iconsPath + (OsdManager.usbConnected ? "usb.svg" : "usb-off.svg")
                    }
                    return ""
                }
                sourceSize: root.isMorphStyle ? Qt.size(16, 16) : Qt.size(14, 14)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: {
                        if (root.effectiveType === "bluetooth") return OsdManager.btConnected ? Theme.accent : Theme.muted
                        if (root.effectiveType === "usb") return OsdManager.usbConnected ? Theme.accent : Theme.muted
                        return Theme.muted
                    }
                }
            }
        }
    }
}
