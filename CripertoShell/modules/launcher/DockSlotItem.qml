import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland

Item {
    id: slotRoot

    required property var modelData
    required property int index
    required property var dockScreenScope
    required property var dockSurfaceRoot
    required property var dockPreviewMenu

    property bool overlayMode: false
    property Item dockHitAreaObj: null
    property Item dockItemsAreaObj: null
    property Item dockOverlayItemsAreaObj: null
    property Item cardItem: null
    property var dockCursorPosProc: null
    property var dockDropCommitTimer: null
    property var dockStackPopup: null
    property var dockTooltip: null

    readonly property var item: modelData
    readonly property bool isSeparator: !!(modelData && modelData.isSeparator)
    readonly property bool isSpecialIcon: !!(modelData && (modelData.isLauncher || modelData.isStack))
    readonly property bool hasInstance: !isSeparator && !isSpecialIcon && item && item.toplevels && item.toplevels.length > 0
    readonly property string fallbackIcon: (!isSeparator && !isSpecialIcon && item && item.windowClass) ? item.windowClass : ""

    readonly property bool _isDragged: dockScreenScope ? (dockScreenScope.dragSourceIdx === index) : false
    readonly property bool _isDragOffEdge: _isDragged && DockConfig.allowDragOffUnpin && !!dockScreenScope && Math.abs(dockScreenScope.dragRawPerpDelta) > 56
    readonly property bool _canDrag: !isSeparator && modelData && modelData.pinned && !modelData.isStack && !modelData.isUserSeparator && !DockConfig.lockPinned

    readonly property int _visualIdx: {
        if (!dockScreenScope || !dockScreenScope.dragActive) return index
        if (isSeparator || !modelData || !modelData.pinned) return index
        if (index === dockScreenScope.dragSourceIdx) return index
        var src = dockScreenScope.dragSourceIdx
        var tgt = dockScreenScope.dragTargetIdx
        if (src < tgt) {
            if (index > src && index <= tgt) return index - 1
        } else if (src > tgt) {
            if (index >= tgt && index < src) return index + 1
        }
        return index
    }
    readonly property real _reflowDelta: (dockScreenScope && dockScreenScope.dragActive) ? (_visualIdx - index) * dockScreenScope._cellPitch : 0
    property real _reflowOff: 0
    on_ReflowDeltaChanged: {
        if (_isDragged || !dockScreenScope || !dockScreenScope.dragActive) {
            _reflowOff = 0
            return
        }
        _reflowOff = _reflowDelta
    }
    Behavior on _reflowOff {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !slotRoot._isDragged && !!slotRoot.dockScreenScope && slotRoot.dockScreenScope.dragActive
        NumberAnimation { duration: slotRoot.dockScreenScope ? slotRoot.dockScreenScope._animDragHoverDuration : 160; easing.type: Easing.OutCubic }
    }

    readonly property real currentScale: (dockScreenScope && dockScreenScope._magData && dockScreenScope._magData.scales && dockScreenScope._magData.scales.length > index)
        ? dockScreenScope._magData.scales[index]
        : 1.0
    readonly property real currentCenter: (dockScreenScope && dockScreenScope._magData && dockScreenScope._magData.centers && dockScreenScope._magData.centers.length > index)
        ? dockScreenScope._magData.centers[index]
        : 0

    readonly property int _sepFullW: (dockSurfaceRoot && dockSurfaceRoot.isHorizontal)
        ? (dockScreenScope ? dockScreenScope._sepSize : 0)
        : ((dockScreenScope ? dockScreenScope._effectiveIconSize : 40) + 8)
    readonly property int _sepFullH: (dockSurfaceRoot && dockSurfaceRoot.isHorizontal)
        ? ((dockScreenScope ? dockScreenScope._effectiveIconSize : 40) + 8)
        : (dockScreenScope ? dockScreenScope._sepSize : 0)
    property real _sepAnimW: isSeparator ? ((dockScreenScope && dockScreenScope._showSep) ? _sepFullW : 0) : ((dockScreenScope ? dockScreenScope._effectiveIconSize : 40) + 8)
    property real _sepAnimH: isSeparator ? ((dockScreenScope && dockScreenScope._showSep) ? _sepFullH : 0) : ((dockScreenScope ? dockScreenScope._effectiveIconSize : 40) + 8)
    Behavior on _sepAnimW { enabled: !slotRoot.overlayMode && Theme.animationsEnabled && !GamemodeService.gamemodeActive && slotRoot.isSeparator; NumberAnimation { duration: slotRoot.dockScreenScope ? slotRoot.dockScreenScope._animDragHoverDuration : 160; easing.type: Easing.OutCubic } }
    Behavior on _sepAnimH { enabled: !slotRoot.overlayMode && Theme.animationsEnabled && !GamemodeService.gamemodeActive && slotRoot.isSeparator; NumberAnimation { duration: slotRoot.dockScreenScope ? slotRoot.dockScreenScope._animDragHoverDuration : 160; easing.type: Easing.OutCubic } }

    readonly property real _sepDim: (dockScreenScope && dockScreenScope._showSep) ? dockScreenScope._sepSize : 0
    readonly property real _baseDim: isSeparator ? _sepDim : ((dockScreenScope ? dockScreenScope._effectiveIconSize : 40) + 8)

    Layout.preferredWidth: overlayMode ? 0 : ((DockConfig.macosAnimation && !isSeparator) ? Math.round(((dockScreenScope ? dockScreenScope._effectiveIconSize : 40) + 8) * currentScale) : _sepAnimW)
    Layout.preferredHeight: overlayMode ? 0 : ((DockConfig.macosAnimation && !isSeparator) ? Math.round(((dockScreenScope ? dockScreenScope._effectiveIconSize : 40) + 8) * currentScale) : _sepAnimH)
    Layout.alignment: {
        switch (dockSurfaceRoot ? dockSurfaceRoot.myPosition : "bottom") {
            case "bottom": return Qt.AlignBottom
            case "top":    return Qt.AlignTop
            case "left":   return Qt.AlignLeft
            case "right":  return Qt.AlignRight
            default:       return Qt.AlignBottom
        }
    }

    implicitWidth: overlayMode ? ((dockSurfaceRoot && dockSurfaceRoot.isHorizontal) ? _baseDim : ((dockScreenScope ? dockScreenScope._effectiveIconSize : 40) + 8)) : 0
    implicitHeight: overlayMode ? ((dockSurfaceRoot && dockSurfaceRoot.isHorizontal) ? ((dockScreenScope ? dockScreenScope._effectiveIconSize : 40) + 8) : _baseDim) : 0

    readonly property real _startOff: {
        if (!overlayMode || !dockScreenScope || !dockSurfaceRoot) return 0
        if (dockScreenScope._isOverflowingFloor) {
            return dockScreenScope._pad - dockScreenScope._animatedScrollOffset
        }
        var cardLen = dockSurfaceRoot.isHorizontal ? (cardItem ? cardItem.width : 0) : (cardItem ? cardItem.height : 0)
        var restLen = 0
        if (dockScreenScope._magData && dockScreenScope._magData.w0) {
            for (var w = 0; w < dockScreenScope._magData.w0.length; w++) {
                restLen += dockScreenScope._magData.w0[w] + dockScreenScope._effectiveIconSpacing
            }
            if (restLen > 0) restLen -= dockScreenScope._effectiveIconSpacing
        }
        return Math.max(dockScreenScope._pad, (cardLen - restLen) / 2)
    }

    x: (overlayMode && dockSurfaceRoot && dockScreenScope)
        ? (dockSurfaceRoot.isHorizontal
            ? Math.round(_startOff + currentCenter - width / 2)
            : (dockSurfaceRoot.myPosition === "right"
                ? (parent.width - Math.round((dockScreenScope._baseThick + width) / 2))
                : Math.round((dockScreenScope._baseThick - width) / 2)))
        : 0
    y: (overlayMode && dockSurfaceRoot && dockScreenScope)
        ? (dockSurfaceRoot.isHorizontal
            ? (dockSurfaceRoot.myPosition === "top"
                ? Math.round((dockScreenScope._baseThick - height) / 2)
                : (parent.height - Math.round((dockScreenScope._baseThick + height) / 2)))
            : Math.round(_startOff + currentCenter - height / 2))
        : 0

    transformOrigin: {
        if (!overlayMode || !dockSurfaceRoot) return Item.Center
        switch (dockSurfaceRoot.myPosition) {
            case "bottom": return Item.Bottom
            case "top":    return Item.Top
            case "left":   return Item.Left
            case "right":  return Item.Right
            default:       return Item.Bottom
        }
    }

    visible: overlayMode
        ? (!isSeparator || (dockScreenScope && dockScreenScope._showSep) || currentScale > 0.5)
        : (!isSeparator || (dockScreenScope && dockScreenScope._showSep) || _sepAnimW > 0.5)

    z: _isDragged ? 100 : Math.round(currentScale * 10)
    opacity: _isDragOffEdge ? 0.45 : 1.0
    scale: overlayMode
        ? (isSeparator ? 1.0 : (_isDragged ? currentScale * 1.08 : currentScale))
        : (_isDragged ? 1.08 : 1.0)
    Behavior on scale {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (!slotRoot.overlayMode || slotRoot._isDragged)
        NumberAnimation { duration: slotRoot.dockScreenScope ? slotRoot.dockScreenScope._animDragHoverDuration : 160; easing.type: Easing.OutCubic }
    }

    transform: Translate {
        readonly property real _safeAxisDrag: (slotRoot.overlayMode && slotRoot._isDragged && slotRoot.dockOverlayItemsAreaObj && slotRoot.dockScreenScope)
            ? Math.max(-(slotRoot.x - slotRoot.dockScreenScope._pad), Math.min((slotRoot.dockOverlayItemsAreaObj.width - slotRoot.width - slotRoot.dockScreenScope._pad) - slotRoot.x, slotRoot.dockScreenScope.dragAxisOffset))
            : (slotRoot.dockScreenScope ? slotRoot.dockScreenScope.dragAxisOffset : 0)
        readonly property real _safeVertDrag: (slotRoot.overlayMode && slotRoot._isDragged && slotRoot.dockOverlayItemsAreaObj && slotRoot.dockScreenScope)
            ? Math.max(-(slotRoot.y - slotRoot.dockScreenScope._pad), Math.min((slotRoot.dockOverlayItemsAreaObj.height - slotRoot.height - slotRoot.dockScreenScope._pad) - slotRoot.y, slotRoot.dockScreenScope.dragAxisOffset))
            : (slotRoot.dockScreenScope ? slotRoot.dockScreenScope.dragAxisOffset : 0)
        x: (slotRoot.dockSurfaceRoot && slotRoot.dockSurfaceRoot.isHorizontal)
            ? (slotRoot._isDragged ? _safeAxisDrag : slotRoot._reflowOff)
            : (slotRoot._isDragged && slotRoot.dockScreenScope ? slotRoot.dockScreenScope.dragPerpOffset : 0)
        y: (slotRoot.dockSurfaceRoot && slotRoot.dockSurfaceRoot.isHorizontal)
            ? (slotRoot._isDragged && slotRoot.dockScreenScope ? slotRoot.dockScreenScope.dragPerpOffset : 0)
            : (slotRoot._isDragged ? _safeVertDrag : slotRoot._reflowOff)
    }

    readonly property var _animRegistry: dockScreenScope ? (overlayMode ? dockScreenScope._overlayAnimatedIds : dockScreenScope._animatedIds) : ({})
    readonly property bool _initVisible: !modelData || modelData.closing || modelData.pinned || isSeparator || !dockScreenScope || !dockScreenScope._settled || !!_animRegistry[modelData.appId]
    property real _animScale: _initVisible ? 1.0 : 0.0
    property real _animOpacity: _initVisible ? 1.0 : 0.0

    NumberAnimation {
        id: _spawnScaleAnim
        target: slotRoot
        property: "_animScale"
        to: 1.0
        duration: Math.max(60, Math.round((slotRoot.dockScreenScope ? slotRoot.dockScreenScope._animSpawnCloseDuration : 240) * 0.60))
        easing.type: Easing.OutBack
    }
    NumberAnimation {
        id: _spawnFadeAnim
        target: slotRoot
        property: "_animOpacity"
        to: 1.0
        duration: Math.max(40, Math.round((slotRoot.dockScreenScope ? slotRoot.dockScreenScope._animSpawnCloseDuration : 240) * 0.45))
        easing.type: Easing.OutCubic
    }
    Timer {
        id: _spawnDelayTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                _spawnScaleAnim.restart()
                _spawnFadeAnim.restart()
            } else {
                slotRoot._animScale = 1.0
                slotRoot._animOpacity = 1.0
            }
        }
    }

    Connections {
        target: GamemodeService
        function onGamemodeActiveChanged() {
            if (GamemodeService.gamemodeActive) {
                _spawnDelayTimer.stop()
                if (_spawnScaleAnim.running || _spawnFadeAnim.running) {
                    _spawnScaleAnim.stop()
                    _spawnFadeAnim.stop()
                    slotRoot._animScale = 1.0
                    slotRoot._animOpacity = 1.0
                }
                if (_closeScaleAnim.running || _closeFadeAnim.running) {
                    _closeScaleAnim.stop()
                    _closeFadeAnim.stop()
                    slotRoot._animScale = 0
                    slotRoot._animOpacity = 0
                    if (!slotRoot.overlayMode) _purgeDelayTimer.restart()
                }
            }
        }
    }

    NumberAnimation {
        id: _closeScaleAnim
        target: slotRoot
        property: "_animScale"
        from: 1.0
        to: 0
        duration: slotRoot.dockScreenScope ? slotRoot.dockScreenScope._animSpawnCloseDuration : 240
        easing.type: Easing.InBack
        onFinished: if (!slotRoot.overlayMode) _purgeDelayTimer.restart()
    }
    NumberAnimation {
        id: _closeFadeAnim
        target: slotRoot
        property: "_animOpacity"
        to: 0
        duration: Math.round((slotRoot.dockScreenScope ? slotRoot.dockScreenScope._animSpawnCloseDuration : 240) * 0.75)
        easing.type: Easing.InCubic
    }
    Timer {
        id: _purgeDelayTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (!slotRoot.modelData || !slotRoot.dockScreenScope) return
            var aid = slotRoot.modelData.appId
            if (!slotRoot.dockScreenScope._purgeGuard[aid]) {
                slotRoot.dockScreenScope._purgeGuard[aid] = true
                slotRoot.dockScreenScope._purgeClosing(aid)
            }
        }
    }

    onModelDataChanged: {
        if (overlayMode && modelData && modelData.closing) {
            if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                _closeScaleAnim.restart()
                _closeFadeAnim.restart()
            } else {
                _animScale = 0
                _animOpacity = 0
            }
        }
    }

    Component.onCompleted: {
        if (!modelData || modelData.pinned || isSeparator || !dockScreenScope) return
        if (modelData.closing) {
            if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                _closeScaleAnim.start()
                _closeFadeAnim.start()
            } else {
                _animScale = 0
                _animOpacity = 0
                if (!slotRoot.overlayMode) _purgeDelayTimer.restart()
            }
            return
        }
        var reg = overlayMode ? dockScreenScope._overlayAnimatedIds : dockScreenScope._animatedIds
        if (reg[modelData.appId]) return
        reg[modelData.appId] = true
        if (!dockScreenScope._settled) return

        if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            _animScale = 0.0
            _animOpacity = 0.0
            _spawnDelayTimer.restart()
        } else {
            _animScale = 1.0
            _animOpacity = 1.0
        }
    }

    Component.onDestruction: {
        if (overlayMode || !dockScreenScope) return
        if (slotRoot.dockTooltip) slotRoot.dockTooltip.scheduleHide(slotRoot._tooltipKey)
        if (dockScreenScope.pressedIndex === slotRoot.index) {
            dockScreenScope.pressedIndex = -1
        }
        if (dockScreenScope.dragSourceIdx === slotRoot.index && dockDropCommitTimer && !dockDropCommitTimer.running) {
            dockScreenScope._resetDragState()
        }
    }

    Rectangle {
        visible: slotRoot.isSeparator && (slotRoot.overlayMode || !DockConfig.macosAnimation)
        anchors.centerIn: parent
        width: (slotRoot.dockSurfaceRoot && slotRoot.dockSurfaceRoot.isHorizontal) ? 1 : Math.round(((slotRoot.dockScreenScope ? slotRoot.dockScreenScope._effectiveIconSize : 40) + 8) * 0.55)
        height: (slotRoot.dockSurfaceRoot && slotRoot.dockSurfaceRoot.isHorizontal) ? Math.round(((slotRoot.dockScreenScope ? slotRoot.dockScreenScope._effectiveIconSize : 40) + 8) * 0.55) : 1
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
        radius: 1
        opacity: (slotRoot.dockScreenScope && slotRoot.dockScreenScope._showSep) ? 1.0 : 0.0
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: slotRoot.dockScreenScope ? slotRoot.dockScreenScope._animDragHoverDuration : 160; easing.type: Easing.OutCubic }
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
            if (!slotRoot._canDrag || !slotRoot.dockScreenScope || slotRoot.dockScreenScope.dragActive) return
            if (slotRoot.dockPreviewMenu) slotRoot.dockPreviewMenu.close()
            if (slotRoot.dockTooltip) slotRoot.dockTooltip.closeImmediate()
            slotRoot.dockScreenScope._dragMode = true
            slotRoot.dockScreenScope.dragSnapping = false
            slotRoot.dockScreenScope.dragSourceIdx = slotRoot.index
            slotRoot.dockScreenScope.dragTargetIdx = slotRoot.index
            slotRoot.dockScreenScope.dragAxisOffset = 0
            slotRoot.dockScreenScope.dragPerpOffset = 0
            var p = mapToItem(slotRoot.dockItemsAreaObj, startX, startY)
            _pressStartAxis = slotRoot.dockSurfaceRoot.isHorizontal ? p.x : p.y
            _pressStartPerp = slotRoot.dockSurfaceRoot.isHorizontal ? p.y : p.x
        }

        onPressed: (mouse) => {
            _pressStartX = mouse.x
            _pressStartY = mouse.y
            if (mouse.button === Qt.LeftButton && slotRoot.dockScreenScope) {
                slotRoot.dockScreenScope.pressedIndex = slotRoot.index
            }
        }

        onPressedChanged: {
            if (!pressed && slotRoot.dockScreenScope && slotRoot.dockScreenScope.pressedIndex === slotRoot.index) {
                slotRoot.dockScreenScope.pressedIndex = -1
            }
        }

        pressAndHoldInterval: 220
        onPressAndHold: (mouse) => {
            if (mouse.button === Qt.LeftButton && slotRoot._canDrag && slotRoot.dockScreenScope && !slotRoot.dockScreenScope.dragActive) {
                _beginDrag(_pressStartX, _pressStartY)
            }
        }

        onPositionChanged: (mouse) => {
            if (!slotRoot.dockItemsAreaObj || !slotRoot.dockHitAreaObj || !slotRoot.dockScreenScope || !slotRoot.dockSurfaceRoot) return
            var pArea = mapToItem(slotRoot.dockItemsAreaObj, mouse.x, mouse.y)
            var curAxis = slotRoot.dockSurfaceRoot.isHorizontal ? pArea.x : pArea.y
            var curPerp = slotRoot.dockSurfaceRoot.isHorizontal ? pArea.y : pArea.x
            // Only sync magnification coordinate while pressed (drag grabs pointer from HoverHandler).
            // During hover, dockHoverHandler already tracks scenePosition without GridLayout polish feedback.
            if (pressed && slotRoot.dockHitAreaObj) {
                var pScene = mapToItem(slotRoot.dockHitAreaObj, mouse.x, mouse.y)
                var nextCoord = slotRoot.dockSurfaceRoot.isHorizontal
                    ? (pScene.x - slotRoot.dockHitAreaObj.width / 2)
                    : (pScene.y - slotRoot.dockHitAreaObj.height / 2)
                if (slotRoot.dockScreenScope._mouseCoordFromCenter !== nextCoord)
                    slotRoot.dockScreenScope._mouseCoordFromCenter = nextCoord
            }

            if (pressed && (mouse.buttons & Qt.LeftButton) && !slotRoot.dockScreenScope.dragActive && slotRoot._canDrag) {
                var diffAxis = slotRoot.dockSurfaceRoot.isHorizontal ? (mouse.x - _pressStartX) : (mouse.y - _pressStartY)
                if (Math.abs(diffAxis) > 6) {
                    _beginDrag(_pressStartX, _pressStartY)
                }
            }

            if (slotRoot.dockScreenScope.dragActive && slotRoot.dockScreenScope.dragSourceIdx === slotRoot.index && !slotRoot.dockScreenScope.dragSnapping) {
                var rawDeltaAxis = curAxis - _pressStartAxis
                var deltaAxis = slotRoot.dockScreenScope._clampDragAxisOffset(rawDeltaAxis, slotRoot.index)
                var deltaPerp = curPerp - _pressStartPerp
                slotRoot.dockScreenScope.dragRawPerpDelta = deltaPerp
                slotRoot.dockScreenScope.dragAxisOffset = deltaAxis
                var maxPerpVis = (DockConfig.allowDragOffUnpin && Math.abs(deltaPerp) > 56) ? 64 : 18
                var perpFactor = (DockConfig.allowDragOffUnpin && Math.abs(deltaPerp) > 56) ? 0.7 : 0.35
                slotRoot.dockScreenScope.dragPerpOffset = Math.max(-maxPerpVis, Math.min(maxPerpVis, deltaPerp * perpFactor))

                var slotShift = Math.round(deltaAxis / slotRoot.dockScreenScope._cellPitch)
                var tgt = Math.max(slotRoot.dockScreenScope._pinnedIndexStart, Math.min(slotRoot.dockScreenScope._pinnedIndexEnd, slotRoot.dockScreenScope.dragSourceIdx + slotShift))
                slotRoot.dockScreenScope.dragTargetIdx = tgt
            }
        }

        onReleased: (mouse) => {
            if (!slotRoot.dockScreenScope) return
            if (slotRoot.dockScreenScope.pressedIndex === slotRoot.index) {
                slotRoot.dockScreenScope.pressedIndex = -1
            }
            if (slotRoot.dockScreenScope.dragActive && slotRoot.dockScreenScope.dragSourceIdx === slotRoot.index) {
                var src = slotRoot.dockScreenScope.dragSourceIdx
                var tgt = slotRoot.dockScreenScope.dragTargetIdx
                var items = slotRoot.dockScreenScope.dockItems
                var srcId = (items[src] && items[src].appId) ? items[src].appId : ""
                var tgtId = (items[tgt] && items[tgt].appId) ? items[tgt].appId : ""

                if (DockConfig.allowDragOffUnpin && !DockConfig.lockPinned && slotRoot.modelData && slotRoot.modelData.pinned && !slotRoot.modelData.isStack && !slotRoot.modelData.isUserSeparator && Math.abs(slotRoot.dockScreenScope.dragRawPerpDelta) > 56) {
                    slotRoot.dockScreenScope._resetDragState()
                    if (srcId) DockConfig.unpin(srcId)
                    return
                }

                var snapDelta = (tgt - src) * slotRoot.dockScreenScope._cellPitch
                slotRoot.dockScreenScope._snapDragTo(snapDelta)

                if (slotRoot.dockDropCommitTimer) {
                    slotRoot.dockDropCommitTimer.srcAppId = srcId
                    slotRoot.dockDropCommitTimer.tgtAppId = tgtId
                    slotRoot.dockDropCommitTimer.restart()
                }
            }
        }

        onCanceled: {
            if (!slotRoot.dockScreenScope) return
            if (slotRoot.dockScreenScope.pressedIndex === slotRoot.index) {
                slotRoot.dockScreenScope.pressedIndex = -1
            }
            if (slotRoot.dockScreenScope.dragActive && slotRoot.dockScreenScope.dragSourceIdx === slotRoot.index) {
                slotRoot.dockScreenScope._resetDragState()
            }
        }

        onClicked: (mouse) => {
            if (!slotRoot.dockScreenScope || slotRoot.dockScreenScope.dragActive || slotRoot.isSeparator) return
            if (slotRoot.dockTooltip) slotRoot.dockTooltip.closeImmediate()
            if (mouse.button === Qt.LeftButton) {
                if (slotRoot.dockPreviewMenu && slotRoot.dockPreviewMenu.isMenuMode) slotRoot.dockPreviewMenu.close()
                if (slotRoot.item && slotRoot.item.isLauncher) {
                    Quickshell.execDetached(["qs", "-c", "CripertoShell", "ipc", "call", "panel", "launcher"])
                } else if (slotRoot.item && slotRoot.item.isStack) {
                    if (slotRoot.dockStackPopup && slotRoot.dockSurfaceRoot) {
                        var stPos = slotRoot.mapToItem(null, slotRoot.width / 2, slotRoot.height / 2)
                        slotRoot.dockStackPopup.openFor(
                            slotRoot.item.stackData,
                            slotRoot.dockScreenScope.modelData,
                            stPos.x,
                            stPos.y,
                            slotRoot.dockSurfaceRoot.myPosition,
                            slotRoot.dockScreenScope._previewOffset
                        )
                    }
                } else if (slotRoot.hasInstance) {
                    var addr = slotRoot.item.toplevels[0].address || ""
                    if (addr) {
                        if (!addr.startsWith("0x")) addr = "0x" + addr
                        if (DockConfig.focusRestoreCursor && slotRoot.dockCursorPosProc) {
                            slotRoot.dockCursorPosProc.pendingAddr = addr
                            slotRoot.dockCursorPosProc.command = ["hyprctl", "cursorpos"]
                            slotRoot.dockCursorPosProc.running = false
                            slotRoot.dockCursorPosProc.running = true
                        } else {
                            Hyprland.dispatch("hl.dsp.focus({window=\"address:" + addr + "\"})")
                        }
                    }
                } else if (slotRoot.item) {
                    var targetApp = AppService.resolveApp(slotRoot.item.app, slotRoot.item.appId)
                    if (targetApp) {
                        AppService.launch(targetApp)
                    }
                }
            } else if (mouse.button === Qt.MiddleButton) {
                var midAct = DockConfig.middleClickAction || "close_window"
                if (midAct === "none") return
                if (midAct === "new_instance") {
                    if (slotRoot.item && !slotRoot.isSpecialIcon) {
                        var midApp = AppService.resolveApp(slotRoot.item.app, slotRoot.item.appId)
                        if (midApp) AppService.launch(midApp)
                    }
                    return
                }
                if (midAct === "close_all") {
                    if (slotRoot.hasInstance) {
                        var forceAll = (mouse.modifiers & Qt.ShiftModifier) !== 0
                        var allTls = slotRoot.item.toplevels || []
                        for (var ai = 0; ai < allTls.length; ai++) {
                            var aAddr = allTls[ai].address || ""
                            if (aAddr && !aAddr.startsWith("0x")) aAddr = "0x" + aAddr
                            if (aAddr) {
                                if (forceAll)
                                    Hyprland.dispatch("hl.dsp.window.kill({window=\"address:" + aAddr + "\"})")
                                else
                                    Hyprland.dispatch("hl.dsp.window.close({window=\"address:" + aAddr + "\"})")
                            }
                        }
                    }
                    return
                }
                if (slotRoot.hasInstance && slotRoot.dockPreviewMenu) {
                    previewOpenTimer.stop()
                    var force = (mouse.modifiers & Qt.ShiftModifier) !== 0
                    var targetAddr = ""

                    if (slotRoot.dockPreviewMenu.active && slotRoot.dockPreviewMenu.currentItem === slotRoot.item && slotRoot.dockPreviewMenu.windows.length > 0) {
                        targetAddr = slotRoot.dockPreviewMenu.windows[0].address
                        slotRoot.dockPreviewMenu.closeWindow(targetAddr, force)
                    } else {
                        if (slotRoot.dockPreviewMenu.active) slotRoot.dockPreviewMenu.closeImmediate()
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
            } else if (mouse.button === Qt.RightButton && !slotRoot.isSpecialIcon && slotRoot.dockPreviewMenu && slotRoot.dockSurfaceRoot) {
                var curId = slotRoot.dockPreviewMenu.currentItem ? (slotRoot.dockPreviewMenu.currentItem.appId || slotRoot.dockPreviewMenu.currentItem.windowClass) : null
                var thisId = slotRoot.item ? (slotRoot.item.appId || slotRoot.item.windowClass) : null
                if (slotRoot.dockPreviewMenu.isMenuMode && curId && thisId && curId === thisId) {
                    slotRoot.dockPreviewMenu.close()
                    return
                }
                var pos = slotRoot.mapToItem(null, slotRoot.width / 2, slotRoot.height / 2)
                slotRoot.dockPreviewMenu.openMenuFor(slotRoot.item, slotRoot.dockScreenScope.modelData,
                                                 pos.x, pos.y, slotRoot.dockSurfaceRoot.myPosition,
                                                 slotRoot.dockScreenScope._previewOffset)
            }
        }
    }

    Timer {
        id: previewOpenTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (!DockConfig.showWindowPreviews) return
            if (!slotRoot.hasInstance || !slotRoot.dockPreviewMenu || !slotRoot.dockScreenScope || !slotRoot.dockSurfaceRoot) return
            if (slotRoot.modelData && slotRoot.modelData.closing) return
            if (slotRoot.dockPreviewMenu.isMenuMode) return
            var pos = slotRoot.mapToItem(null, slotRoot.width / 2, slotRoot.height / 2)
            slotRoot.dockPreviewMenu.openFor(slotRoot.item, slotRoot.dockScreenScope.modelData,
                                         pos.x, pos.y, slotRoot.dockSurfaceRoot.myPosition,
                                         slotRoot.dockScreenScope._previewOffset)
        }
    }

    HoverHandler {
        id: itemHov
        enabled: !slotRoot.overlayMode
        onHoveredChanged: {
            if (slotRoot.overlayMode || !slotRoot.dockScreenScope || !slotRoot.dockPreviewMenu || !slotRoot.dockSurfaceRoot) return
            if (slotRoot.dockScreenScope._dragMode) return
            if (slotRoot.dockPreviewMenu.isMenuMode) return

            if (hovered) {
                if (DockConfig.showWindowPreviews && slotRoot.hasInstance && !(slotRoot.modelData && slotRoot.modelData.closing)) {
                    if (slotRoot.dockTooltip) slotRoot.dockTooltip.closeImmediate()
                    slotRoot.dockPreviewMenu.cancelClose()
                    previewOpenTimer.stop()
                    var pos = slotRoot.mapToItem(null, slotRoot.width / 2, slotRoot.height / 2)
                    slotRoot.dockPreviewMenu.openFor(slotRoot.item, slotRoot.dockScreenScope.modelData,
                                                 pos.x, pos.y, slotRoot.dockSurfaceRoot.myPosition,
                                                 slotRoot.dockScreenScope._previewOffset)
                } else {
                    if (slotRoot.dockPreviewMenu.active) {
                        slotRoot.dockPreviewMenu.cancelClose()
                        previewOpenTimer.stop()
                        slotRoot.dockPreviewMenu.scheduleClose()
                    }
                    if (!slotRoot.isSeparator
                        && DockConfig.showTooltipsWithoutPreview
                        && (!DockConfig.showWindowPreviews || !slotRoot.hasInstance)
                        && !slotRoot.dockScreenScope.dragActive
                        && slotRoot._tooltipText !== ""
                        && slotRoot.dockTooltip) {
                        var tipPos = slotRoot.mapToItem(null, slotRoot.width / 2, slotRoot.height / 2)
                        slotRoot.dockTooltip.requestShow(
                            slotRoot._tooltipKey,
                            slotRoot._tooltipText,
                            slotRoot.dockScreenScope.modelData,
                            slotRoot.index,
                            tipPos.x,
                            tipPos.y,
                            slotRoot.dockSurfaceRoot.myPosition
                        )
                    }
                }
            } else {
                previewOpenTimer.stop()
                if (slotRoot.dockTooltip) slotRoot.dockTooltip.scheduleHide(slotRoot._tooltipKey)
            }
        }
    }

    onHasInstanceChanged: {
        if (!overlayMode && hasInstance && item && item.appId) {
            AppService.markFinished(item.appId)
        }
    }

    WheelHandler {
        id: slotWheel
        enabled: !slotRoot.overlayMode && !slotRoot.isSeparator && !slotRoot.isSpecialIcon
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            if (DockConfig.wheelAction !== "cycle_windows" || !slotRoot.hasInstance || !slotRoot.item || !slotRoot.item.toplevels || slotRoot.item.toplevels.length <= 1) {
                event.accepted = false
                return
            }
            var delta = Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x)
                ? event.angleDelta.y
                : event.angleDelta.x
            if (delta === 0) {
                event.accepted = false
                return
            }
            var tls = slotRoot.item.toplevels
            var activeAddr = HyprlandEvents.activeWindowAddress ? String(HyprlandEvents.activeWindowAddress).toLowerCase() : ""
            if (activeAddr && !activeAddr.startsWith("0x")) activeAddr = "0x" + activeAddr
            var curIdx = -1
            for (var i = 0; i < tls.length; i++) {
                var a = String(tls[i].address || "").toLowerCase()
                if (a && !a.startsWith("0x")) a = "0x" + a
                if (a && a === activeAddr) {
                    curIdx = i
                    break
                }
            }
            var step = delta < 0 ? 1 : -1
            var nextIdx = curIdx < 0 ? 0 : ((curIdx + step + tls.length) % tls.length)
            var nextAddr = String(tls[nextIdx].address || "")
            if (nextAddr) {
                if (!nextAddr.startsWith("0x")) nextAddr = "0x" + nextAddr
                Hyprland.dispatch("hl.dsp.focus({window=\"address:" + nextAddr + "\"})")
            }
            event.accepted = true
        }
    }

    readonly property string _tooltipKey: {
        if (!slotRoot.item || slotRoot.isSeparator) return ""
        if (slotRoot.item.isLauncher) return "__launcher__"
        if (slotRoot.item.isStack && slotRoot.item.stackData && slotRoot.item.stackData.id) return "stack:" + slotRoot.item.stackData.id
        return String(slotRoot.item.appId || slotRoot.item.windowClass || ("idx_" + slotRoot.index))
    }

    readonly property string _tooltipText: {
        if (!slotRoot.item || slotRoot.isSeparator) return ""
        if (slotRoot.item.isLauncher) return I18n.t("launcher.title", "App Launcher")
        if (slotRoot.item.isStack) return (slotRoot.item.stackData && slotRoot.item.stackData.label) ? slotRoot.item.stackData.label : "Stack"
        if (slotRoot.item.app && slotRoot.item.app.name) return slotRoot.item.app.name
        return slotRoot.item.windowTitle || slotRoot.item.windowClass || slotRoot.item.appId || ""
    }

    Loader {
        anchors.centerIn: parent
        active: !slotRoot.isSeparator && (slotRoot.overlayMode || !DockConfig.macosAnimation)
        sourceComponent: DockIconVisual {
            item: slotRoot.item
            effectiveIconSize: slotRoot.dockScreenScope ? slotRoot.dockScreenScope._effectiveIconSize : 40
            isLaunching: !slotRoot.isSpecialIcon && AppService.isAppLaunching(slotRoot.item.appId, slotRoot.fallbackIcon)
            unreadCount: (slotRoot.dockScreenScope && slotRoot.dockScreenScope.unreadCountForItem)
                ? slotRoot.dockScreenScope.unreadCountForItem(slotRoot.item)
                : 0
            isUrgent: (slotRoot.dockScreenScope && slotRoot.dockScreenScope.isItemUrgent)
                ? slotRoot.dockScreenScope.isItemUrgent(slotRoot.item)
                : false
            renderScale: slotRoot.overlayMode ? Math.max(2.0, DockConfig.macosScale) : 1.0
            isPressed: slotRoot.overlayMode
                ? (!!slotRoot.dockScreenScope && slotRoot.dockScreenScope.pressedIndex === slotRoot.index && !DockConfig.macosAnimation)
                : itemMa.containsPress
            closeScale: slotRoot._animScale
            closeOpacity: slotRoot._animOpacity
            fallbackIcon: slotRoot.fallbackIcon
            hovered: slotRoot.overlayMode ? false : itemHov.hovered
            showIndicators: true
            effectivePosition: slotRoot.dockSurfaceRoot ? slotRoot.dockSurfaceRoot.myPosition : "bottom"
            isHorizontal: slotRoot.dockSurfaceRoot ? slotRoot.dockSurfaceRoot.isHorizontal : true
        }
    }
}
