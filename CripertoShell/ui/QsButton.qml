import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

// QsButton.qml — Unified interactive button supporting variants, sizes, focus ring, and flash.
Rectangle {
    id: root

    property string variant: "primary" // "primary" | "secondary" | "ghost" | "danger" | "solid"
    property string size: "md"         // "sm" | "md" | "lg"
    property string text: ""
    property string icon: ""
    property string tooltipText: ""
    property bool active: false
    property bool iconSpin: false
    property bool indicatorVisible: false
    property int horizontalPadding: -1
    property int radiusOverride: -1

    readonly property bool hovered: hov.hovered
    readonly property bool pressed: ma.pressed || _keyPressed
    readonly property bool _iconOnly: root.text === "" && root.icon !== ""

    readonly property int _targetHeight: size === "sm" ? 28 : (size === "lg" ? 40 : 34)
    readonly property int _targetRadius: radiusOverride >= 0 ? radiusOverride : (size === "sm" ? Theme.radiusSm : Theme.radiusMd)
    readonly property int _padH: horizontalPadding >= 0 ? horizontalPadding : (size === "sm" ? Theme.spaceSm + 2 : (size === "lg" ? Theme.spaceLg : Theme.spaceMd))
    readonly property int _iconSize: size === "sm" ? 13 : (size === "lg" ? 17 : 15)
    readonly property real _fontSize: size === "sm" ? Theme.fontSizeBodySecondary : (size === "lg" ? Theme.fontSizeTitle : Theme.fontSizeBody)

    readonly property color _bgColor: {
        var v = root.variant
        if (v === "solid") {
            if (!root.enabled) return Theme.tint(Theme.accent, 0.35)
            if (root.pressed) return Theme.elevatedSurface(Theme.accent, -0.08, -0.14, 1.0)
            if (root.hovered) return Theme.elevatedSurface(Theme.accent, 0.08, -0.06, 1.0)
            return Theme.accent
        }
        if (v === "danger") {
            if (!root.enabled) return Theme.tint(Theme.danger, 0.12)
            if (root.pressed) return Theme.tint(Theme.danger, Theme.accentPress)
            if (root.hovered) return Theme.tint(Theme.danger, Theme.accentHover)
            return Theme.tint(Theme.danger, root.active ? Theme.accentHover : Theme.accentRest)
        }
        if (v === "secondary") {
            if (!root.enabled) return Theme.tint(Theme.text, 0.04)
            if (root.active) {
                if (root.pressed) return Theme.tint(Theme.accent, Theme.accentPress)
                if (root.hovered) return Theme.tint(Theme.accent, Theme.accentHover)
                return Theme.tint(Theme.accent, Theme.accentRest)
            }
            if (root.pressed) return Theme.tint(Theme.text, 0.16)
            if (root.hovered) return Theme.tint(Theme.text, 0.11)
            return Theme.tint(Theme.text, 0.06)
        }
        if (v === "ghost") {
            if (!root.enabled) return "transparent"
            if (root.active) {
                if (root.pressed) return Theme.tint(Theme.accent, Theme.accentPress)
                if (root.hovered) return Theme.tint(Theme.accent, Theme.accentHover)
                return Theme.tint(Theme.accent, Theme.accentRest)
            }
            if (root.pressed) return Theme.tint(Theme.text, Theme.ghostPress)
            if (root.hovered) return Theme.tint(Theme.text, Theme.ghostHover)
            return "transparent"
        }
        // "primary"
        if (!root.enabled) return Theme.tint(Theme.accent, 0.12)
        if (root.pressed) return Theme.tint(Theme.accent, Theme.accentPress)
        if (root.hovered) return Theme.tint(Theme.accent, Theme.accentHover)
        return Theme.tint(Theme.accent, root.active ? Theme.accentHover : Theme.accentRest)
    }

    readonly property color _fgColor: {
        var v = root.variant
        if (v === "solid") return Theme.textOn(Theme.accent)
        if (v === "danger") return Theme.readableOn(Theme.danger, Theme.surfaceCard, 4.5)
        if (v === "secondary" || v === "ghost") {
            return root.active ? Theme.readableOn(Theme.accent, Theme.surfaceCard, 4.5) : Theme.text
        }
        return Theme.readableOn(Theme.accent, Theme.surfaceCard, 4.5)
    }

    property bool _keyPressed: false

    signal clicked()

    function _triggerClick() {
        if (!root.enabled) return
        if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            flashAnim.restart()
        }
        root.clicked()
    }

    implicitWidth: _iconOnly ? Math.max(_targetHeight, _iconSize + 14) : (contentRow.implicitWidth + _padH * 2)
    implicitHeight: _targetHeight
    radius: _targetRadius
    color: _bgColor
    border.width: variant === "secondary" ? 1 : 0
    border.color: variant === "secondary"
        ? (root.active ? Theme.tint(Theme.accent, 0.45) : Theme.borderSubtle)
        : "transparent"
    opacity: root.enabled ? 1.0 : Theme.disabledOpacity
    scale: (root.enabled && root.pressed) ? 0.95 : 1.0
    activeFocusOnTab: root.enabled

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: Theme.animFast }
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

    // Focus ring
    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: root.radius + 3
        color: "transparent"
        border.width: 2
        border.color: Theme.borderFocus
        visible: root.activeFocus
    }

    // Click flash overlay
    Rectangle {
        id: flashRect
        anchors.fill: parent
        radius: root.radius
        color: root.variant === "danger"
            ? Theme.danger
            : (root.variant === "solid" ? Theme.textOn(Theme.accent) : Theme.accent)
        opacity: 0
    }

    SequentialAnimation {
        id: flashAnim
        NumberAnimation { target: flashRect; property: "opacity"; to: 0.30; duration: 60 }
        NumberAnimation { target: flashRect; property: "opacity"; to: 0.0; duration: Theme.animNormal }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: Theme.spaceXs + 2

        QsIcon {
            visible: root.icon !== ""
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: root._iconSize
            Layout.preferredHeight: root._iconSize
            width: root._iconSize
            height: root._iconSize
            source: root.icon
            color: root._fgColor
            spinning: root.iconSpin
        }

        Text {
            visible: root.text !== ""
            Layout.alignment: Qt.AlignVCenter
            text: root.text
            color: root._fgColor
            font.family: Theme.fontFamily
            font.pixelSize: root._fontSize
            font.bold: true
            elide: Text.ElideRight
        }

        Rectangle {
            visible: root.indicatorVisible
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 6
            Layout.preferredHeight: 6
            radius: 3
            color: root._fgColor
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
        onClicked: root._triggerClick()
    }

    Keys.onPressed: event => {
        if (!root.enabled) return
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (!event.isAutoRepeat) {
                root._keyPressed = true
            }
            event.accepted = true
        }
    }

    Keys.onReleased: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (root._keyPressed) {
                root._keyPressed = false
                root._triggerClick()
            }
            event.accepted = true
        }
    }

    onActiveFocusChanged: {
        if (!activeFocus && _keyPressed) {
            _keyPressed = false
        }
    }

    QsTooltip {
        visible: hov.hovered && root.tooltipText !== ""
        text: root.tooltipText
    }
}
