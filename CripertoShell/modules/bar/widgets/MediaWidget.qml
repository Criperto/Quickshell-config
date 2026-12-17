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
    property var mainBarRef: null
    property ShellScreen screenScopeData: null
    property var mediaRef: null

    readonly property bool _suppressedByDynIsland: inBar && (
        (mainBarRef && mainBarRef.barEffectiveStyle !== undefined)
            ? mainBarRef.barEffectiveStyle === "dynamic-island"
            : BarStyleConfig.effectiveBarStyle === "dynamic-island"
    )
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

    visible: !_suppressedByDynIsland || BarStyleConfig.editMode
    opacity: (_suppressedByDynIsland && BarStyleConfig.editMode) ? 0.35 : 1.0
    width: _suppressedByDynIsland ? (BarStyleConfig.editMode ? 24 : 0) : (activePlayer !== null ? pillTargetWidth : 0)
    implicitWidth: width
    height: isVertical
        ? (_suppressedByDynIsland ? (BarStyleConfig.editMode ? 24 : 0) : (activePlayer !== null ? pillTargetWidth : 0))
        : (_suppressedByDynIsland && !BarStyleConfig.editMode ? 0 : BarStyleConfig.barHeight)
    implicitHeight: height
    clip: false

    Behavior on width {
        enabled: (!root._suppressedByDynIsland || BarStyleConfig.editMode) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.5 }
    }

    ClippingRectangle {
        id: mediaPill
        readonly property bool pillShowArtist: root.showArtist
        width:                  parent.width
        height:                 root.isVertical ? parent.width : Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
        anchors.centerIn:       parent
        radius:                 root.isVertical ? Math.min(height / 2, Theme.radiusSm) : (height / 2)
        color:                  "transparent"

        readonly property bool _hiddenByExpandedPlayer: root.isTargetMonitor
            && !MediaPlayerState.expandedFromDynamicIsland
            && (MediaPlayerState.isExpanded || (MediaPlayerState.isAnimating && !MediaPlayerState.closingPillRevealed && !MediaPlayerState.closingHandoff))
        opacity: _hiddenByExpandedPlayer ? 0.0 : 1.0
        layer.enabled: root.visible && opacity > 0.005 && opacity < 0.995

        Behavior on opacity {
            // Al cerrar, restaura a 1.0 de inmediato detrás de morphBg opaco para cero filtrado del fondo
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && mediaPill._hiddenByExpandedPlayer
            NumberAnimation {
                duration: 45
                easing.type: Easing.OutCubic
            }
        }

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

        readonly property bool _barVisible: root.visible && (Window.window ? Window.window.visible : false)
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
        enabled:      !root._suppressedByDynIsland
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        onClicked:    MediaPlayerState.toggle(mediaPill, screenScopeData, QsWindow.window || root.mainBarRef, false)
    }

    function updatePillCoords() {
        if (root._suppressedByDynIsland) return
        MediaPlayerState.registerPillSource(mediaPill, screenScopeData, QsWindow.window || root.mainBarRef, false)
        if (mediaPill && root.width > 0 && root.height > 0 && !MediaPlayerState.isExpanded && !MediaPlayerState.isAnimating) {
            if (MediaPlayerState.targetScreen !== null && !root.isTargetMonitor) {
                return
            }
            MediaPlayerState.updateTrackedPillCoords(mediaPill, screenScopeData, QsWindow.window || root.mainBarRef, false)
        }
    }

    on_SuppressedByDynIslandChanged: {
        if (_suppressedByDynIsland) {
            MediaPlayerState.unregisterPillSource(mediaPill, screenScopeData, false)
        } else {
            Qt.callLater(updatePillCoords)
        }
    }
    Component.onCompleted: Qt.callLater(updatePillCoords)
    Component.onDestruction: MediaPlayerState.unregisterPillSource(mediaPill, screenScopeData, false)
    onWidthChanged: Qt.callLater(updatePillCoords)
    onHeightChanged: Qt.callLater(updatePillCoords)
    onXChanged: Qt.callLater(updatePillCoords)
    onYChanged: Qt.callLater(updatePillCoords)
}
