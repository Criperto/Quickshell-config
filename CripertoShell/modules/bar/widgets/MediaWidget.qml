import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Widgets
import CripertoShell 1.0
Item {
    id: root

    property var widgetConfig: ({})
    property bool isVertical: false
    property bool inBar: false
    property ShellScreen screenScopeData: null
    property var mediaRef: null

    readonly property int cfgPillWidth: (widgetConfig && widgetConfig.pillWidth !== undefined) ? Number(widgetConfig.pillWidth) : 150
    readonly property bool showCover: !widgetConfig || widgetConfig.showCover !== false
    readonly property bool showArtist: !widgetConfig || widgetConfig.showArtist !== false
    readonly property var activePlayer: (mediaRef && mediaRef.player) ? mediaRef.player : null
    readonly property bool activeHasCover: Boolean(mediaRef && mediaRef.hasCover)

    readonly property int pillTargetWidth: isVertical
        ? Math.max(18, Math.round(BarStyleConfig.barHeight * (24.0 / 30.0)))
        : Math.max(100, Math.round(cfgPillWidth * (BarStyleConfig.barHeight / 30.0)))
    readonly property bool isTargetMonitor: {
        if (!MediaPlayerState.targetScreen || !screenScopeData) return true
        try {
            return MediaPlayerState.targetScreen.name === screenScopeData.name
        } catch (e) {
            return true
        }
    }

    implicitWidth: activePlayer !== null ? pillTargetWidth : 0
    implicitHeight: isVertical ? (activePlayer !== null ? pillTargetWidth : 0) : BarStyleConfig.barHeight
    width: implicitWidth
    height: implicitHeight
    clip: false

    Behavior on width {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 220; easing.type: Easing.InOutQuad }
    }

    ClippingRectangle {
        id: mediaPill
        width:                  parent.width
        height:                 root.isVertical ? parent.width : Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
        anchors.centerIn:       parent
        radius:                 root.isVertical ? Math.min(height / 2, Theme.radiusSm) : (height / 2)
        color:                  "transparent"

        opacity: (root.isTargetMonitor && (MediaPlayerState.isExpanded || MediaPlayerState.isAnimating)) ? 0.0 : 1.0

        Image {
            id: pillCoverImg
            anchors.fill:  parent
            source:        (root.showCover && root.activeHasCover && root.activePlayer) ? (root.activePlayer.trackArtUrl || "") : ""
            fillMode:      Image.PreserveAspectCrop
            smooth:        true
            asynchronous:  true
            cache:         false
            sourceSize:    Qt.size(200, 200)
            visible:       root.showCover && root.activeHasCover
        }

        Rectangle {
            anchors.fill: parent
            color:        Qt.hsva(
                                Theme.surface.hsvHue,
                                Math.min(1.0, Theme.surface.hsvSaturation),
                                Math.min(1.0, Theme.surface.hsvValue + 0.2),
                                1.0
                            )
            visible:      !root.showCover || !root.activeHasCover
        }

        Image {
            anchors.centerIn: parent
            width: Math.max(12, Math.round(parent.width * 0.6))
            height: width
            source: Theme.iconsPath + "library-music.svg"
            sourceSize: Qt.size(width, height)
            visible: root.isVertical && (!root.showCover || !root.activeHasCover)
            layer.enabled: visible
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.text
            }
        }

        MediaCoverBackdrop {
            anchors.fill: parent
            visible: root.showCover && root.activeHasCover
            showDim: true
            animateDim: true
        }

        readonly property bool _barVisible: root.visible && (Window.window ? Window.window.visible : true)
        on_BarVisibleChanged: {
            if (!_barVisible) trackChangeScrollTimer.stop()
        }

        Timer {
            id: trackChangeScrollTimer
            interval: 7000
            repeat: false
        }

        MenuMarqueeText {
            id: pillTextClip
            visible: !root.isVertical
            anchors {
                left:           parent.left
                right:          parent.right
                verticalCenter: parent.verticalCenter
                leftMargin:     9
                rightMargin:    9
            }
            height: implicitHeight
            text: {
                var p = root.activePlayer
                var t = p ? (p.trackTitle || "") : ""
                var a = (root.showArtist && p) ? (p.trackArtist || "") : ""
                if (t && a) return t + ": " + a
                return t || a || (p ? (p.identity || "") : "")
            }
            color: Theme.text
            fontFamily: Theme.fontFamilyRounded
            pixelSize: Math.max(9, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0)))
            active: !root.isVertical && mediaPill._barVisible && (pillMouseArea.containsMouse || trackChangeScrollTimer.running) && !MediaPlayerState.isExpanded && !MediaPlayerState.isAnimating
            pauseDuration: 1500
            msPerPx: 14
            minDuration: 0
            onTextChanged: if (mediaPill._barVisible) trackChangeScrollTimer.restart()
        }
    }

    MouseArea {
        id:           pillMouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        onClicked:    MediaPlayerState.toggle(mediaPill, screenScopeData, QsWindow.window)
    }

    function updatePillCoords() {
        if (mediaPill && root.width > 0 && !MediaPlayerState.isExpanded && !MediaPlayerState.isAnimating) {
            if (MediaPlayerState.targetScreen !== null && !root.isTargetMonitor) {
                return
            }
            var pos = mediaPill.mapToItem(null, 0, 0)
            var screenX = pos.x
            var screenY = pos.y
            var barWindow = QsWindow.window

            if (barWindow) {
                var topMargin = (barWindow.WlrLayershell && barWindow.WlrLayershell.margins)
                    ? (barWindow.WlrLayershell.margins.top || 0) : 0
                var botMargin = (barWindow.WlrLayershell && barWindow.WlrLayershell.margins)
                    ? (barWindow.WlrLayershell.margins.bottom || 0) : 0

                if (BarStyleConfig.barAtBottom) {
                    var scr = screenScopeData || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
                    var scrH = scr ? scr.height : 1080
                    screenY = scrH - barWindow.height - botMargin + pos.y
                } else {
                    screenY = pos.y + topMargin
                }
            }

            if (screenX > 0 || screenY > 0) {
                MediaPlayerState.pillX = screenX
                MediaPlayerState.pillY = screenY
                MediaPlayerState.pillW = mediaPill.width
                MediaPlayerState.pillH = mediaPill.height
                MediaPlayerState.pillRadius = mediaPill.radius !== undefined ? mediaPill.radius : (mediaPill.height / 2)
            }
        }
    }

    Component.onCompleted: Qt.callLater(updatePillCoords)
    onWidthChanged: Qt.callLater(updatePillCoords)
    onHeightChanged: Qt.callLater(updatePillCoords)
    onXChanged: Qt.callLater(updatePillCoords)
    onYChanged: Qt.callLater(updatePillCoords)
}
