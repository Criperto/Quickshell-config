import QtQuick
import CripertoShell 1.0

Rectangle {
    id: root

    property var listView: null
    property real containerHeight: 0
    property real scrollbarReservedSpace: 0
    property real itemTop: 0
    property real itemHeight: 48
    property real defaultRowHeight: 48
    property real baseRadius: 10
    property real expandedRadius: 14
    property bool showIndicator: true
    property bool cardAnimating: false
    property bool highContrastMode: false

    readonly property int curIdx: listView ? listView.currentIndex : -1
    readonly property real targetH: itemHeight
    readonly property real maxTargetY: Math.max(0, containerHeight - targetH)
    readonly property real targetY: Math.max(0, Math.min(maxTargetY, itemTop - (listView ? listView.targetContentY : 0)))
    readonly property real targetW: listView ? (listView.width - scrollbarReservedSpace) : 0

    readonly property real distY: Math.abs(targetY - y)
    readonly property real maxAnimatedDist: defaultRowHeight * 8
    readonly property bool isInstantJump: distY > maxAnimatedDist || Boolean(listView && listView._isWrapJump)
    readonly property real effectiveSpring: 8.5 + Math.min(1.0, (distY || 0) / 320) * 2.5
    readonly property real effectiveDamping: 0.65 + Math.min(1.0, (distY || 0) / 320) * 0.08
    readonly property bool isAtBottom: Boolean(listView && listView.count > 0 && curIdx >= 0 && (targetY + targetH >= Math.floor(containerHeight - 4)))
    readonly property real targetBottomRadius: (isAtBottom && baseRadius < expandedRadius)
        ? expandedRadius
        : baseRadius
    property real currentBottomRadius: targetBottomRadius

    readonly property bool _animEnabled: Theme.animationsEnabled
        && !GamemodeService.gamemodeActive
        && !Boolean(listView && listView._modelResetting)
        && !isInstantJump
        && !cardAnimating

    y: targetY
    width: targetW
    height: targetH
    topLeftRadius: baseRadius
    topRightRadius: baseRadius
    bottomLeftRadius: currentBottomRadius
    bottomRightRadius: currentBottomRadius
    color: Qt.hsva(Theme.accent.hsvHue,
                   Math.min(1, Theme.accent.hsvSaturation),
                   Math.min(1, Theme.accent.hsvValue),
                   root.highContrastMode ? 0.75 : 0.18)
    visible: Boolean(listView && listView.count > 0 && curIdx >= 0)

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 150 }
    }

    Behavior on y {
        enabled: root._animEnabled
        SpringAnimation {
            spring: (root.effectiveSpring !== undefined && !isNaN(root.effectiveSpring)) ? root.effectiveSpring : 8.5
            damping: (root.effectiveDamping !== undefined && !isNaN(root.effectiveDamping)) ? root.effectiveDamping : 0.65
            mass: 0.75
            epsilon: 0.50
        }
    }
    Behavior on height {
        enabled: root._animEnabled
        SpringAnimation {
            spring: 8.5
            damping: 0.65
            mass: 0.75
            epsilon: 0.50
        }
    }
    Behavior on width {
        enabled: root._animEnabled
        SpringAnimation {
            spring: 8.5
            damping: 0.65
            mass: 0.75
            epsilon: 0.50
        }
    }
    Behavior on currentBottomRadius {
        enabled: root._animEnabled
        SpringAnimation {
            spring: 12.0
            damping: 0.70
            mass: 0.60
            epsilon: 0.25
        }
    }

    Rectangle {
        visible: root.showIndicator
        width: 3
        height: 22
        radius: Math.min(2, root.baseRadius)
        color: root.highContrastMode ? Theme.textOn(Theme.accent) : Theme.accent
        anchors {
            left: parent.left
            leftMargin: Math.round(3 + Math.max(0, root.baseRadius - 6) * 0.25)
            verticalCenter: parent.verticalCenter
        }
        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }
    }
}
