import QtQuick
import QtQuick.Controls
import CripertoShell 1.0

ListView {
    id: root

    property real defaultRowHeight: 48
    property var itemTopProvider: null
    property var itemHeightProvider: null
    property bool scrollbarSuppressed: false
    property bool suppressScrollReset: false
    property int targetIndex: -1
    readonly property real reservedSpace: launcherSb.reservedSpace

    property real targetContentY: 0
    property int _prevIndex: 0
    property bool _isWrapJump: false
    property bool _modelResetting: false
    property bool _rapidScrolling: false
    property real _lastWheelTime: 0
    property int _wheelBurstCount: 0
    property real lastGlobalX: -1
    property real lastGlobalY: -1
    property bool mouseNavActive: false
    property int hoveredIndex: -1
    property bool _destroyed: false

    Component.onDestruction: {
        root._destroyed = true
        rapidScrollTimer.stop()
    }

    onTargetIndexChanged: {
        if (targetIndex >= 0 && currentIndex !== targetIndex) {
            currentIndex = targetIndex
        }
    }

    signal itemHovered(int index)
    signal wheelSelectIndex(int index, int direction)
    signal horizontalWheel(real deltaX)

    clip: false
    reuseItems: true
    interactive: false
    highlight: null
    highlightFollowsCurrentItem: false

    function resetMouseNav() {
        root.mouseNavActive = false
        root.hoveredIndex = -1
        root.lastGlobalX = -1
        root.lastGlobalY = -1
    }

    function handleItemEnter(idx) {
        if (idx < 0 || idx >= root.count) return
        root.hoveredIndex = idx
        if (root.mouseNavActive) {
            root.itemHovered(idx)
        }
    }

    function handleItemExit(idx) {
        if (root.hoveredIndex === idx) {
            root.hoveredIndex = -1
        }
    }

    function handleItemHover(idx, mouse, mouseAreaItem) {
        if (idx < 0 || idx >= root.count) return
        root.hoveredIndex = idx
        var pt = mouseAreaItem.mapToItem(null, mouse.x, mouse.y)
        if (lastGlobalX < 0 || lastGlobalY < 0) {
            lastGlobalX = pt.x
            lastGlobalY = pt.y
            return
        }
        var dx = Math.abs(pt.x - lastGlobalX)
        var dy = Math.abs(pt.y - lastGlobalY)
        if (dx > 2 || dy > 2) {
            lastGlobalX = pt.x
            lastGlobalY = pt.y
            mouseNavActive = true
            root.itemHovered(idx)
        }
    }

    function registerNavKey() {
        root.mouseNavActive = false
        var now = Date.now()
        var dt = now - root._lastWheelTime
        root._lastWheelTime = now
        if (dt < 90) {
            root._wheelBurstCount++
            if (root._wheelBurstCount >= 3) {
                root._rapidScrolling = true
                rapidScrollTimer.restart()
            }
        } else {
            root._wheelBurstCount = 0
        }
    }

    function getItemTop(idx) {
        if (root.itemTopProvider) return root.itemTopProvider(idx)
        return idx >= 0 ? idx * root.defaultRowHeight : 0
    }

    function getItemHeight(idx) {
        if (root.itemHeightProvider) return root.itemHeightProvider(idx)
        return root.defaultRowHeight
    }

    function getItemIndexAt(absY) {
        if (root.count <= 0) return -1
        if (!root.itemHeightProvider) {
            return Math.max(0, Math.min(root.count - 1, Math.floor(absY / root.defaultRowHeight)))
        }
        var top = 0
        for (var i = 0; i < root.count; i++) {
            var h = getItemHeight(i)
            if (absY >= top && absY < top + h) return i
            top += h
        }
        return Math.max(0, root.count - 1)
    }

    function firstVisibleIndex() {
        if (root.count <= 0) return 0
        return Math.max(0, getItemIndexAt(targetContentY + 2))
    }

    function ensureIndexVisible(idx, immediate) {
        if (count <= 0 || idx < 0) {
            targetContentY = 0
            if (immediate) contentY = 0
            return
        }
        var itemTop = getItemTop(idx)
        var itemH = getItemHeight(idx)
        var itemBottom = itemTop + itemH
        var viewH = root.height
        var totalContentH = root.itemHeightProvider ? root.contentHeight : (count * root.defaultRowHeight)
        var maxScroll = Math.max(0, totalContentH - viewH)

        var newY = targetContentY
        if (itemBottom > targetContentY + viewH) {
            newY = itemBottom - viewH
        } else if (itemTop < targetContentY) {
            newY = itemTop
        }
        newY = Math.max(0, Math.min(maxScroll, newY))

        targetContentY = newY
        contentY = newY
    }

    onCurrentIndexChanged: {
        if (count > 2 && Math.abs(currentIndex - _prevIndex) >= count - 1) {
            _isWrapJump = true
            ensureIndexVisible(currentIndex, true)
            Qt.callLater(function() { if (!root._destroyed) _isWrapJump = false })
        } else {
            ensureIndexVisible(currentIndex, false)
        }
        _prevIndex = currentIndex
    }

    onModelChanged: {
        if (root.suppressScrollReset) {
            if (root.targetIndex >= 0 && root.targetIndex < root.count) {
                if (root.currentIndex !== root.targetIndex) {
                    root.currentIndex = root.targetIndex
                }
                ensureIndexVisible(root.currentIndex, true)
                _prevIndex = root.currentIndex
            }
            return
        }
        _modelResetting = true
        var nextIdx = (root.targetIndex >= 0 && root.targetIndex < root.count) ? root.targetIndex : 0
        _prevIndex = nextIdx
        targetContentY = 0
        contentY = 0
        if (root.targetIndex >= 0 && root.targetIndex < root.count && root.currentIndex !== root.targetIndex) {
            root.currentIndex = root.targetIndex
        }
        Qt.callLater(function() { if (!root._destroyed) _modelResetting = false })
    }

    Behavior on contentY {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._modelResetting && !root._isWrapJump
        SpringAnimation {
            spring: root._rapidScrolling ? 16.0 : 10.0
            damping: root._rapidScrolling ? 0.85 : 0.65
            mass: 1.00
            epsilon: 0.25
        }
    }

    Timer {
        id: rapidScrollTimer
        interval: 100
        onTriggered: {
            root._rapidScrolling = false
            root._wheelBurstCount = 0
        }
    }

    MouseArea {
        anchors.fill: parent
        propagateComposedEvents: true
        onWheel: function(wheel) {
            var now = Date.now()
            var dt = now - root._lastWheelTime
            root._lastWheelTime = now

            if (dt < 45) {
                root._wheelBurstCount++
                if (root._wheelBurstCount >= 4) {
                    root._rapidScrolling = true
                    rapidScrollTimer.restart()
                }
            } else {
                root._wheelBurstCount = 0
                root._rapidScrolling = false
            }

            if (root.count <= 0) { wheel.accepted = false; return }

            if (wheel.angleDelta.y !== 0) {
                var viewH = root.height
                var totalContentH = root.itemHeightProvider ? root.contentHeight : (root.count * root.defaultRowHeight)
                var maxScroll = Math.max(0, totalContentH - viewH)
                var curIdx = root.currentIndex

                var cursorY = Math.max(0, Math.min(root.height - 1, wheel.y))
                var pt = root.mapToItem(null, wheel.x, wheel.y)
                root.lastGlobalX = pt.x
                root.lastGlobalY = pt.y
                root.mouseNavActive = true

                if (maxScroll > 0) {
                    var steps = Math.max(1, Math.round(Math.abs(wheel.angleDelta.y) / 120))
                    var scrollDelta = steps * root.defaultRowHeight

                    if (wheel.angleDelta.y < 0) {
                        var oldTarget = root.targetContentY
                        var newTarget = Math.min(maxScroll, oldTarget + scrollDelta)
                        if (newTarget !== oldTarget) {
                            root.targetContentY = newTarget
                            root.contentY = newTarget
                            root.wheelSelectIndex(root.getItemIndexAt(newTarget + cursorY), 1)
                        } else {
                            root.wheelSelectIndex(Math.min(root.count - 1, curIdx + 1), 1)
                        }
                    } else {
                        var oldTargetUp = root.targetContentY
                        var newTargetUp = Math.max(0, oldTargetUp - scrollDelta)
                        if (newTargetUp !== oldTargetUp) {
                            root.targetContentY = newTargetUp
                            root.contentY = newTargetUp
                            root.wheelSelectIndex(root.getItemIndexAt(newTargetUp + cursorY), -1)
                        } else {
                            root.wheelSelectIndex(Math.max(0, curIdx - 1), -1)
                        }
                    }
                } else {
                    if (wheel.angleDelta.y < 0) {
                        root.wheelSelectIndex(curIdx >= root.count - 1 ? 0 : curIdx + 1, 1)
                    } else {
                        root.wheelSelectIndex(curIdx <= 0 ? root.count - 1 : curIdx - 1, -1)
                    }
                }
            } else if (wheel.angleDelta.x !== 0) {
                root.horizontalWheel(wheel.angleDelta.x)
            } else {
                wheel.accepted = false
            }
        }
        onClicked: function(mouse) { mouse.accepted = false }
    }

    ScrollBar.vertical: CustomScrollBar {
        id: launcherSb
        thickness: 3
        gap: 3
        thumbOpacity: 0.65
        interactive: false
        suppressed: root.scrollbarSuppressed
    }
}
