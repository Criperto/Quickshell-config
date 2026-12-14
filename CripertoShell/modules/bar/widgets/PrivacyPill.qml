// PrivacyPill.qml — Indicador de sensores activos (cámara, micrófono, screen cast, SSH)

import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import CripertoShell 1.0

ClippingRectangle {
    id: privacyPill

    visible: PrivacyState.iconCount > 0 || width > 0
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    height: Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
    radius: height / 2

    readonly property int iconSize: Math.max(9, Math.round(height * 0.65))
    readonly property int iconItemWidth: Math.round(height * 1.2)
    readonly property color pillColor: PrivacyState.sshActive ? Theme.privacySsh : Theme.privacyCamMic
    readonly property color fgColor: Theme.textOn(pillColor)

    width: PrivacyState.iconCount > 0 ? Math.ceil(height * 0.2 + PrivacyState.iconCount * iconItemWidth) : 0
    Behavior on width {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
    }

    opacity: PrivacyState.iconCount > 0 ? 1 : 0
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: Theme.animFast; easing.type: Easing.InOutQuad }
    }

    color: pillColor
    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 200 }
    }

    Row {
        anchors.centerIn: parent
        spacing: 5

        Repeater {
            model: 4

            delegate: Image {
                required property int index
                visible: index === 0 ? PrivacyState.cameraActive : (index === 1 ? PrivacyState.micActive : (index === 2 ? PrivacyState.castActive : PrivacyState.sshActive))
                width: privacyPill.iconSize
                height: privacyPill.iconSize
                source: Theme.iconsPath + (index === 0 ? "camera.svg" : (index === 1 ? "microphone.svg" : (index === 2 ? "cast.svg" : "terminal.svg")))
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: privacyPill.fgColor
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
