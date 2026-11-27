import QtQuick
import CripertoShell 1.0

Rectangle {
    id: sw

    property bool checked: false
    property bool enabled: true
    property bool elastic: false
    property int pillWidth: elastic ? 40 : 38
    property int pillHeight: elastic ? 22 : 20
    property int animDuration: elastic ? 220 : 200

    readonly property bool hovered: swHov.hovered

    signal toggled()

    width: pillWidth
    height: pillHeight
    radius: pillHeight / 2
    opacity: sw.enabled ? 1.0 : Theme.disabledOpacity
    activeFocusOnTab: sw.enabled
    color: sw.checked
        ? Theme.tint(Theme.success, swHov.hovered && sw.enabled ? (elastic ? 0.84 : 0.88) : (elastic ? 0.7 : 0.75))
        : Theme.tint(Theme.muted, swHov.hovered && sw.enabled ? (elastic ? 0.48 : 0.52) : (elastic ? 0.35 : 0.4))

    // Focus ring
    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: width / 2
        color: "transparent"
        border.width: 2
        border.color: Theme.borderFocus
        visible: sw.activeFocus
    }

    // Hover subtle border highlight
    Rectangle {
        anchors.fill: parent
        radius: sw.radius
        color: "transparent"
        border.width: 1
        border.color: swHov.hovered && sw.enabled ? Theme.borderDefault : "transparent"
    }

    Rectangle {
        id: thumb
        readonly property int margin: sw.elastic ? 4 : 3
        readonly property int baseSize: sw.pillHeight - margin * 2
        width: (sw.elastic && swMouse.pressed) ? baseSize + 5 : baseSize
        height: baseSize
        radius: baseSize / 2
        color: Theme.text
        anchors.verticalCenter: parent.verticalCenter
        x: sw.checked ? parent.width - width - margin : margin

        Behavior on x {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: sw.elastic ? 250 : sw.animDuration
                easing.type: sw.elastic ? Easing.OutBack : Easing.OutCubic
            }
        }
        Behavior on width {
            enabled: sw.elastic && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
    }

    HoverHandler {
        id: swHov
        enabled: sw.enabled
    }

    MouseArea {
        id: swMouse
        anchors.fill: parent
        cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: sw.enabled
        onClicked: sw.toggled()
    }

    Keys.onPressed: event => {
        if (!sw.enabled) return
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            sw.toggled()
            event.accepted = true
        }
    }

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: sw.animDuration }
    }
}
