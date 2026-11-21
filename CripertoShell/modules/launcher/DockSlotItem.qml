import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland

Item {
    id: slotRoot

    required property var modelData
    required property int index
    required property var screenScope
    required property var surfaceRoot
    required property var previewMenu

    property bool overlayMode: false
    property Item dockHitArea: null
    property Item itemsArea: null
    property Item overlayItemsArea: null
    property Item cardItem: null
    property var cursorPosProc: null
    property var dropCommitTimer: null

    readonly property var item: modelData
    readonly property bool isSeparator: !!(modelData && modelData.isSeparator)
    readonly property bool hasInstance: !isSeparator && item && item.toplevels && item.toplevels.length > 0
    readonly property string fallbackIcon: (!isSeparator && item && item.windowClass) ? item.windowClass : ""

    readonly property bool _isDragged: screenScope.dragSourceIdx === index
    readonly property bool _canDrag: !isSeparator && modelData && modelData.pinned && !DockConfig.lockPinned

    readonly property int _visualIdx: {
        if (!screenScope.dragActive) return index
        if (isSeparator || !modelData || !modelData.pinned) return index
        if (index === screenScope.dragSourceIdx) return index
        var src = screenScope.dragSourceIdx
        var tgt = screenScope.dragTargetIdx
        if (src < tgt) {
            if (index > src && index <= tgt) return index - 1
        } else if (src > tgt) {
            if (index >= tgt && index < src) return index + 1
        }
        return index
    }
    readonly property real _reflowDelta: screenScope.dragActive ? (_visualIdx - index) * screenScope._cellPitch : 0
    property real _reflowOff: 0
    on_ReflowDeltaChanged: {
        if (_isDragged || !screenScope.dragActive) {
            _reflowOff = 0
            return
        }
        _reflowOff = _reflowDelta
    }
    Behavior on _reflowOff {
        enabled: Theme.animationsEnabled && !slotRoot._isDragged && slotRoot.screenScope.dragActive
        NumberAnimation { duration: slotRoot.screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
    }

    readonly property real currentScale: (screenScope._magData.scales && screenScope._magData.scales.length > index)
        ? screenScope._magData.scales[index]
        : 1.0
    readonly property real currentCenter: (screenScope._magData.centers && screenScope._magData.centers.length > index)
        ? screenScope._magData.centers[index]
        : 0

    readonly property int _sepFullW: surfaceRoot.isHorizontal ? screenScope._sepSize : (screenScope._effectiveIconSize + 8)
    readonly property int _sepFullH: surfaceRoot.isHorizontal ? (screenScope._effectiveIconSize + 8) : screenScope._sepSize
    property real _sepAnimW: isSeparator ? (screenScope._showSep ? _sepFullW : 0) : (screenScope._effectiveIconSize + 8)
    property real _sepAnimH: isSeparator ? (screenScope._showSep ? _sepFullH : 0) : (screenScope._effectiveIconSize + 8)
    Behavior on _sepAnimW { enabled: !slotRoot.overlayMode && Theme.animationsEnabled && slotRoot.isSeparator; NumberAnimation { duration: slotRoot.screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }
    Behavior on _sepAnimH { enabled: !slotRoot.overlayMode && Theme.animationsEnabled && slotRoot.isSeparator; NumberAnimation { duration: slotRoot.screenScope._animDragHoverDuration; easing.type: Easing.OutCubic } }

    readonly property real _sepDim: screenScope._showSep ? screenScope._sepSize : 0
    readonly property real _baseDim: isSeparator ? _sepDim : (screenScope._effectiveIconSize + 8)

    Layout.preferredWidth: overlayMode ? 0 : ((DockConfig.macosAnimation && !isSeparator) ? Math.round((screenScope._effectiveIconSize + 8) * currentScale) : _sepAnimW)
    Layout.preferredHeight: overlayMode ? 0 : ((DockConfig.macosAnimation && !isSeparator) ? Math.round((screenScope._effectiveIconSize + 8) * currentScale) : _sepAnimH)
    Layout.alignment: {
        switch (surfaceRoot.myPosition) {
            case "bottom": return Qt.AlignBottom
            case "top":    return Qt.AlignTop
            case "left":   return Qt.AlignLeft
            case "right":  return Qt.AlignRight
            default:       return Qt.AlignBottom
        }
    }

    implicitWidth: overlayMode ? (surfaceRoot.isHorizontal ? _baseDim : (screenScope._effectiveIconSize + 8)) : 0
    implicitHeight: overlayMode ? (surfaceRoot.isHorizontal ? (screenScope._effectiveIconSize + 8) : _baseDim) : 0

    readonly property real _startOff: {
        if (!overlayMode) return 0
        if (screenScope._isOverflowingFloor) {
            return screenScope._pad - screenScope._animatedScrollOffset
        }
        var cardLen = surfaceRoot.isHorizontal ? (cardItem ? cardItem.width : 0) : (cardItem ? cardItem.height : 0)
        var restLen = 0
        if (screenScope._magData.w0) {
            for (var w = 0; w < screenScope._magData.w0.length; w++) {
                restLen += screenScope._magData.w0[w] + screenScope._effectiveIconSpacing
            }
            if (restLen > 0) restLen -= screenScope._effectiveIconSpacing
        }
        return Math.max(screenScope._pad, (cardLen - restLen) / 2)
    }

    x: overlayMode
        ? (surfaceRoot.isHorizontal
            ? Math.round(_startOff + currentCenter - width / 2)
            : (surfaceRoot.myPosition === "right"
                ? (parent.width - Math.round((screenScope._baseThick + width) / 2))
                : Math.round((screenScope._baseThick - width) / 2)))
        : 0
    y: overlayMode
        ? (surfaceRoot.isHorizontal
            ? (surfaceRoot.myPosition === "top"
                ? Math.round((screenScope._baseThick - height) / 2)
                : (parent.height - Math.round((screenScope._baseThick + height) / 2)))
            : Math.round(_startOff + currentCenter - height / 2))
        : 0

    transformOrigin: {
        if (!overlayMode) return Item.Center
        switch (surfaceRoot.myPosition) {
            case "bottom": return Item.Bottom
            case "top":    return Item.Top
            case "left":   return Item.Left
            case "right":  return Item.Right
            default:       return Item.Bottom
        }
    }

    visible: overlayMode
        ? (!isSeparator || screenScope._showSep || currentScale > 0.5)
        : (!isSeparator || screenScope._showSep || _sepAnimW > 0.5)

    z: _isDragged ? 100 : Math.round(currentScale * 10)
    scale: overlayMode
        ? (isSeparator ? 1.0 : (_isDragged ? currentScale * 1.08 : currentScale))
        : (_isDragged ? 1.08 : 1.0)
    Behavior on scale {
        enabled: Theme.animationsEnabled && (!slotRoot.overlayMode || slotRoot._isDragged)
        NumberAnimation { duration: slotRoot.screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
    }

    transform: Translate {
        readonly property real _safeAxisDrag: (slotRoot.overlayMode && slotRoot._isDragged && slotRoot.overlayItemsArea)
            ? Math.max(-(slotRoot.x - slotRoot.screenScope._pad), Math.min((slotRoot.overlayItemsArea.width - slotRoot.width - slotRoot.screenScope._pad) - slotRoot.x, slotRoot.screenScope.dragAxisOffset))
            : slotRoot.screenScope.dragAxisOffset
        readonly property real _safeVertDrag: (slotRoot.overlayMode && slotRoot._isDragged && slotRoot.overlayItemsArea)
            ? Math.max(-(slotRoot.y - slotRoot.screenScope._pad), Math.min((slotRoot.overlayItemsArea.height - slotRoot.height - slotRoot.screenScope._pad) - slotRoot.y, slotRoot.screenScope.dragAxisOffset))
            : slotRoot.screenScope.dragAxisOffset
        x: slotRoot.surfaceRoot.isHorizontal
            ? (slotRoot._isDragged ? _safeAxisDrag : slotRoot._reflowOff)
            : (slotRoot._isDragged ? slotRoot.screenScope.dragPerpOffset : 0)
        y: slotRoot.surfaceRoot.isHorizontal
            ? (slotRoot._isDragged ? slotRoot.screenScope.dragPerpOffset : 0)
            : (slotRoot._isDragged ? _safeVertDrag : slotRoot._reflowOff)
    }

    readonly property var _animRegistry: overlayMode ? screenScope._overlayAnimatedIds : screenScope._animatedIds
    readonly property bool _initVisible: !modelData || modelData.closing || modelData.pinned || isSeparator || !screenScope._settled || !!_animRegistry[modelData.appId]
    property real _animScale: _initVisible ? 1.0 : 0.0
    property real _animOpacity: _initVisible ? 1.0 : 0.0

    NumberAnimation {
        id: _spawnScaleAnim
        target: slotRoot
        property: "_animScale"
        to: 1.0
        duration: Math.max(60, Math.round(slotRoot.screenScope._animSpawnCloseDuration * 0.60))
        easing.type: Easing.OutBack
    }
    NumberAnimation {
        id: _spawnFadeAnim
        target: slotRoot
        property: "_animOpacity"
        to: 1.0
        duration: Math.max(40, Math.round(slotRoot.screenScope._animSpawnCloseDuration * 0.45))
        easing.type: Easing.OutCubic
    }
    Timer {
        id: _spawnDelayTimer
        interval: 50
        repeat: false
        onTriggered: {
            _spawnScaleAnim.restart()
            _spawnFadeAnim.restart()
        }
    }

    NumberAnimation {
        id: _closeScaleAnim
        target: slotRoot
        property: "_animScale"
        from: 1.0
        to: 0
        duration: slotRoot.screenScope._animSpawnCloseDuration
        easing.type: Easing.InBack
        onFinished: if (!slotRoot.overlayMode) _purgeDelayTimer.restart()
    }
    NumberAnimation {
        id: _closeFadeAnim
        target: slotRoot
        property: "_animOpacity"
        to: 0
        duration: Math.round(slotRoot.screenScope._animSpawnCloseDuration * 0.75)
        easing.type: Easing.InCubic
    }
    Timer {
        id: _purgeDelayTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (!slotRoot.modelData) return
            var aid = slotRoot.modelData.appId
            if (!slotRoot.screenScope._purgeGuard[aid]) {
                slotRoot.screenScope._purgeGuard[aid] = true
                slotRoot.screenScope._purgeClosing(aid)
            }
        }
    }

    onModelDataChanged: {
        if (overlayMode && modelData && modelData.closing) {
            _closeScaleAnim.restart()
            _closeFadeAnim.restart()
        }
    }

    Component.onCompleted: {
        if (!modelData || modelData.pinned || isSeparator) return
        if (modelData.closing) {
            _closeScaleAnim.start()
            _closeFadeAnim.start()
            return
        }
        var reg = overlayMode ? screenScope._overlayAnimatedIds : screenScope._animatedIds
        if (reg[modelData.appId]) return
        reg[modelData.appId] = true
        if (!screenScope._settled) return

        _animScale = 0.0
        _animOpacity = 0.0
        _spawnDelayTimer.restart()
    }

    Component.onDestruction: {
        if (overlayMode) return
        if (screenScope.pressedIndex === slotRoot.index) {
            screenScope.pressedIndex = -1
        }
        if (screenScope.dragSourceIdx === slotRoot.index && dropCommitTimer && !dropCommitTimer.running) {
            screenScope._resetDragState()
        }
    }

    Rectangle {
        visible: slotRoot.isSeparator && (slotRoot.overlayMode || !DockConfig.macosAnimation)
        anchors.centerIn: parent
        width: slotRoot.surfaceRoot.isHorizontal ? 1 : Math.round((slotRoot.screenScope._effectiveIconSize + 8) * 0.55)
        height: slotRoot.surfaceRoot.isHorizontal ? Math.round((slotRoot.screenScope._effectiveIconSize + 8) * 0.55) : 1
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
        radius: 1
        opacity: slotRoot.screenScope._showSep ? 1.0 : 0.0
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: slotRoot.screenScope._animDragHoverDuration; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        id: itemMa
        anchors.fill: parent
        enabled: !slotRoot.overlayMode
        visible: !slotRoot.overlayMode
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: slotRoot._isDragged ? Qt.DragMoveCursor : Qt.PointingHandCursor
        readonly property bool containsPress: pressed && containsMouse
        hoverEnabled: !slotRoot.overlayMode

        property real _pressStartX: 0
        property real _pressStartY: 0
        property real _pressStartAxis: 0
        property real _pressStartPerp: 0

        function _beginDrag(startX, startY) {
            if (!slotRoot._canDrag || slotRoot.screenScope.dragActive) return
            slotRoot.previewMenu.close()
            slotRoot.screenScope._dragMode = true
            slotRoot.screenScope.dragSnapping = false
            slotRoot.screenScope.dragSourceIdx = slotRoot.index
            slotRoot.screenScope.dragTargetIdx = slotRoot.index
            slotRoot.screenScope.dragAxisOffset = 0
            slotRoot.screenScope.dragPerpOffset = 0
            var p = mapToItem(slotRoot.itemsArea, startX, startY)
            _pressStartAxis = slotRoot.surfaceRoot.isHorizontal ? p.x : p.y
            _pressStartPerp = slotRoot.surfaceRoot.isHorizontal ? p.y : p.x
        }

        onPressed: (mouse) => {
            _pressStartX = mouse.x
            _pressStartY = mouse.y
            if (mouse.button === Qt.LeftButton) {
                slotRoot.screenScope.pressedIndex = slotRoot.index
            }
        }

        onPressedChanged: {
            if (!pressed && slotRoot.screenScope.pressedIndex === slotRoot.index) {
                slotRoot.screenScope.pressedIndex = -1
            }
        }

        pressAndHoldInterval: 220
        onPressAndHold: (mouse) => {
            if (mouse.button === Qt.LeftButton && slotRoot._canDrag && !slotRoot.screenScope.dragActive) {
                _beginDrag(_pressStartX, _pressStartY)
            }
        }

        onPositionChanged: (mouse) => {
            if (!slotRoot.itemsArea || !slotRoot.dockHitArea) return
            var pArea = mapToItem(slotRoot.itemsArea, mouse.x, mouse.y)
            var curAxis = slotRoot.surfaceRoot.isHorizontal ? pArea.x : pArea.y
            var curPerp = slotRoot.surfaceRoot.isHorizontal ? pArea.y : pArea.x
            slotRoot.screenScope._mouseCoordFromCenter = slotRoot.surfaceRoot.isHorizontal
                ? (pArea.x - slotRoot.dockHitArea.width / 2)
                : (pArea.y - slotRoot.dockHitArea.height / 2)

            if (pressed && (mouse.buttons & Qt.LeftButton) && !slotRoot.screenScope.dragActive && slotRoot._canDrag) {
                var diffAxis = slotRoot.surfaceRoot.isHorizontal ? (mouse.x - _pressStartX) : (mouse.y - _pressStartY)
                if (Math.abs(diffAxis) > 6) {
                    _beginDrag(_pressStartX, _pressStartY)
                }
            }

            if (slotRoot.screenScope.dragActive && slotRoot.screenScope.dragSourceIdx === slotRoot.index && !slotRoot.screenScope.dragSnapping) {
                var rawDeltaAxis = curAxis - _pressStartAxis
                var deltaAxis = slotRoot.screenScope._clampDragAxisOffset(rawDeltaAxis, slotRoot.index)
                var deltaPerp = curPerp - _pressStartPerp
                slotRoot.screenScope.dragAxisOffset = deltaAxis
                slotRoot.screenScope.dragPerpOffset = Math.max(-18, Math.min(18, deltaPerp * 0.35))

                var slotShift = Math.round(deltaAxis / slotRoot.screenScope._cellPitch)
                var tgt = Math.max(slotRoot.screenScope._pinnedIndexStart, Math.min(slotRoot.screenScope._pinnedIndexEnd, slotRoot.screenScope.dragSourceIdx + slotShift))
                slotRoot.screenScope.dragTargetIdx = tgt
            }
        }

        onReleased: (mouse) => {
            if (slotRoot.screenScope.pressedIndex === slotRoot.index) {
                slotRoot.screenScope.pressedIndex = -1
            }
            if (slotRoot.screenScope.dragActive && slotRoot.screenScope.dragSourceIdx === slotRoot.index) {
                var src = slotRoot.screenScope.dragSourceIdx
                var tgt = slotRoot.screenScope.dragTargetIdx
                var items = slotRoot.screenScope.dockItems
                var srcId = (items[src] && items[src].appId) ? items[src].appId : ""
                var tgtId = (items[tgt] && items[tgt].appId) ? items[tgt].appId : ""

                var snapDelta = (tgt - src) * slotRoot.screenScope._cellPitch
                slotRoot.screenScope._snapDragTo(snapDelta)

                if (slotRoot.dropCommitTimer) {
                    slotRoot.dropCommitTimer.srcAppId = srcId
                    slotRoot.dropCommitTimer.tgtAppId = tgtId
                    slotRoot.dropCommitTimer.restart()
                }
            }
        }

        onCanceled: {
            if (slotRoot.screenScope.pressedIndex === slotRoot.index) {
                slotRoot.screenScope.pressedIndex = -1
            }
            if (slotRoot.screenScope.dragActive && slotRoot.screenScope.dragSourceIdx === slotRoot.index) {
                slotRoot.screenScope._resetDragState()
            }
        }

        onClicked: (mouse) => {
            if (slotRoot.screenScope.dragActive || slotRoot.isSeparator) return
            if (mouse.button === Qt.LeftButton) {
                if (slotRoot.previewMenu.isMenuMode) slotRoot.previewMenu.close()
                if (slotRoot.hasInstance) {
                    var addr = slotRoot.item.toplevels[0].address || ""
                    if (addr) {
                        if (!addr.startsWith("0x")) addr = "0x" + addr
                        if (DockConfig.focusRestoreCursor && slotRoot.cursorPosProc) {
                            slotRoot.cursorPosProc.pendingAddr = addr
                            slotRoot.cursorPosProc.command = ["hyprctl", "cursorpos"]
                            slotRoot.cursorPosProc.running = false
                            slotRoot.cursorPosProc.running = true
                        } else {
                            Hyprland.dispatch("hl.dsp.focus({window=\"address:" + addr + "\"})")
                        }
                    }
                } else if (slotRoot.item && slotRoot.item.app) {
                    AppService.launch(slotRoot.item.app)
                }
            } else if (mouse.button === Qt.MiddleButton) {
                if (slotRoot.hasInstance) {
                    previewOpenTimer.stop()
                    var force = (mouse.modifiers & Qt.ShiftModifier) !== 0
                    var targetAddr = ""

                    if (slotRoot.previewMenu.active && slotRoot.previewMenu.currentItem === slotRoot.item && slotRoot.previewMenu.windows.length > 0) {
                        targetAddr = slotRoot.previewMenu.windows[0].address
                        slotRoot.previewMenu.closeWindow(targetAddr, force)
                    } else {
                        if (slotRoot.previewMenu.active) slotRoot.previewMenu.closeImmediate()
                        var tls = slotRoot.item.toplevels || []
                        var live = ({})
                        var activeTls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
                        for (var li = 0; li < activeTls.length; li++) {
                            var la = activeTls[li].address || ""
                            if (la && !la.startsWith("0x")) la = "0x" + la
                            if (la) live[la] = true
                        }
                        for (var t = 0; t < tls.length; t++) {
                            var tAddr = tls[t].address || ""
                            if (tAddr && !tAddr.startsWith("0x")) tAddr = "0x" + tAddr
                            if (tAddr && live[tAddr]) {
                                targetAddr = tAddr
                                break
                            }
                        }
                        if (!targetAddr && tls.length > 0) {
                            targetAddr = tls[0].address || ""
                            if (targetAddr && !targetAddr.startsWith("0x")) targetAddr = "0x" + targetAddr
                        }
                        if (targetAddr) {
                            if (force)
                                Hyprland.dispatch("hl.dsp.window.kill({window=\"address:" + targetAddr + "\"})")
                            else
                                Hyprland.dispatch("hl.dsp.window.close({window=\"address:" + targetAddr + "\"})")
                        }
                    }
                }
            } else if (mouse.button === Qt.RightButton) {
                var curId = slotRoot.previewMenu.currentItem ? (slotRoot.previewMenu.currentItem.appId || slotRoot.previewMenu.currentItem.windowClass) : null
                var thisId = slotRoot.item ? (slotRoot.item.appId || slotRoot.item.windowClass) : null
                if (slotRoot.previewMenu.isMenuMode && curId && thisId && curId === thisId) {
                    slotRoot.previewMenu.close()
                    return
                }
                var pos = slotRoot.mapToItem(null, slotRoot.width / 2, slotRoot.height / 2)
                slotRoot.previewMenu.openMenuFor(slotRoot.item, slotRoot.screenScope.modelData,
                                                 pos.x, pos.y, slotRoot.surfaceRoot.myPosition,
                                                 slotRoot.screenScope._previewOffset)
            }
        }
    }

    Timer {
        id: previewOpenTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (!DockConfig.showWindowPreviews) return
            if (!slotRoot.hasInstance) return
            if (slotRoot.modelData && slotRoot.modelData.closing) return
            if (slotRoot.previewMenu.isMenuMode) return
            var pos = slotRoot.mapToItem(null, slotRoot.width / 2, slotRoot.height / 2)
            slotRoot.previewMenu.openFor(slotRoot.item, slotRoot.screenScope.modelData,
                                         pos.x, pos.y, slotRoot.surfaceRoot.myPosition,
                                         slotRoot.screenScope._previewOffset)
        }
    }

    HoverHandler {
        id: itemHov
        enabled: !slotRoot.overlayMode
        onHoveredChanged: {
            if (slotRoot.overlayMode) return
            if (slotRoot.screenScope._dragMode) return
            if (slotRoot.previewMenu.isMenuMode) return

            if (hovered) {
                if (DockConfig.showWindowPreviews && slotRoot.hasInstance && !(slotRoot.modelData && slotRoot.modelData.closing)) {
                    slotRoot.previewMenu.cancelClose()
                    previewOpenTimer.stop()
                    var pos = slotRoot.mapToItem(null, slotRoot.width / 2, slotRoot.height / 2)
                    slotRoot.previewMenu.openFor(slotRoot.item, slotRoot.screenScope.modelData,
                                                 pos.x, pos.y, slotRoot.surfaceRoot.myPosition,
                                                 slotRoot.screenScope._previewOffset)
                } else if (slotRoot.previewMenu.active) {
                    slotRoot.previewMenu.cancelClose()
                    previewOpenTimer.stop()
                    slotRoot.previewMenu.scheduleClose()
                }
            } else {
                previewOpenTimer.stop()
            }
        }
    }

    onHasInstanceChanged: {
        if (!overlayMode && hasInstance && item && item.appId) {
            AppService.markFinished(item.appId)
        }
    }

    Loader {
        anchors.centerIn: parent
        active: !slotRoot.isSeparator && (slotRoot.overlayMode || !DockConfig.macosAnimation)
        sourceComponent: DockIconVisual {
            item: slotRoot.item
            effectiveIconSize: slotRoot.screenScope._effectiveIconSize
            isLaunching: AppService.isAppLaunching(slotRoot.item.appId, slotRoot.fallbackIcon)
            renderScale: slotRoot.overlayMode ? Math.max(2.0, DockConfig.macosScale) : 1.0
            isPressed: slotRoot.overlayMode
                ? (slotRoot.screenScope.pressedIndex === slotRoot.index && !DockConfig.macosAnimation)
                : itemMa.containsPress
            closeScale: slotRoot._animScale
            closeOpacity: slotRoot._animOpacity
            fallbackIcon: slotRoot.fallbackIcon
            hovered: slotRoot.overlayMode ? false : itemHov.hovered
            showIndicators: true
            effectivePosition: slotRoot.surfaceRoot.myPosition
            isHorizontal: slotRoot.surfaceRoot.isHorizontal
        }
    }
}
