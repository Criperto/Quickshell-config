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
    property ShellScreen screenScopeData: null
    property var mainBarRef: null
    property var mediaRef: null
    property bool barVisibleToUser: true

    readonly property bool isBarVisible: (screenScopeData && screenScopeData.name)
        ? (BarStyleConfig.barVisibleByScreen[screenScopeData.name] !== undefined
            ? BarStyleConfig.barVisibleByScreen[screenScopeData.name]
            : (!BarStyleConfig.autoHide))
        : true

    readonly property bool osdActive: widgetConfig.showOsd !== false && OsdManager.active !== "" && isBarVisible
    readonly property bool recordingActive: widgetConfig.showRecording !== false && RecordingState.recording
    readonly property bool privacyActive: widgetConfig.showPrivacy !== false && PrivacyState.iconCount > 0
    readonly property bool mediaActive: widgetConfig.showMedia !== false && mediaRef !== null && mediaRef.player !== null

    readonly property string activeMode: {
        if (osdActive) return "osd"
        if (recordingActive) return "recording"
        if (privacyActive) return "privacy"
        if (mediaActive) return "media"
        return "idle"
    }

    readonly property string idleMode: (widgetConfig && widgetConfig.idleMode) ? widgetConfig.idleMode : "workspaces"

    readonly property int basePillH: Math.max(18, Math.round(BarStyleConfig.barHeight * (22.0 / 30.0)))
    readonly property int targetPillH: basePillH

    readonly property int targetPillW: {
        if (activeMode === "osd") {
            return (OsdManager.active === "volume" || OsdManager.active === "brightness")
                ? Math.max(145, Math.round(170 * (BarStyleConfig.barHeight / 30.0)))
                : Math.min(280, Math.max(110, Math.ceil(osdTextRow.implicitWidth + 24)))
        }
        if (activeMode === "recording") {
            return Math.max(76, Math.ceil(recordingRow.implicitWidth + 20))
        }
        if (activeMode === "privacy") {
            return Math.max(40, Math.ceil(privacyRow.implicitWidth + 20))
        }
        if (activeMode === "media") {
            var baseW = mediaHover.hovered ? 210 : 155
            return Math.max(baseW, Math.round(baseW * (BarStyleConfig.barHeight / 30.0)))
        }
        if (idleMode === "clock") {
            return Math.max(58, Math.ceil(idleClockText.implicitWidth + 20))
        }
        if (idleMode === "compact") {
            return Math.max(66, Math.ceil(idleCompactRow.implicitWidth + 20))
        }
        // workspaces
        return wsLoader.item ? Math.max(44, Math.ceil(wsLoader.item.width + 18)) : 90
    }

    width: islandCapsule.width
    height: BarStyleConfig.barHeight

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

    SystemClock {
        id: islandClock
        precision: SystemClock.Minutes
        running: root.activeMode === "idle" && (root.idleMode === "clock" || root.idleMode === "compact")
    }

    HoverHandler {
        id: mediaHover
    }

    ClippingRectangle {
        id: islandCapsule
        anchors.centerIn: parent
        width: root.targetPillW
        height: root.targetPillH
        radius: height / 2

        color: {
            if (root.activeMode === "recording") {
                return RecordingState.paused ? Theme.paused : Theme.recording
            }
            if (root.activeMode === "privacy") {
                return PrivacyState.sshActive ? Theme.privacySsh : Theme.privacyCamMic
            }
            return Theme.tint(Theme.surface, 0.92)
        }

        border.width: 1
        border.color: (root.activeMode === "recording" || root.activeMode === "privacy")
            ? "transparent"
            : Theme.tint(Theme.text, 0.14)

        Behavior on width {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 0.5 }
        }

        Behavior on height {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 0.5 }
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
                onClicked: MediaPlayerState.toggle(islandCapsule, root.screenScopeData, QsWindow.window)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 4
                anchors.rightMargin: 6
                spacing: 6

                ClippingRectangle {
                    Layout.preferredWidth: Math.max(14, islandCapsule.height - 6)
                    Layout.preferredHeight: Math.max(14, islandCapsule.height - 6)
                    radius: width / 2
                    color: Theme.tint(Theme.text, 0.14)

                    Image {
                        anchors.fill: parent
                        source: mediaLayer.hasCover ? (mediaLayer.player.trackArtUrl || "") : ""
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

                // Botones prev / play-pause / next al hover
                Row {
                    spacing: 2
                    visible: mediaHover.hovered && mediaLayer.player !== null

                    MediaIconButton {
                        width: 18
                        height: 18
                        iconSize: 11
                        sourceSize: Qt.size(22, 22)
                        iconSource: Theme.iconsPath + "skip-back.svg"
                        enabled: mediaLayer.player !== null && mediaLayer.player.canGoPrevious
                        effectEnabled: mediaLayer.visible
                        onClicked: if (mediaLayer.player && mediaLayer.player.canGoPrevious) mediaLayer.player.previous()
                    }

                    MediaIconButton {
                        width: 18
                        height: 18
                        iconSize: 11
                        sourceSize: Qt.size(22, 22)
                        iconSource: Theme.iconsPath + (mediaLayer.isPlaying ? "pause.svg" : "play.svg")
                        enabled: mediaLayer.player !== null
                        effectEnabled: mediaLayer.visible
                        onClicked: if (mediaLayer.player) mediaLayer.player.togglePlaying()
                    }

                    MediaIconButton {
                        width: 18
                        height: 18
                        iconSize: 11
                        sourceSize: Qt.size(22, 22)
                        iconSource: Theme.iconsPath + "skip-forward.svg"
                        enabled: mediaLayer.player !== null && mediaLayer.player.canGoNext
                        effectEnabled: mediaLayer.visible
                        onClicked: if (mediaLayer.player && mediaLayer.player.canGoNext) mediaLayer.player.next()
                    }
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
}
