import QtQuick
import CripertoShell 1.0

// QsPasswordDots.qml — Shared animated password dots display with error state tinting.
Row {
    id: root

    property int length: 0
    property color dotColor: Theme.text
    property bool errorState: false
    property color errorColor: Theme.danger
    property int dotSize: 12
    property int maxVisibleDots: 64

    property int _prevLength: 0

    spacing: 3

    onLengthChanged: {
        var clamped = Math.max(0, Math.min(root.maxVisibleDots, root.length))
        Qt.callLater(function() {
            if (root) {
                root._prevLength = clamped
            }
        })
    }

    Repeater {
        model: Math.max(0, Math.min(root.maxVisibleDots, root.length))

        delegate: Rectangle {
            id: pwDot
            required property int index
            readonly property bool isNew: index >= root._prevLength && root.length > root._prevLength

            width: root.dotSize
            height: root.dotSize
            radius: root.dotSize / 2
            color: root.errorState ? root.errorColor : root.dotColor
            scale: isNew ? 0 : 1

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: Theme.animFast }
            }

            Component.onCompleted: {
                if (isNew && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                    pwDotAnim.start()
                } else {
                    scale = 1
                }
            }

            NumberAnimation {
                id: pwDotAnim
                target: pwDot
                property: "scale"
                from: 0
                to: 1
                duration: 220
                easing.type: Easing.OutBack
                easing.overshoot: 2.5
            }
        }
    }
}
