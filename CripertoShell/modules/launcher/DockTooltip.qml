// DockTooltip.qml — Tooltip dedicado del Dock en capa Wayland independiente.
// Hereda automáticamente variables del entorno (Dock, Barra o Tema/Hyprland) o
// valores personalizados desde DockConfig, y se desliza entre íconos cerrados.

import CripertoShell 1.0
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    property var dockScreenScope: null
    property int dockOffset: 0
    property color dockBorderColor: "transparent"

    property bool active: false
    property bool _shown: false
    property bool _lingerActive: false
    property bool _slideSpringActive: false
    property string activeItemKey: ""
    property int activeItemIndex: -1
    property string tooltipText: ""
    property ShellScreen targetScreen: null
    property real anchorX: 0
    property real anchorY: 0
    property string dockPos: "bottom"

    property string _pendingKey: ""
    property int _pendingIndex: -1
    property string _pendingText: ""
    property ShellScreen _pendingScreen: null
    property real _pendingX: 0
    property real _pendingY: 0
    property string _pendingPos: "bottom"

    function requestShow(itemKey, text, screen, itemIndex, ax, ay, pos) {
        if (!DockConfig.showTooltipsWithoutPreview || !text || !screen) return
        hideGraceTimer.stop()
        lingerTimer.stop()

        var nextKey = String(itemKey || "")
        var nextIdx = (itemIndex !== undefined && itemIndex !== null) ? Number(itemIndex) : -1
        var nextPos = pos || "bottom"

        if (root.active && root._shown && root.targetScreen === screen && root.dockPos === nextPos) {
            var changedItem = (root.activeItemKey !== nextKey || root.activeItemIndex !== nextIdx)
            if (changedItem) {
                root._slideSpringActive = true
                slideSpringTimer.restart()
            }
            root.activeItemKey = nextKey
            root.activeItemIndex = nextIdx
            root.tooltipText = String(text)
            root.anchorX = ax
            root.anchorY = ay
            return
        }

        root._pendingKey = nextKey
        root._pendingIndex = nextIdx
        root._pendingText = String(text)
        root._pendingScreen = screen
        root._pendingX = ax
        root._pendingY = ay
        root._pendingPos = nextPos

        if (DockConfig.tooltipShowDelay <= 0 || GamemodeService.gamemodeActive) {
            _commitShow()
        } else {
            showDelayTimer.restart()
        }
    }

    function _commitShow() {
        if (!DockConfig.showTooltipsWithoutPreview || !root._pendingText || !root._pendingScreen) return
        var wasShown = root._shown
        root._slideSpringActive = false
        slideSpringTimer.stop()
        root.activeItemKey = root._pendingKey
        root.activeItemIndex = root._pendingIndex
        root.tooltipText = root._pendingText
        root.targetScreen = root._pendingScreen
        root.dockPos = root._pendingPos
        root.anchorX = root._pendingX
        root.anchorY = root._pendingY
        root._lingerActive = true
        root.active = true
        if (!wasShown) {
            Qt.callLater(function() {
                if (!root.active) return
                root._shown = true
            })
        } else {
            root._shown = true
        }
    }

    function scheduleHide(itemKey) {
        var key = String(itemKey || "")
        if (showDelayTimer.running && (!key || root._pendingKey === key)) {
            showDelayTimer.stop()
        }
        if (root.active && (!key || root.activeItemKey === key)) {
            hideGraceTimer.restart()
        }
    }

    function closeImmediate() {
        showDelayTimer.stop()
        hideGraceTimer.stop()
        slideSpringTimer.stop()
        root._slideSpringActive = false
        root._shown = false
        root.active = false
        root.activeItemKey = ""
        root.activeItemIndex = -1
        root._pendingKey = ""
        root._pendingIndex = -1
        lingerTimer.restart()
    }

    Timer {
        id: slideSpringTimer
        interval: 180
        repeat: false
        onTriggered: root._slideSpringActive = false
    }

    Timer {
        id: showDelayTimer
        interval: Math.max(0, DockConfig.tooltipShowDelay)
        repeat: false
        onTriggered: root._commitShow()
    }

    Timer {
        id: hideGraceTimer
        interval: 70
        repeat: false
        onTriggered: {
            slideSpringTimer.stop()
            root._slideSpringActive = false
            root._shown = false
            root.active = false
            root.activeItemKey = ""
            root.activeItemIndex = -1
            lingerTimer.restart()
        }
    }

    Timer {
        id: lingerTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.active && !root._shown) {
                root._lingerActive = false
            }
        }
    }

    Component.onDestruction: {
        slideSpringTimer.stop()
        showDelayTimer.stop()
        hideGraceTimer.stop()
        lingerTimer.stop()
    }

    function _resolveBarBorderColor() {
        if (!BarStyleConfig.borderEnabled) return "transparent"
        var mode = BarStyleConfig.borderColorMode || "ambient"
        if (mode === "custom") return BarStyleConfig.customBorderColor
        if (mode === "accent") {
            return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, Theme.isDark ? 0.55 : 0.65)
        }
        var baseH = Math.max(0, Theme.accent.hsvHue)
        var baseS = Math.max(0.08, Math.min(0.35, Theme.accent.hsvSaturation))
        var baseV = Theme.isDark ? 0.85 : 0.92
        var baseA = Theme.isDark ? 0.22 : 0.35
        return Qt.hsva(baseH, baseS, baseV, baseA)
    }

    LazyLoader {
        id: tooltipLoader
        active: (root.active || root._lingerActive) && !!root.targetScreen

        PanelWindow {
            id: win
            screen: root.targetScreen
            visible: root.active || root._lingerActive
            color: "transparent"
            mask: emptyRegion
            Region { id: emptyRegion }

            WlrLayershell.namespace: "qs-dock-preview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusiveZone: 0
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.margins.bottom: 0
            WlrLayershell.margins.top:    0
            WlrLayershell.margins.left:   0
            WlrLayershell.margins.right:  0

            readonly property var _liveAnchor: (root.dockScreenScope && root.activeItemIndex >= 0 && typeof root.dockScreenScope.tooltipAnchorForIndex === "function")
                ? root.dockScreenScope.tooltipAnchorForIndex(root.activeItemIndex)
                : ({ valid: false })
            readonly property real _liveAxisPos: (_liveAnchor && _liveAnchor.valid)
                ? _liveAnchor.axisPos
                : ((root.dockPos === "bottom" || root.dockPos === "top") ? root.anchorX : root.anchorY)
            readonly property real _livePerpOffset: (_liveAnchor && _liveAnchor.valid)
                ? Math.max(0, Math.round(_liveAnchor.offset))
                : (Math.max(0, root.dockOffset) + 4)

            readonly property real _winW: win.width > 0 ? win.width : (root.targetScreen ? root.targetScreen.width : 1920)
            readonly property real _winH: win.height > 0 ? win.height : (root.targetScreen ? root.targetScreen.height : 1080)
            readonly property bool _isHoriz: root.dockPos === "bottom" || root.dockPos === "top"

            readonly property string _src: DockConfig.tooltipStyleSource || "dock"
            readonly property real _resolvedOpacity: {
                if (GamemodeService.gamemodeActive) return 1.0
                if (_src === "bar") return Math.max(0.55, BarStyleConfig.effectiveBgOpacity)
                if (_src === "theme") return 0.92
                if (_src === "custom") return DockConfig.tooltipBgOpacity
                return Math.max(0.55, DockConfig.effectiveBgOpacity)
            }
            readonly property color _resolvedBgColor: {
                if (_src === "theme") return Theme.tint(Theme.surfaceCard, _resolvedOpacity)
                if (_src === "bar" || _src === "custom") {
                    return Theme.tint(Theme.elevatedSurface(Theme.surface, 0.10, -0.06, 1.0), _resolvedOpacity)
                }
                return Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1.0, Theme.surface.hsvSaturation * 1.05),
                               Math.min(1.0, Theme.surface.hsvValue + 0.1),
                               _resolvedOpacity)
            }
            readonly property int _resolvedBorderWidth: {
                if (_src === "bar") return BarStyleConfig.borderEnabled ? BarStyleConfig.borderWidth : 0
                if (_src === "theme") return 1
                if (_src === "custom") return DockConfig.tooltipBorderEnabled ? DockConfig.tooltipBorderWidth : 0
                return DockConfig.borderEnabled ? DockConfig.borderWidth : 0
            }
            readonly property color _resolvedBorderColor: {
                if (_src === "bar") return root._resolveBarBorderColor()
                if (_src === "theme") return Theme.borderDefault
                if (_src === "custom") return DockConfig.tooltipBorderEnabled ? Theme.borderDefault : "transparent"
                return DockConfig.borderEnabled ? root.dockBorderColor : "transparent"
            }
            readonly property bool _resolvedShowSpecular: {
                if (_src === "bar") {
                    return BarStyleConfig.borderEnabled && BarStyleConfig.borderColorMode === "ambient" && BarStyleConfig.specularHighlight
                }
                if (_src === "dock") {
                    return DockConfig.borderEnabled && DockConfig.borderColorMode === "ambient" && DockConfig.specularHighlight
                }
                return false
            }
            readonly property int _rawRadius: {
                if (_src === "bar") {
                    var st = BarStyleConfig.effectiveBarStyle
                    return (st === "islands" || st === "dynamic-island")
                        ? BarStyleConfig.effectiveIslandRadius
                        : BarStyleConfig.effectiveFloatingRadius
                }
                if (_src === "theme") return HyprlandConfig.rounding > 0 ? HyprlandConfig.rounding : Theme.radiusSm
                if (_src === "custom") return DockConfig.tooltipRadius === -1 ? HyprlandConfig.rounding : DockConfig.tooltipRadius
                return DockConfig.radius
            }

            TextMetrics {
                id: labelMetrics
                font.family: Theme.fontFamilyRounded
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                text: root.tooltipText
            }

            ClippingRectangle {
                id: pill
                readonly property real maxPillW: Math.max(120, Math.min(340, win._winW - 16))
                readonly property real pillW: Math.min(maxPillW, Math.max(44, Math.ceil(labelMetrics.advanceWidth) + 24))
                readonly property real pillH: Math.max(26, Math.ceil(labelMetrics.height) + 12)

                width: pillW
                height: pillH
                radius: Math.max(0, Math.min(Math.floor(height / 2), win._rawRadius))
                color: win._resolvedBgColor
                border.width: win._resolvedBorderWidth
                border.color: win._resolvedBorderColor

                x: {
                    if (root.dockPos === "left") return win._livePerpOffset
                    if (root.dockPos === "right") return win._winW - win._livePerpOffset - width
                    return Math.max(8, Math.min(win._winW - width - 8, Math.round(win._liveAxisPos - width / 2)))
                }
                y: {
                    if (root.dockPos === "bottom") return win._winH - win._livePerpOffset - height
                    if (root.dockPos === "top") return win._livePerpOffset
                    return Math.max(8, Math.min(win._winH - height - 8, Math.round(win._liveAxisPos - height / 2)))
                }

                opacity: root._shown ? 1.0 : 0.0
                transform: Scale {
                    origin.x: root.dockPos === "left" ? 0 : (root.dockPos === "right" ? pill.width : pill.width / 2)
                    origin.y: root.dockPos === "top" ? 0 : (root.dockPos === "bottom" ? pill.height : pill.height / 2)
                    xScale: root._shown ? 1.0 : 0.92
                    yScale: root._shown ? 1.0 : 0.92

                    Behavior on xScale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: root._shown ? 120 : 75; easing.type: root._shown ? Easing.OutCubic : Easing.InCubic }
                    }
                    Behavior on yScale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: root._shown ? 120 : 75; easing.type: root._shown ? Easing.OutCubic : Easing.InCubic }
                    }
                }

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: root._shown ? 95 : 65; easing.type: root._shown ? Easing.OutCubic : Easing.InCubic }
                }
                Behavior on x {
                    enabled: root._slideSpringActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation { spring: 11.0; damping: 0.74; mass: 1.0; epsilon: 0.5 }
                }
                Behavior on y {
                    enabled: root._slideSpringActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation { spring: 11.0; damping: 0.74; mass: 1.0; epsilon: 0.5 }
                }
                Behavior on width {
                    enabled: root._slideSpringActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation { spring: 11.0; damping: 0.74; mass: 1.0; epsilon: 0.5 }
                }
                Behavior on radius {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    visible: win._resolvedShowSpecular && pill.width > 12
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: pill.radius > 0 ? Math.max(8, pill.radius) : 0
                    anchors.rightMargin: pill.radius > 0 ? Math.max(8, pill.radius) : 0
                    height: 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.18; color: Qt.rgba(1.0, 1.0, 1.0, Theme.isDark ? 0.30 : 0.48) }
                        GradientStop { position: 0.82; color: Qt.rgba(1.0, 1.0, 1.0, Theme.isDark ? 0.30 : 0.48) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                Text {
                    id: label
                    anchors.centerIn: parent
                    width: Math.max(0, Math.min(Math.ceil(labelMetrics.advanceWidth), pill.width - 24))
                    text: root.tooltipText
                    color: Theme.text
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamilyRounded
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                }
            }
        }
    }
}
