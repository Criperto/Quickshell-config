// PrivacyPill.qml — Indicador de sensores activos (cámara, micrófono, screen cast, SSH)

import QtQuick
import QtQuick.Effects
import CripertoShell 1.0

Rectangle {
    id: privacyPill

    property var widgetConfig: ({})
    property bool isVertical: false
    property var mainBarRef: null

    readonly property int _effBarHeight: (mainBarRef && mainBarRef._effHeight > 0) ? mainBarRef._effHeight : BarStyleConfig.barHeight
    readonly property int pillSize: Math.max(14, Math.round(privacyPill._effBarHeight * (20.0 / 30.0)))
    readonly property int iconSize: Math.max(9, Math.round(pillSize * 0.65))
    readonly property int iconItemWidth: Math.round(pillSize * 1.2)
    readonly property color pillColor: PrivacyState.sshActive ? Theme.privacySsh : Theme.privacyCamMic
    readonly property color fgColor: Theme.textOn(pillColor)

    visible: PrivacyState.iconCount > 0 || opacity > 0.005 || (isVertical ? height > 0.5 : width > 0.5)
    height: isVertical ? (PrivacyState.iconCount > 0 ? Math.ceil(pillSize * 0.2 + PrivacyState.iconCount * iconItemWidth) : 0) : pillSize
    width: isVertical ? pillSize : (PrivacyState.iconCount > 0 ? Math.ceil(pillSize * 0.2 + PrivacyState.iconCount * iconItemWidth) : 0)
    implicitWidth: width
    implicitHeight: height
    clip: true
    antialiasing: true
    radius: Math.min(width, height) / 2

    Behavior on width {
        enabled: !privacyPill.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.5 }
    }
    Behavior on height {
        enabled: privacyPill.isVertical && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation { spring: 10.5; damping: 0.72; mass: 1.0; epsilon: 0.5 }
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
