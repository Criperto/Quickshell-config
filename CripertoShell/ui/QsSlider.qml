import QtQuick
import CripertoShell 1.0

// QsSlider.qml — Unified slider track, fill, handle, and optional snap ticks using Theme.accent.
Item {
    id: root

    property real from: 0
    property real to: 100
    property real value: 0
    property real stepSize: 0
    property bool isInt: false
    property var snapValues: []
    property real snapThreshold: 5
    property color accentColor: Theme.accent

    readonly property bool _hasSnaps: Array.isArray(snapValues) && snapValues.length > 0
    readonly property real _span: Math.max(0.0001, to - from)
    readonly property real _frac: Math.max(0.0, Math.min(1.0, (value - from) / _span))

    signal moved(real value)

    function _computeValue(frac) {
        if (!isFinite(frac)) return root.value
        if (root.to <= root.from) return root.from
        var clamped = Math.max(0.0, Math.min(1.0, frac))
        var rawVal = root.from + clamped * (root.to - root.from)

        if (root._hasSnaps) {
            var rounded = Math.round(rawVal)
            for (var i = 0; i < root.snapValues.length; i++) {
                var snap = root.snapValues[i]
                if (snap >= root.from && snap <= root.to && Math.abs(rounded - snap) <= root.snapThreshold) {
                    return snap
                }
            }
            return rounded
        }

        if (root.stepSize > 0) {
            var steps = Math.round((rawVal - root.from) / root.stepSize)
            var stepped = root.from + steps * root.stepSize
            return Math.max(root.from, Math.min(root.to, stepped))
        }

        return root.isInt ? Math.round(rawVal) : rawVal
    }

    function _stepBy(delta) {
        if (!root.enabled || root.to <= root.from) return
        var step = root.stepSize > 0 ? root.stepSize : (root.isInt ? 1 : (root.to - root.from) / 20)
        var next = Math.max(root.from, Math.min(root.to, root.value + delta * step))
        if (root.isInt && root.stepSize <= 0) next = Math.round(next)
        if (next !== root.value) root.moved(next)
    }

    implicitWidth: 180
    implicitHeight: _hasSnaps ? 32 : 20
    opacity: root.enabled ? 1.0 : Theme.disabledOpacity
    activeFocusOnTab: root.enabled

    Item {
        id: trackArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root._hasSnaps ? 8 : 5
        anchors.rightMargin: root._hasSnaps ? 8 : 5
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height

        // Background track
        Rectangle {
            id: trackBg
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 6
            radius: 3
            color: Theme.tint(Theme.muted, 0.16)
        }

        // Active fill
        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(6, root._frac * trackArea.width)
            height: 6
            radius: 3
            color: root.enabled ? root.accentColor : Theme.muted
        }

        // Snap ticks & labels
        Repeater {
            model: root._hasSnaps
                ? root.snapValues.filter(function(v) { return v >= root.from && v <= root.to })
                : []

            delegate: Item {
                required property var modelData
                readonly property real valFrac: (modelData - root.from) / root._span
                readonly property bool isCurrent: root.value === modelData

                x: valFrac * trackArea.width - width / 2
                width: 24
                height: trackArea.height

                Rectangle {
                    anchors.centerIn: parent
                    width: 2
                    height: 14
                    radius: 1
                    color: isCurrent
                        ? (root.enabled ? root.accentColor : Theme.muted)
                        : Theme.tint(Theme.text, 0.15)
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: -2
                    text: modelData.toString()
                    color: isCurrent
                        ? (root.enabled ? root.accentColor : Theme.muted)
                        : Theme.tint(Theme.text, 0.35)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption
                    font.bold: isCurrent
                }
            }
        }

        // Focus ring around knob
        Rectangle {
            anchors.centerIn: knob
            width: knob.width + 6
            height: knob.height + 6
            radius: (knob.width + 6) / 2
            color: "transparent"
            border.width: 2
            border.color: Theme.borderFocus
            visible: root.activeFocus
        }

        // Handle / knob
        Rectangle {
            id: knob
            z: 2
            width: 8
            height: 18
            radius: 4
            anchors.verticalCenter: parent.verticalCenter
            x: root._frac * trackArea.width - width / 2
            color: root.enabled ? root.accentColor : Theme.muted
            scale: trackMa.pressed ? 1.28 : (knobHov.hovered ? 1.14 : 1.0)

            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring: Theme.springStiffness
                    damping: Theme.springDamping
                    mass: Theme.springMass
                    epsilon: 0.002
                }
            }

            HoverHandler {
                id: knobHov
                enabled: root.enabled
            }
        }

        MouseArea {
            id: trackMa
            anchors.fill: parent
            z: 1
            enabled: root.enabled
            preventStealing: true
            cursorShape: root.enabled ? (pressed ? Qt.SizeHorCursor : Qt.PointingHandCursor) : Qt.ArrowCursor

            onPressed: mouse => {
                root.forceActiveFocus()
                if (trackArea.width > 0 && isFinite(mouse.x)) {
                    root.moved(root._computeValue(mouse.x / trackArea.width))
                }
            }

            onPositionChanged: mouse => {
                if (pressed && trackArea.width > 0 && isFinite(mouse.x)) {
                    root.moved(root._computeValue(mouse.x / trackArea.width))
                }
            }
        }
    }

    Keys.onLeftPressed: event => {
        root._stepBy(-1)
        event.accepted = true
    }

    Keys.onRightPressed: event => {
        root._stepBy(1)
        event.accepted = true
    }
}
