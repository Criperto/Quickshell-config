import QtQuick
import CripertoShell 1.0

Rectangle {
    id: root

    property var listView: null
    property real containerHeight: 0
    property real scrollbarReservedSpace: 0
    property real itemTop: 0
    property real itemLeft: 0
    property real itemWidth: -1
    property real itemHeight: 48
    property real defaultRowHeight: 48
    property real baseRadius: 10
    property real expandedRadius: 14
    property bool showIndicator: true
    property bool cardAnimating: false
    property bool highContrastMode: false
    property bool gridMode: false

    readonly property int curIdx: listView ? listView.currentIndex : -1
    readonly property real targetH: itemHeight
    readonly property real maxTargetY: Math.max(0, containerHeight - targetH)
    readonly property real targetY: Math.max(0, Math.min(maxTargetY, itemTop - (listView ? listView.targetContentY : 0)))
    readonly property real targetW: itemWidth >= 0 ? itemWidth : (listView ? (listView.width - scrollbarReservedSpace) : 0)

    property real _lastJumpDist: 0
    property real _prevTargetY: 0
    property bool _modeTransitioning: false
    property bool _lastGridMode: false
    readonly property real maxAnimatedDist: defaultRowHeight * 8
    readonly property bool isInstantJump: !_modeTransitioning && (_lastJumpDist > maxAnimatedDist || Boolean(listView && listView._isWrapJump))
    readonly property real _jumpSpring: _modeTransitioning
        ? 10.0
        : (10.0 + Math.min(1.0, (_lastJumpDist || 0) / 320) * 3.0)
    readonly property real _jumpDamping: _modeTransitioning
        ? 0.65
        : (0.65 + Math.min(1.0, (_lastJumpDist || 0) / 320) * 0.08)
    readonly property bool isAtBottom: Boolean(listView && listView.count > 0 && curIdx >= 0 && (targetY + targetH >= Math.floor(containerHeight - 4)))
    readonly property real targetBottomRadius: (!gridMode && isAtBottom && baseRadius < expandedRadius)
        ? expandedRadius
        : baseRadius
    property real currentBaseRadius: baseRadius
    property real currentBottomRadius: targetBottomRadius

    readonly property bool _radiusAnimEnabled: Theme.animationsEnabled
        && !GamemodeService.gamemodeActive
        && (root._modeTransitioning || !Boolean(listView && listView._modelResetting))

    readonly property bool _animEnabled: Theme.animationsEnabled
        && !GamemodeService.gamemodeActive
        && (root._modeTransitioning || (!Boolean(listView && listView._modelResetting) && !isInstantJump && !cardAnimating))

    Timer {
        id: modeTransitionTimer
        interval: 340
        repeat: false
        onTriggered: root._modeTransitioning = false
    }

    onGridModeChanged: {
        _lastGridMode = gridMode
        _modeTransitioning = true
        modeTransitionTimer.restart()
        _lastJumpDist = Math.abs(targetY - y)
        _prevTargetY = targetY
    }

    onTargetYChanged: {
        if (_lastGridMode !== gridMode) {
            _lastGridMode = gridMode
            _modeTransitioning = true
            modeTransitionTimer.restart()
        }
        _lastJumpDist = Math.abs(targetY - y)
        _prevTargetY = targetY
        y = targetY
    }
    onCurIdxChanged: {
        if (Math.abs(targetY - _prevTargetY) < 0.5) {
            _lastJumpDist = 0
        }
    }
    Component.onCompleted: {
        _lastGridMode = gridMode
        _prevTargetY = targetY
        y = targetY
    }

    x: gridMode ? itemLeft : 0
    width: targetW
    height: targetH
    topLeftRadius: currentBaseRadius
    topRightRadius: currentBaseRadius
    bottomLeftRadius: currentBottomRadius
    bottomRightRadius: currentBottomRadius
    color: Qt.hsva(Math.max(0, Theme.accent.hsvHue),
                   Math.min(1, Theme.accent.hsvSaturation),
                   Math.min(1, Theme.accent.hsvValue),
                   root.highContrastMode ? 0.75 : (gridMode ? 0.22 : 0.18))
    border.width: gridMode ? 1 : 0
    border.color: gridMode
        ? Qt.hsva(Math.max(0, Theme.accent.hsvHue),
                  Math.min(1, Theme.accent.hsvSaturation),
                  Math.min(1, Theme.accent.hsvValue),
                  root.highContrastMode ? 0.85 : 0.45)
        : "transparent"
    visible: Boolean(listView && listView.count > 0 && curIdx >= 0)

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 150 }
    }
    Behavior on border.color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 150 }
    }

    Behavior on x {
        enabled: root._animEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.00
            epsilon: 0.50
        }
    }
    Behavior on y {
        enabled: root._animEnabled
        SpringAnimation {
            spring: root._jumpSpring
            damping: root._jumpDamping
            mass: 1.00
            epsilon: 0.50
        }
    }
    Behavior on height {
        enabled: root._animEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.00
            epsilon: 0.50
        }
    }
    Behavior on width {
        enabled: root._animEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.00
            epsilon: 0.50
        }
    }
    Behavior on currentBaseRadius {
        enabled: root._radiusAnimEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.00
            epsilon: 0.25
        }
    }
    Behavior on currentBottomRadius {
        enabled: root._radiusAnimEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.00
            epsilon: 0.25
        }
    }

    Rectangle {
        opacity: (root.showIndicator && !root.gridMode) ? 1.0 : 0.0
        visible: opacity > 0.01
        width: 3
        height: 22
        radius: Math.min(2, root.baseRadius)
        color: root.highContrastMode ? Theme.textOn(Theme.accent) : Theme.accent
        anchors {
            left: parent.left
            leftMargin: Math.round(3 + Math.max(0, root.baseRadius - 6) * 0.25)
            verticalCenter: parent.verticalCenter
        }
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }
    }
}
