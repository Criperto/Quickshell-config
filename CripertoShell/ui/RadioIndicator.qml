import QtQuick
import CripertoShell 1.0

// RadioIndicator.qml — Indicador radio unificado alineado con CripertoGTK (GTK3/GTK4)
// y Kvantum/pywal.svg (Qt): anillo hueco de 16px, borde de 1.5px, punto acento de 6px
// y guión horizontal de 8x2px para estado indeterminado.
Rectangle {
    id: root

    property bool checked: false
    property bool indeterminate: false
    property bool hovered: false
    property bool pressed: false
    property int indicatorSize: 16
    property color accentColor: Theme.accent
    property color borderBaseColor: Theme.text

    readonly property bool _showDot: root.checked
    readonly property bool _showDash: !root.checked && root.indeterminate
    readonly property bool _hasMark: root._showDot || root._showDash
    readonly property bool _animAllowed: Theme.animationsEnabled && !GamemodeService.gamemodeActive

    readonly property int _dotSize: Math.max(4, Math.round(root.indicatorSize * 0.375))
    readonly property int _dashWidth: Math.max(6, Math.round(root.indicatorSize * 0.5))
    readonly property int _dashHeight: Math.max(2, Math.round(root.indicatorSize * 0.125))
    readonly property color _markColor: root.enabled ? root.accentColor : Theme.tint(root.accentColor, 0.20)

    implicitWidth: root.indicatorSize
    implicitHeight: root.indicatorSize
    width: root.indicatorSize
    height: root.indicatorSize
    radius: width / 2
    color: "transparent"
    border.width: 1.5
    border.color: {
        if (!root.enabled) {
            return Theme.tint(root._hasMark ? root.accentColor : root.borderBaseColor, 0.20)
        }
        if (root._hasMark) {
            if (root.pressed) return root.accentColor
            if (root.hovered) return Theme.tint(root.accentColor, 0.95)
            return Theme.tint(root.accentColor, 0.85)
        }
        if (root.pressed) return Theme.tint(root.accentColor, 0.85)
        if (root.hovered) return Theme.tint(root.accentColor, 0.55)
        return Theme.tint(root.borderBaseColor, 0.45)
    }

    Behavior on border.color {
        enabled: root._animAllowed
        ColorAnimation { duration: 120; easing.type: Easing.OutCubic }
    }

    Rectangle {
        id: centerDot
        anchors.centerIn: parent
        width: root._dotSize
        height: root._dotSize
        radius: width / 2
        color: root._markColor
        opacity: root._showDot ? 1.0 : 0.0
        scale: root._showDot ? 1.0 : 0.4
        visible: opacity > 0.01

        Behavior on opacity {
            enabled: root._animAllowed
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            enabled: root._animAllowed
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }
    }

    Rectangle {
        id: indeterminateDash
        anchors.centerIn: parent
        width: root._dashWidth
        height: root._dashHeight
        radius: height / 2
        color: root._markColor
        opacity: root._showDash ? 1.0 : 0.0
        scale: root._showDash ? 1.0 : 0.6
        visible: opacity > 0.01

        Behavior on opacity {
            enabled: root._animAllowed
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            enabled: root._animAllowed
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }
    }
}
