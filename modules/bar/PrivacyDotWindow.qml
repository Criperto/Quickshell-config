import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import quickshell 1.0
PanelWindow {
    id: privacyDotWindow

    required property ShellScreen screenScopeData
    required property bool barShown
    required property bool hasFullscreenWindow

    screen: screenScopeData
    visible: BarStyleConfig.privacyDot && (PrivacyState.iconCount > 0) && (!barShown || hasFullscreenWindow)

    anchors.right:  true
    anchors.top:    BarStyleConfig.barPosition !== "bottom"
    anchors.bottom: BarStyleConfig.barPosition === "bottom"

    property bool isExpanded: false

    implicitWidth:  108
    implicitHeight: 24

    color: "transparent"
    WlrLayershell.namespace: "privacy_dot"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusiveZone: -1
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.margins.right:  4
    WlrLayershell.margins.top:    BarStyleConfig.barPosition !== "bottom" ? 4 : 0
    WlrLayershell.margins.bottom: BarStyleConfig.barPosition === "bottom" ? 4 : 0

    mask: Region {}

    Process {
        id: openPrivacyProc
        command: ["qs", "ipc", "call", "panel", "sidepanelPrivacy"]
        running: false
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

        width:  privacyDotWindow.isExpanded ? (4 + PrivacyState.iconCount * 24) : 8
        height: privacyDotWindow.isExpanded ? 20 : 8
        radius: privacyDotWindow.isExpanded ? 10 : 4

        color: PrivacyState.sshActive ? '#FF8C00' : '#3DDC84'

        Behavior on width  { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
        Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
        Behavior on radius { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
        Behavior on color  { ColorAnimation  { duration: 200 } }

        Row {
            id: iconRow
            anchors.centerIn: parent
            spacing:          5

            opacity: privacyDotWindow.isExpanded ? 1.0 : 0.0
            scale:   privacyDotWindow.isExpanded ? 1.0 : 0.4

            Behavior on opacity { NumberAnimation { duration: 150 } }
            Behavior on scale   { NumberAnimation { duration: 250; easing.type: Easing.OutBack } }

            Image {
                visible:    PrivacyState.cameraActive
                width:      13; height: 13
                source:     Theme.iconsPath + "camera.svg"
                sourceSize: Qt.size(13, 13)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: "#000000"
                }
            }

            Image {
                visible:    PrivacyState.micActive
                width:      13; height: 13
                source:     Theme.iconsPath + "microphone.svg"
                sourceSize: Qt.size(13, 13)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: "#000000"
                }
            }

            Image {
                visible:    PrivacyState.castActive
                width:      13; height: 13
                source:     Theme.iconsPath + "cast.svg"
                sourceSize: Qt.size(13, 13)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: "#000000"
                }
            }

            Image {
                visible:    PrivacyState.sshActive
                width:      13; height: 13
                source:     Theme.iconsPath + "terminal.svg"
                sourceSize: Qt.size(13, 13)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: "#000000"
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape:  Qt.PointingHandCursor
            onClicked:   openPrivacyProc.running = true
        }
    }
}
