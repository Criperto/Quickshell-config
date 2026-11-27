import QtQuick
import CripertoShell 1.0

// QsSwitch.qml — Elastic spring toggle switch with hover and focus ring.
Rectangle {
    id: root

    property bool checked: false
    property color activeColor: Theme.accent
    property int pillWidth: 40
    property int pillHeight: 22

    readonly property bool hovered: hov.hovered

    signal toggled(bool checked)

    function _toggle() {
        if (!root.enabled) return
        root.toggled(!root.checked)
    }

    implicitWidth: pillWidth
    implicitHeight: pillHeight
    width: implicitWidth
    height: implicitHeight
    radius: height / 2
    opacity: root.enabled ? 1.0 : Theme.disabledOpacity
    activeFocusOnTab: root.enabled

    color: root.checked
        ? Theme.tint(root.activeColor, root.hovered ? 0.85 : 0.72)
        : Theme.tint(Theme.muted, root.hovered ? 0.48 : 0.35)

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: Theme.animNormal }
    }

    // Focus ring
    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: width / 2
        color: "transparent"
        border.width: 2
        border.color: Theme.borderFocus
        visible: root.activeFocus
    }

    // Hover subtle border highlight
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: 1
        border.color: root.hovered && root.enabled ? Theme.borderDefault : "transparent"
    }

    Rectangle {
        id: thumb

        readonly property int margin: 3
        readonly property int baseSize: Math.max(8, root.height - margin * 2)

        width: (root.enabled && ma.pressed) ? baseSize + 5 : baseSize
        height: baseSize
        radius: baseSize / 2
        color: root.checked ? Theme.textOn(root.activeColor) : Theme.text
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? (parent.width - width - margin) : margin
        scale: (root.enabled && root.hovered && !ma.pressed) ? 1.06 : 1.0

        Behavior on x {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring: Theme.springStiffness
                damping: Theme.springDamping
                mass: Theme.springMass
                epsilon: 0.25
            }
        }

        Behavior on width {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring: Theme.springStiffness
                damping: Theme.springDamping
                mass: Theme.springMass
                epsilon: 0.25
            }
        }

        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring: Theme.springStiffness
                damping: Theme.springDamping
                mass: Theme.springMass
                epsilon: 0.002
            }
        }
    }

    HoverHandler {
        id: hov
        enabled: root.enabled
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root._toggle()
    }

    Keys.onPressed: event => {
        if (!root.enabled) return
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root._toggle()
            event.accepted = true
        }
    }
}
