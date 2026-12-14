import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import CripertoShell 1.0
PanelWindow {
    id: privacyDotWindow

    required property ShellScreen screenScopeData
    required property bool barShown
    required property bool hasFullscreenWindow
    property bool closing: false

    screen: screenScopeData
    visible: BarStyleConfig.privacyDot && (!barShown || hasFullscreenWindow) && (PrivacyState.iconCount > 0 || closing)

    anchors.right:  true
    anchors.top:    BarStyleConfig.barPosition !== "bottom"
    anchors.bottom: BarStyleConfig.barPosition === "bottom"

    property bool isExpanded: false

    readonly property int dotExpandedH: Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
    readonly property int iconSize: Math.max(9, Math.round(dotExpandedH * 0.65))

    implicitWidth:  Math.max(108, Math.round(BarStyleConfig.barHeight * 3.6))
    implicitHeight: Math.max(24, Math.round(BarStyleConfig.barHeight * 0.8))

    color: "transparent"
    WlrLayershell.namespace: "privacy_dot"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusiveZone: -1
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.margins.right:  4
    WlrLayershell.margins.top:    BarStyleConfig.barPosition !== "bottom" ? 4 : 0
    WlrLayershell.margins.bottom: BarStyleConfig.barPosition === "bottom" ? 4 : 0

    mask: Region { item: morphingDot }

    Component.onDestruction: {
        expansionTimer.stop()
    }

    readonly property string activeSensorsKey: [
        PrivacyState.cameraActive,
        PrivacyState.micActive,
        PrivacyState.castActive,
        PrivacyState.sshActive
    ].join("-")

    onActiveSensorsKeyChanged: {
        if (BarStyleConfig.privacyDotAnimation && PrivacyState.iconCount > 0) {
            privacyDotWindow.isExpanded = true
            expansionTimer.restart()
        }
    }

    Timer {
        id: expansionTimer
        interval: 4000
        repeat: false
        onTriggered: privacyDotWindow.isExpanded = false
    }

    ClippingRectangle {
        id: morphingDot

        anchors.right:          parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin:    4

        width:  privacyDotWindow.isExpanded ? Math.ceil(height * 0.2 + PrivacyState.iconCount * Math.round(height * 1.2)) : Math.max(6, Math.round(BarStyleConfig.barHeight * (8.0 / 30.0)))
        height: privacyDotWindow.isExpanded ? privacyDotWindow.dotExpandedH : Math.max(6, Math.round(BarStyleConfig.barHeight * (8.0 / 30.0)))
        radius: height / 2

        color: PrivacyState.sshActive ? Theme.privacySsh : Theme.privacyCamMic

        opacity: privacyDotWindow.closing ? 0.0 : 1.0
        scale:   privacyDotWindow.closing ? 0.0 : 1.0

        Behavior on opacity { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 250; easing.type: Easing.InOutQuad } }
        Behavior on scale   { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 300; easing.type: Easing.InBack } }
        Behavior on width  { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
        Behavior on height { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
        Behavior on radius { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
        Behavior on color  { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation  { duration: 200 } }

        Row {
            id: iconRow
            anchors.centerIn: parent
            spacing:          5

            opacity: privacyDotWindow.isExpanded ? 1.0 : 0.0
            scale:   privacyDotWindow.isExpanded ? 1.0 : 0.4

            Behavior on opacity { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 150 } }
            Behavior on scale   { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 250; easing.type: Easing.OutBack } }

            Image {
                visible:    PrivacyState.cameraActive
                width:      privacyDotWindow.iconSize
                height:     privacyDotWindow.iconSize
                source:     Theme.iconsPath + "camera.svg"
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: "#000000"
                }
            }

            Image {
                visible:    PrivacyState.micActive
                width:      privacyDotWindow.iconSize
                height:     privacyDotWindow.iconSize
                source:     Theme.iconsPath + "microphone.svg"
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: "#000000"
                }
            }

            Image {
                visible:    PrivacyState.castActive
                width:      privacyDotWindow.iconSize
                height:     privacyDotWindow.iconSize
                source:     Theme.iconsPath + "cast.svg"
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: "#000000"
                }
            }

            Image {
                visible:    PrivacyState.sshActive
                width:      privacyDotWindow.iconSize
                height:     privacyDotWindow.iconSize
                source:     Theme.iconsPath + "terminal.svg"
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: "#000000"
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape:  Qt.PointingHandCursor
            onClicked:   SidePanelConfig.openWithSubmenu("privacy")
        }
    }
}
