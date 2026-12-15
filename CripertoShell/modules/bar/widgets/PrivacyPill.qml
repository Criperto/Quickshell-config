// PrivacyPill.qml — Indicador de sensores activos (cámara, micrófono, screen cast, SSH)

import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import CripertoShell 1.0

ClippingRectangle {
    id: privacyPill

    property var widgetConfig: ({})
    property bool isVertical: false

    readonly property int pillSize: Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
    readonly property int iconSize: Math.max(9, Math.round(pillSize * 0.65))
    readonly property int iconItemWidth: Math.round(pillSize * 1.2)
    readonly property color pillColor: PrivacyState.sshActive ? Theme.privacySsh : Theme.privacyCamMic
    readonly property color fgColor: Theme.textOn(pillColor)

    visible: PrivacyState.iconCount > 0 || (isVertical ? height > 0 : width > 0)
    anchors.verticalCenter: !isVertical && parent ? parent.verticalCenter : undefined
    anchors.horizontalCenter: isVertical && parent ? parent.horizontalCenter : undefined
    height: isVertical ? (PrivacyState.iconCount > 0 ? Math.ceil(pillSize * 0.2 + PrivacyState.iconCount * iconItemWidth) : 0) : pillSize
    radius: pillSize / 2

    width: isVertical ? pillSize : (PrivacyState.iconCount > 0 ? Math.ceil(pillSize * 0.2 + PrivacyState.iconCount * iconItemWidth) : 0)
    Behavior on width {
        enabled: !privacyPill.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
    }
    Behavior on height {
        enabled: privacyPill.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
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

    Grid {
        anchors.centerIn: parent
        columns: privacyPill.isVertical ? 1 : 4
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
