import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Widgets
import CripertoShell 1.0
Item {
    id: root

    required property ShellScreen screenScopeData
    required property var mediaRef
    required property var modelData

    anchors.verticalCenter: parent.verticalCenter

    readonly property int pillTargetWidth: Math.max(100, Math.round(150 * (BarStyleConfig.barHeight / 30.0)))
    readonly property bool isTargetMonitor: {
        if (!MediaPlayerState.targetScreen || !screenScopeData) return true
        try {
            return MediaPlayerState.targetScreen.name === screenScopeData.name
        } catch (e) {
            return true
        }
    }

    width:  mediaRef.player !== null ? pillTargetWidth : 0
    height: BarStyleConfig.barHeight
    clip:   false

    Behavior on width {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 220; easing.type: Easing.InOutQuad }
    }

    ClippingRectangle {
        id: mediaPill
        width:                  parent.width
        height:                 Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
        anchors.verticalCenter: parent.verticalCenter
        radius:                 height / 2
        color:                  "transparent"

        opacity: (root.isTargetMonitor && (MediaPlayerState.isExpanded || MediaPlayerState.isAnimating)) ? 0.0 : 1.0

        readonly property color adaptiveText: mediaRef.hasCover
            ? MediaColors.adaptiveOnAccent
            : MediaColors.textOn(Theme.surface)

        Image {
            id: pillCoverImg
            anchors.fill:  parent
            source:        mediaRef.hasCover ? (mediaRef.player.trackArtUrl || "") : ""
            fillMode:      Image.PreserveAspectCrop
            smooth:        true
            asynchronous:  true
            cache:         false
            sourceSize:    Qt.size(200, 200)
            visible:       mediaRef.hasCover
        }

        Rectangle {
            anchors.fill: parent
            color:        Qt.hsva(
                                Theme.surface.hsvHue,
                                Math.min(1.0, Theme.surface.hsvSaturation),
                                Math.min(1.0, Theme.surface.hsvValue + 0.2),
                                1.0
                            )
            visible:      !mediaRef.hasCover
        }

        MediaCoverBackdrop {
            anchors.fill: parent
            visible: mediaRef.hasCover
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
            anchors {
                left:           parent.left
                right:          parent.right
                verticalCenter: parent.verticalCenter
                leftMargin:     9
                rightMargin:    9
            }
            height: implicitHeight
            text: {
                var t = mediaRef.player ? (mediaRef.player.trackTitle  || "") : ""
                var a = mediaRef.player ? (mediaRef.player.trackArtist || "") : ""
                if (t && a) return t + ": " + a
                return t || a || (mediaRef.player ? (mediaRef.player.identity || "") : "")
            }
            color: Theme.text
            fontFamily: Theme.fontFamilyRounded
            pixelSize: Math.max(9, Math.round(Theme.fontSizeBodySecondary * (BarStyleConfig.barHeight / 30.0)))
            active: mediaPill._barVisible && (pillMouseArea.containsMouse || trackChangeScrollTimer.running) && !MediaPlayerState.isExpanded && !MediaPlayerState.isAnimating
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
}
