import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import CripertoShell 1.0

RowLayout {
    id: root

    property var node: null
    property real maxVolume: 1.0
    property bool unmuteOnChange: AudioConfig.unmuteOnVolumeChange
    property bool unmuteOnlyOnIncrease: false
    property bool enableWheel: false
    property bool showPeakMonitor: false
    property bool peakEnabled: root.visible && (root.Window.window ? root.Window.window.visible : false)

    // Modo externo genérico (ej. brillo) para reutilizar exactamente el mismo slider visual e interacción
    property bool externalMode: false
    property real externalValue: 0.0
    property real externalMin: 0.0
    property real externalMax: 1.0
    property real externalStep: 0.05
    signal externalValueUpdated(real value)
    signal externalValueCommitted(real value)

    property real trackHeight: 20
    property real railHeight: 6
    property real railRadius: 3
    property real thumbWidth: 6
    property real thumbHeight: 20
    property real thumbRadius: 3
    property bool clampThumbToWidth: false
    property bool animateThumbScale: true
    property bool animateThumbColor: false

    property bool showPercentage: true
    property real percentageWidth: 38
    property color percentageColor: Theme.foreground
    property real percentageOpacity: 1.0
    property int percentagePixelSize: Theme.fontSizeSubheading
    property int percentagePointSize: 0
    property bool percentageBold: true

    property color railBgColor: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.12)
    property color progressColor: Theme.accent
    property color mutedProgressColor: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.3)
    property color peakColor: Theme.accent
    property color thumbColor: Theme.color2

    property bool showMuteButton: false
    property int muteButtonSize: 32
    property int muteButtonRadius: 8
    property int muteIconSize: 16
    property string unmutedIcon: "audio-volume-medium.svg"
    property string mutedIcon: "audio-volume-muted.svg"
    property color muteActiveBg: Theme.color2
    property color muteInactiveBg: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
    property color muteActiveBorder: Theme.color2
    property color muteInactiveBorder: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
    property color muteKbFocusBorder: Theme.accent
    property bool muteKbFocused: false
    property real muteBorderWidth: 0
    property color muteIconColor: Theme.foreground
    property color muteActiveIconColor: Theme.foreground
    property bool animateMute: true

    signal sliderInteracted()
    signal muteHovered()

    readonly property var audioObj: (root.node && root.node.audio) ? root.node.audio : null
    readonly property bool isMuted: !root.externalMode && Boolean(audioObj && audioObj.muted)
    readonly property real currentVolume: sliderTrack.vol
    readonly property real _effectiveMax: root.externalMode ? Math.max(0.001, root.externalMax) : Math.max(0.001, root.maxVolume)
    readonly property real displayRatio: Math.max(0, Math.min(1, sliderTrack.vol / _effectiveMax))

    spacing: 8

    function _clampExternal(val) {
        return Math.max(root.externalMin, Math.min(root.externalMax, val))
    }

    function _applyVolume(newVol) {
        if (root.externalMode) {
            var clamped = _clampExternal(newVol)
            root.externalValueUpdated(clamped)
            return
        }
        if (!root.audioObj) return
        var prevVol = root.audioObj.volume || 0
        var shouldUnmute = root.unmuteOnChange
            && root.audioObj.muted
            && (root.unmuteOnlyOnIncrease ? newVol > prevVol : newVol > 0)
        if (shouldUnmute)
            root.audioObj.muted = false
        if (root.audioObj.volume !== newVol)
            root.audioObj.volume = newVol
    }

    PwNodePeakMonitor {
        id: peakMonitor
        node: root.showPeakMonitor ? root.node : null
        enabled: root.showPeakMonitor && root.peakEnabled && root.visible && (root.Window.window ? root.Window.window.visible : false) && root.node !== null
    }

    Text {
        visible: root.showPercentage
        text: root.externalMode
            ? (Math.round(sliderTrack.vol * 100) + "%")
            : (root.audioObj ? Math.round((root.audioObj.volume || 0) * 100) + "%" : "0%")
        color: root.percentageColor
        opacity: root.percentageOpacity
        font.family: Theme.fontFamily
        font.pixelSize: root.percentagePointSize > 0 ? -1 : root.percentagePixelSize
        font.pointSize: root.percentagePointSize > 0 ? root.percentagePointSize : -1
        font.bold: root.percentageBold
        Layout.preferredWidth: root.percentageWidth
    }

    Item {
        id: sliderTrack
        Layout.fillWidth: true
        height: root.trackHeight
        Layout.alignment: Qt.AlignVCenter

        property real dragVol: 0.0
        readonly property real vol: trackDrag.active
            ? dragVol
            : (root.externalMode ? root.externalValue : (root.audioObj ? (root.audioObj.volume || 0) : 0))

        WheelHandler {
            enabled: root.enableWheel
            onWheel: event => {
                var delta = event.angleDelta.y > 0 ? 1 : -1
                if (root.externalMode) {
                    var nextExt = root._clampExternal(root.externalValue + delta * root.externalStep)
                    root.externalValueUpdated(nextExt)
                    root.externalValueCommitted(nextExt)
                    return
                }
                if (!root.audioObj) { event.accepted = false; return }
                var newVol = AudioConfig.clampVolume((root.audioObj.volume || 0) + delta * AudioConfig.scrollStep / 100, root.maxVolume)
                root._applyVolume(newVol)
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: root.railHeight
            radius: root.railRadius
            color: root.railBgColor
        }

        Rectangle {
            id: progressBar
            anchors.verticalCenter: parent.verticalCenter
            x: 0
            width: Math.max(root.railHeight, root.displayRatio * sliderTrack.width)
            height: root.railHeight
            radius: root.railRadius
            color: root.isMuted ? root.mutedProgressColor : root.progressColor
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 150 }
            }
        }

        Rectangle {
            id: activityBar
            visible: root.showPeakMonitor && root.audioObj !== null && !root.isMuted && peakMonitor.peak > 0.001
            anchors.verticalCenter: parent.verticalCenter
            x: 0
            width: {
                if (!root.showPeakMonitor || !root.audioObj || root.isMuted) return 0
                return Math.min(progressBar.width, peakMonitor.peak * progressBar.width)
            }
            height: root.railHeight
            radius: root.railRadius
            color: root.peakColor
            Behavior on width {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 80; easing.type: Easing.OutQuad }
            }
        }

        Rectangle {
            id: thumb
            z: 2
            width: root.thumbWidth
            height: root.thumbHeight
            radius: root.thumbRadius
            anchors.verticalCenter: parent.verticalCenter
            x: root.clampThumbToWidth
                ? root.displayRatio * Math.max(0, sliderTrack.width - width)
                : root.displayRatio * sliderTrack.width - (width / 2)
            color: root.thumbColor
            scale: (root.animateThumbScale && trackDrag.active) ? 1.25 : 1

            Behavior on scale {
                enabled: root.animateThumbScale && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 100 }
            }
            Behavior on color {
                enabled: root.animateThumbColor && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 120 }
            }

            DragHandler {
                id: trackDrag
                target: null
                xAxis.enabled: true
                yAxis.enabled: false
                onActiveChanged: {
                    if (active) {
                        if (root.externalMode) {
                            sliderTrack.dragVol = root._clampExternal(root.externalValue)
                        } else if (root.audioObj) {
                            sliderTrack.dragVol = AudioConfig.clampVolume(root.audioObj.volume || 0, root.maxVolume)
                        }
                    } else if (root.externalMode) {
                        root.externalValueCommitted(sliderTrack.dragVol)
                    }
                }
                onCentroidChanged: {
                    if (active && sliderTrack.width > 0) {
                        var localX = sliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x
                        if (root.externalMode) {
                            var rawExt = (localX / sliderTrack.width) * root.externalMax
                            var clampedExt = root._clampExternal(rawExt)
                            if (sliderTrack.dragVol !== clampedExt) {
                                sliderTrack.dragVol = clampedExt
                                root._applyVolume(clampedExt)
                            }
                        } else if (root.audioObj) {
                            var rawVol = (localX / sliderTrack.width) * root.maxVolume
                            var steppedVol = AudioConfig.clampVolume(rawVol, root.maxVolume)
                            if (sliderTrack.dragVol !== steppedVol) {
                                sliderTrack.dragVol = steppedVol
                                root._applyVolume(steppedVol)
                            }
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                cursorShape: Qt.SizeHorCursor
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                root.sliderInteracted()
                if (sliderTrack.width > 0) {
                    if (root.externalMode) {
                        var extVal = root._clampExternal((mouse.x / sliderTrack.width) * root.externalMax)
                        root._applyVolume(extVal)
                        root.externalValueCommitted(extVal)
                    } else if (root.audioObj) {
                        var rawVol = (mouse.x / sliderTrack.width) * root.maxVolume
                        var newVol = AudioConfig.clampVolume(rawVol, root.maxVolume)
                        root._applyVolume(newVol)
                    }
                }
            }
        }
    }

    Rectangle {
        id: muteBtn
        visible: root.showMuteButton
        width: root.muteButtonSize
        height: root.muteButtonSize
        radius: root.muteButtonRadius
        clip: true
        Layout.alignment: Qt.AlignVCenter

        color: root.isMuted ? root.muteActiveBg : root.muteInactiveBg
        border.color: root.muteKbFocused
            ? root.muteKbFocusBorder
            : (root.isMuted ? root.muteActiveBorder : root.muteInactiveBorder)
        border.width: root.muteKbFocused
            ? Math.max(2, root.muteBorderWidth)
            : root.muteBorderWidth

        Behavior on color {
            enabled: root.animateMute && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 180 }
        }
        Behavior on border.color {
            enabled: root.animateMute && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 130 }
        }

        Image {
            anchors.centerIn: parent
            width: root.muteIconSize
            height: root.muteIconSize
            source: Theme.iconsPath + (root.isMuted ? root.mutedIcon : root.unmutedIcon)
            sourceSize: Qt.size(root.muteIconSize, root.muteIconSize)
            layer.enabled: muteBtn.visible
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: root.isMuted ? root.muteActiveIconColor : root.muteIconColor
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onEntered: root.muteHovered()
            onClicked: {
                if (root.audioObj)
                    root.audioObj.muted = !root.audioObj.muted
            }
        }
    }
}
