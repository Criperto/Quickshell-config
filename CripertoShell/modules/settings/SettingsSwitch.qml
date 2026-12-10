import QtQuick
import CripertoShell 1.0

Rectangle {
    id: sw

    property bool checked: false
    property bool enabled: true
    property bool elastic: true
    property bool externalPressed: false
    property color activeColor: Theme.success
    property int pillWidth: 38
    property int pillHeight: 22
    property int animDuration: 180

    readonly property bool hovered: swHov.hovered
    readonly property bool pressed: sw.enabled && (swMouse.containsPress || sw.externalPressed)

    signal toggled()

    implicitWidth: pillWidth
    implicitHeight: pillHeight
    width: implicitWidth
    height: implicitHeight
    radius: height / 2
    opacity: sw.enabled ? 1.0 : Theme.disabledOpacity
    activeFocusOnTab: sw.enabled
    color: sw.checked
        ? Theme.tint(sw.activeColor, swHov.hovered && sw.enabled ? 0.85 : 0.72)
        : Theme.tint(Theme.muted, swHov.hovered && sw.enabled ? 0.48 : 0.36)

    // Focus ring
    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: height / 2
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

        readonly property int margin: 3
        readonly property int baseSize: Math.max(8, sw.height - margin * 2)
        readonly property real minX: margin
        readonly property real maxX: Math.max(minX, sw.width - baseSize - margin)
        readonly property real maxStretch: sw.elastic
            ? Math.min(Math.round(baseSize * 0.25), Math.max(0, maxX - minX - 2))
            : 0

        // Decouple slide progress from press stretch so x never stalls or expands past the track margin
        property real thumbPos: sw.checked ? 1.0 : 0.0
        property real stretchAmt: sw.pressed ? maxStretch : 0.0

        height: baseSize
        radius: baseSize / 2
        width: baseSize + stretchAmt
        x: minX + thumbPos * (maxX - minX - stretchAmt)
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.text

        Behavior on thumbPos {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: sw.animDuration
                easing.type: Easing.OutCubic
            }
        }
        Behavior on stretchAmt {
            enabled: sw.elastic && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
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
