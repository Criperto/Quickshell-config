import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    property string widgetId: ""
    property var widgetConfig: ({ idleMode: "workspaces", showMedia: true, showOsd: true, showRecording: true, showPrivacy: true })
    property bool isVertical: false
    property bool inBar: false
    property int hostCapsuleHeight: 0
    property bool useBarStyleParams: false
    property ShellScreen screenScopeData: null
    property var mainBarRef: null
    property var mediaRef: null
    property bool barVisibleToUser: true

    readonly property bool isBarVisible: (screenScopeData && screenScopeData.name)
        ? (BarStyleConfig.barVisibleByScreen[screenScopeData.name] !== undefined
            ? BarStyleConfig.barVisibleByScreen[screenScopeData.name]
            : (!BarStyleConfig.autoHide))
        : true

    readonly property bool osdActive: (!widgetConfig || widgetConfig.showOsd !== false) && OsdManager.active !== "" && isBarVisible
    readonly property bool recordingActive: (!widgetConfig || widgetConfig.showRecording !== false) && RecordingState.recording
    readonly property bool privacyActive: (!widgetConfig || widgetConfig.showPrivacy !== false) && PrivacyState.iconCount > 0
    readonly property bool mediaActive: (!widgetConfig || widgetConfig.showMedia !== false) && mediaRef !== null && mediaRef.player !== null
    readonly property bool isTargetMonitor: {
        if (!MediaPlayerState.targetScreen || !screenScopeData) return true
        try {
            return MediaPlayerState.targetScreen.name === screenScopeData.name
        } catch (e) {
            return true
        }
    }

    readonly property string activeMode: {
        if (osdActive) return "osd"
        if (recordingActive) return "recording"
        if (privacyActive) return "privacy"
        if (mediaActive) return "media"
        return "idle"
    }

    readonly property string _effBarStyle: (mainBarRef && mainBarRef.barEffectiveStyle !== undefined)
        ? mainBarRef.barEffectiveStyle
        : BarStyleConfig.effectiveBarStyle
    readonly property bool isBarIslandHost: useBarStyleParams || (inBar && _effBarStyle === "dynamic-island")
    readonly property int effectiveHostHeight: hostCapsuleHeight > 0
        ? hostCapsuleHeight
        : ((inBar && mainBarRef && mainBarRef._barContentThickness > 0 && (_effBarStyle === "dynamic-island" || _effBarStyle === "islands"))
            ? mainBarRef._barContentThickness
            : 0)

    readonly property string _rawIdleMode: (widgetConfig && widgetConfig.idleMode) ? widgetConfig.idleMode : "workspaces"
    readonly property string idleMode: (_rawIdleMode === "workspaces" && BarStyleConfig.hideWorkspaces) ? "compact" : _rawIdleMode

    readonly property int basePillH: (inBar && effectiveHostHeight > 0)
        ? effectiveHostHeight
        : Math.max(20, Math.round(BarStyleConfig.barHeight * (24.0 / 30.0)))
    readonly property int targetPillH: {
        if (!isVertical) return basePillH
        if (activeMode === "recording") return Math.max(48, Math.round(basePillH * 1.4))
        if (activeMode === "privacy") return Math.max(36, privacyRow.implicitHeight + 16)
        if (activeMode === "media") return Math.max(basePillH, Math.round(basePillH * 1.25))
        if (idleMode === "workspaces" && wsLoader.item) return Math.max(40, Math.ceil(wsLoader.item.height + 16))
        return Math.max(basePillH, 48)
    }

    readonly property int _hPad: Math.max(8, BarStyleConfig.barSidePadding)
    readonly property int targetPillW: {
        if (isVertical) return basePillH
        if (activeMode === "osd") {
            return (OsdManager.active === "volume" || OsdManager.active === "brightness")
                ? Math.max(150, Math.round(180 * (BarStyleConfig.barHeight / 30.0)))
                : Math.min(280, Math.max(115, Math.ceil(osdTextRow.implicitWidth + _hPad * 2)))
        }
        if (activeMode === "recording") {
            return Math.max(80, Math.ceil(recordingRow.implicitWidth + _hPad * 1.6))
        }
        if (activeMode === "privacy") {
            return Math.max(44, Math.ceil(privacyRow.implicitWidth + _hPad * 1.6))
        }
        if (activeMode === "media") {
            return Math.max(170, Math.round(175 * (BarStyleConfig.barHeight / 30.0)))
        }
        if (idleMode === "clock") {
            return Math.max(60, Math.ceil(idleClockText.implicitWidth + _hPad * 1.6))
        }
        if (idleMode === "compact") {
            return Math.max(70, Math.ceil(idleCompactRow.implicitWidth + _hPad * 1.6))
        }
        return wsLoader.item ? Math.max(48, Math.ceil(wsLoader.item.width + _hPad * 2)) : 96
    }

    implicitWidth: islandCapsule.width
    implicitHeight: isVertical ? islandCapsule.height : (effectiveHostHeight > 0 ? effectiveHostHeight : BarStyleConfig.barHeight)
    width: implicitWidth
    height: implicitHeight

    SystemClock {
        id: islandClock
        precision: SystemClock.Minutes
        enabled: root.activeMode === "idle" && (root.idleMode === "clock" || root.idleMode === "compact") && root.barVisibleToUser
    }

    ClippingRectangle {
        id: islandCapsule
        anchors.centerIn: parent
        width: root.targetPillW
        height: root.targetPillH

        HoverHandler {
            id: mediaHover
            enabled: root.activeMode === "media"
        }

        readonly property bool _hiddenByExpandedPlayer: root.isTargetMonitor
            && root.isBarIslandHost
            && MediaPlayerState.expandedFromDynamicIsland
            && (MediaPlayerState.isExpanded || (MediaPlayerState.isAnimating && !MediaPlayerState.closingPillRevealed && !MediaPlayerState.closingHandoff))
        opacity: _hiddenByExpandedPlayer ? 0.0 : 1.0
        layer.enabled: root.visible && opacity > 0.005 && opacity < 0.995

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && islandCapsule._hiddenByExpandedPlayer
            NumberAnimation {
                duration: 55
                easing.type: Easing.OutCubic
            }
        }

        radius: root.isBarIslandHost
            ? Math.min(Math.min(width, height) / 2, BarStyleConfig.effectiveIslandRadius)
            : (Math.min(width, height) / 2)

        color: {
            if (root.activeMode === "recording") {
                return RecordingState.paused ? Theme.paused : Theme.recording
            }
            if (root.activeMode === "privacy") {
                return PrivacyState.sshActive ? Theme.privacySsh : Theme.privacyCamMic
            }
            if (root.isBarIslandHost) {
                var darkSurface = (root.activeMode === "media" && mediaHover.hovered)
                    ? Theme.elevatedSurface(Theme.surface, 0.09, -0.04, 1.0)
                    : Theme.elevatedSurface(Theme.surface, 0.04, -0.10, 1.0)
                return Theme.tint(darkSurface, Math.max(0.78, BarStyleConfig.effectiveIslandOpacity))
            }
            return (root.activeMode === "media" && mediaHover.hovered)
                ? Theme.elevatedSurface(Theme.surface, 0.08, -0.02, 0.94)
                : Theme.tint(Theme.surface, 0.92)
        }

        readonly property color _baseBorderColor: (root.isBarIslandHost && BarStyleConfig.borderEnabled && mainBarRef && mainBarRef._borderColor1 !== undefined)
            ? mainBarRef._borderColor1
            : Theme.tint(Theme.text, 0.14)

        border.width: (root.activeMode === "recording" || root.activeMode === "privacy")
            ? 0
            : (root.isBarIslandHost
                ? (BarStyleConfig.borderEnabled ? BarStyleConfig.borderWidth : 1)
                : 1)
        border.color: (root.activeMode === "recording" || root.activeMode === "privacy")
            ? "transparent"
            : ((root.activeMode === "media" && mediaHover.hovered)
                ? (BarStyleConfig.borderEnabled ? Qt.tint(_baseBorderColor, Qt.rgba(1, 1, 1, 0.16)) : Theme.tint(Theme.text, 0.26))
                : _baseBorderColor)

        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 160 }
        }

        Behavior on radius {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        Behavior on width {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 11.0; damping: 0.78; mass: 1.0; epsilon: 0.5 }
        }

        Behavior on height {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 11.0; damping: 0.78; mass: 1.0; epsilon: 0.5 }
        }

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 180 }
        }

        // 1. ESTADO OSD
        Item {
            id: osdLayer
            anchors.fill: parent
            opacity: root.activeMode === "osd" ? 1.0 : 0.0
            visible: opacity > 0.005

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            readonly property bool isSlider: OsdManager.active === "volume" || OsdManager.active === "brightness"
            readonly property real sliderVal: OsdManager.active === "volume"
                ? Math.max(0, Math.min(1, OsdManager.volume))
                : (OsdManager.active === "brightness" ? Math.max(0, Math.min(1, OsdManager.brightness)) : 0)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8
                visible: osdLayer.isSlider

                Image {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    source: {
                        if (OsdManager.active === "volume") {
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
                        colorizationColor: (OsdManager.active === "volume" && OsdManager.muted) ? Theme.muted : Theme.accent
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 5
                    radius: height / 2
                    color: Theme.tint(Theme.text, 0.16)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        radius: parent.radius
                        width: Math.max(0, Math.min(parent.width, Math.round(parent.width * osdLayer.sliderVal)))
                        color: (OsdManager.active === "volume" && OsdManager.muted) ? Theme.muted : Theme.accent

                        Behavior on width {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                        }
                    }
                }

                Text {
                    text: Math.round(osdLayer.sliderVal * 100) + "%"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(Theme.fontSizeCaption * (BarStyleConfig.barHeight / 30.0)))
                    font.bold: true
                }
            }

            RowLayout {
                id: osdTextRow
                anchors.centerIn: parent
                spacing: 6
                visible: !osdLayer.isSlider

                Image {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    source: {
                        if (OsdManager.active === "bluetooth") return OsdManager.btDeviceIcon || (Theme.iconsPath + "bluetooth.svg")
                        if (OsdManager.active === "usb") return OsdManager.usbDeviceIcon || (Theme.iconsPath + "cable.svg")
                        return Theme.iconsPath + "keyboard.svg"
                    }
                    sourceSize: Qt.size(width, height)
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: (OsdManager.active === "capslock" && !OsdManager.capsOn) ? Theme.text : Theme.accent
                    }
                }

                Text {
                    text: {
                        if (OsdManager.active === "capslock") {
                            return OsdManager.capsOn
                                ? I18n.t("osd.capslock_on", "Caps Lock ON")
                                : I18n.t("osd.capslock_off", "Caps Lock OFF")
                        }
                        if (OsdManager.active === "kblayout") return OsdManager.translateLayout(OsdManager.currentLayout)
                        if (OsdManager.active === "bluetooth") return OsdManager.btText !== "" ? OsdManager.btText : "Bluetooth"
                        if (OsdManager.active === "usb") return OsdManager.usbText !== "" ? OsdManager.usbText : "USB"
                        return ""
                    }
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(10, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0)))
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.maximumWidth: 220
                }
            }
        }

        // 2. ESTADO GRABACIÓN
        Item {
            id: recordingLayer
            anchors.fill: parent
            opacity: root.activeMode === "recording" ? 1.0 : 0.0
            visible: opacity > 0.005

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            readonly property color fgColor: Theme.textOn(islandCapsule.color)

            Row {
                id: recordingRow
                anchors.centerIn: parent
                spacing: 6

                Rectangle {
                    id: recDot
                    width: Math.max(6, Math.round(islandCapsule.height * 0.36))
                    height: width
                    radius: width / 2
                    color: recordingLayer.fgColor
                    anchors.verticalCenter: parent.verticalCenter

                    SequentialAnimation on opacity {
                        running: root.activeMode === "recording"
                            && !RecordingState.paused
                            && recDot.visible
                            && (recDot.Window.window ? recDot.Window.window.visible : false)
                            && root.barVisibleToUser
                            && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.25; duration: 500 }
                        NumberAnimation { to: 1.0; duration: 500 }
                        onStopped: recDot.opacity = 1.0
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: RecordingState.elapsedFormatted
                    color: recordingLayer.fgColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(Theme.fontSizeCaption, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0)))
                    font.bold: true
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: SidePanelConfig.openWithSubmenu("recording")
            }
        }

        // 3. ESTADO PRIVACIDAD
        Item {
            id: privacyLayer
            anchors.fill: parent
            opacity: root.activeMode === "privacy" ? 1.0 : 0.0
            visible: opacity > 0.005

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            readonly property color fgColor: Theme.textOn(islandCapsule.color)
            readonly property int iconSize: Math.max(10, Math.round(islandCapsule.height * 0.60))

            Row {
                id: privacyRow
                anchors.centerIn: parent
                spacing: 5

                Repeater {
                    model: 4
                    delegate: Image {
                        required property int index
                        visible: index === 0 ? PrivacyState.cameraActive
                            : (index === 1 ? PrivacyState.micActive
                            : (index === 2 ? PrivacyState.castActive : PrivacyState.sshActive))
                        width: privacyLayer.iconSize
                        height: privacyLayer.iconSize
                        source: Theme.iconsPath + (index === 0 ? "camera.svg"
                            : (index === 1 ? "microphone.svg"
                            : (index === 2 ? "cast.svg" : "terminal.svg")))
                        sourceSize: Qt.size(width, height)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: privacyLayer.fgColor
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: SidePanelConfig.openWithSubmenu("privacy")
            }
        }

        // 4. ESTADO MULTIMEDIA
        Item {
            id: mediaLayer
            anchors.fill: parent
            opacity: root.activeMode === "media" ? 1.0 : 0.0
            visible: opacity > 0.005

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            readonly property MprisPlayer player: (root.mediaRef && root.mediaRef.player) ? root.mediaRef.player : null
            readonly property bool hasCover: root.mediaRef ? root.mediaRef.hasCover : false
            readonly property bool isPlaying: player !== null && player.playbackState === MprisPlaybackState.Playing

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: MediaPlayerState.toggle(islandCapsule, root.screenScopeData, QsWindow.window || root.mainBarRef, root.isBarIslandHost)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: root.isVertical ? 4 : 6
                anchors.rightMargin: root.isVertical ? 4 : 8
                spacing: 6

                ClippingRectangle {
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
                    Layout.preferredWidth: root.isVertical
                        ? Math.max(16, islandCapsule.width - 8)
                        : Math.max(16, islandCapsule.height - 8)
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: width / 2
                    color: Theme.tint(Theme.text, 0.14)

                    Image {
                        anchors.fill: parent
                        source: (mediaLayer.hasCover && mediaLayer.player) ? (mediaLayer.player.trackArtUrl || "") : ""
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        asynchronous: true
                        cache: false
                        sourceSize: Qt.size(64, 64)
                        visible: mediaLayer.hasCover
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 11
                        height: 11
                        visible: !mediaLayer.hasCover
                        source: Theme.iconsPath + "library-music.svg"
                        sourceSize: Qt.size(width, height)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.text
                        }
                    }
                }

                Text {
                    visible: !root.isVertical
                    Layout.fillWidth: true
                    text: {
                        if (!mediaLayer.player) return ""
                        return mediaLayer.player.trackTitle || mediaLayer.player.trackArtist || mediaLayer.player.identity || ""
                    }
                    color: Theme.text
                    font.family: Theme.fontFamilyRounded
                    font.pixelSize: Math.max(10, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0)))
                    font.bold: true
                    elide: Text.ElideRight
                }
            }
        }

        // 5. ESTADO IDLE
        Item {
            id: idleLayer
            anchors.fill: parent
            opacity: root.activeMode === "idle" ? 1.0 : 0.0
            visible: opacity > 0.005

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            // 5a. Clock
            Text {
                id: idleClockText
                anchors.centerIn: parent
                visible: root.idleMode === "clock"
                text: Qt.formatDateTime(islandClock.date, "hh:mm")
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(10, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0)))
                font.bold: true

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: SidePanelConfig.openWithSubmenu("calendar")
                }
            }

            // 5b. Compact
            Row {
                id: idleCompactRow
                anchors.centerIn: parent
                spacing: 6
                visible: root.idleMode === "compact"

                Image {
                    width: 13
                    height: 13
                    anchors.verticalCenter: parent.verticalCenter
                    source: Theme.iconsPath + "CripertoShell.svg"
                    sourceSize: Qt.size(width, height)
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(islandClock.date, "hh:mm")
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(10, Math.round(Theme.fontSizeCaption * (BarStyleConfig.barHeight / 30.0)))
                    font.bold: true
                }
            }

            // 5c. Workspaces embebidos
            Loader {
                id: wsLoader
                anchors.centerIn: parent
                active: root.idleMode === "workspaces"
                visible: root.idleMode === "workspaces"
                sourceComponent: Component {
                    WorkspacesWidget {
                        inBar: true
                        enableOsdMorph: false
                        isVertical: root.isVertical
                        screenScopeData: root.screenScopeData
                        mainBarRef: root.mainBarRef
                    }
                }
                onLoaded: {
                    if (item && "enableOsdMorph" in item) {
                        item.enableOsdMorph = false
                    }
                }
            }
        }
    }

    function updateTrackedCoords() {
        if (root.isBarIslandHost && islandCapsule.width > 0 && islandCapsule.height > 0) {
            MediaPlayerState.registerPillSource(islandCapsule, root.screenScopeData, QsWindow.window || root.mainBarRef, true)
            MediaPlayerState.updateTrackedPillCoords(islandCapsule, root.screenScopeData, QsWindow.window || root.mainBarRef, true)
        }
    }

    onIsBarIslandHostChanged: {
        if (!isBarIslandHost) {
            MediaPlayerState.unregisterPillSource(islandCapsule, root.screenScopeData, true)
        } else {
            Qt.callLater(updateTrackedCoords)
        }
    }
    Component.onCompleted: Qt.callLater(updateTrackedCoords)
    Component.onDestruction: MediaPlayerState.unregisterPillSource(islandCapsule, root.screenScopeData, true)
    onActiveModeChanged: Qt.callLater(updateTrackedCoords)
    onXChanged: Qt.callLater(updateTrackedCoords)
    onYChanged: Qt.callLater(updateTrackedCoords)
    onWidthChanged: Qt.callLater(updateTrackedCoords)
    onHeightChanged: Qt.callLater(updateTrackedCoords)
}
