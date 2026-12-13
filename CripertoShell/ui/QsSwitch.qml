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
        readonly property real minX: margin
        readonly property real maxX: Math.max(minX, root.width - baseSize - margin)
        readonly property real maxStretch: Math.min(Math.round(baseSize * 0.25), Math.max(0, maxX - minX - 2))

        // Decouple slide progress from press stretch so x never stalls or expands past the track margin
        property real thumbPos: root.checked ? 1.0 : 0.0
        property real stretchAmt: (root.enabled && ma.containsPress) ? maxStretch : 0.0

        height: baseSize
        radius: baseSize / 2
        width: baseSize + stretchAmt
        x: minX + thumbPos * (maxX - minX - stretchAmt)
        anchors.verticalCenter: parent.verticalCenter
        color: root.checked ? Theme.textOn(root.activeColor) : Theme.text
        scale: (root.enabled && root.hovered && !ma.containsPress) ? 1.06 : 1.0

        Behavior on thumbPos {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: Theme.animNormal
                easing.type: Easing.OutCubic
            }
        }

        Behavior on stretchAmt {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: Theme.animFast
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: Theme.animFast
                easing.type: Easing.OutCubic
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
