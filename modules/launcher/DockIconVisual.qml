import quickshell 1.0
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    required property var item
    property bool isPressed: false
    property real closeScale: 1.0
    property real closeOpacity: 1.0
    property string fallbackIcon: (item && !item.isSeparator && item.windowClass) ? item.windowClass : ""
    property bool hovered: false
    property bool showIndicators: true
    property string effectivePosition: "bottom"
    property bool isHorizontal: true
    property real renderScale: 1.0

    property bool isLaunching: false

    readonly property bool shouldBounce: root.isLaunching && DockConfig.macosAnimation && DockConfig.macosBounce && !GamemodeService.gamemodeActive && Theme.animationsEnabled

    // Altura del salto en píxeles (escalada con renderScale)
    readonly property real _maxBounceHop: Math.round(22 * root.renderScale)
    property real _bounceTarget: 0
    property real bounceOffset: _bounceTarget

    Behavior on bounceOffset {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation {
            spring: 4.5
            damping: 0.38
            mass: 0.75
            epsilon: 0.25
        }
    }

    Timer {
        id: hopPulseTimer
        interval: 180
        repeat: false
        onTriggered: {
            root._bounceTarget = 0
        }
    }

    Timer {
        id: hopCycleTimer
        interval: 440
        repeat: true
        running: root.shouldBounce
        onTriggered: {
            if (root.shouldBounce) {
                root._bounceTarget = root._maxBounceHop
                hopPulseTimer.restart()
            }
        }
    }

    onShouldBounceChanged: {
        if (shouldBounce) {
            root._bounceTarget = root._maxBounceHop
            hopPulseTimer.restart()
            hopCycleTimer.restart()
        } else {
            hopPulseTimer.stop()
            hopCycleTimer.stop()
            root._bounceTarget = 0
        }
    }

    readonly property bool hasInstance: !!(item && !item.isSeparator && item.toplevels && item.toplevels.length > 0)

    width: Math.round((DockConfig.iconSize + 8) * root.renderScale)
    height: Math.round((DockConfig.iconSize + 8) * root.renderScale)
    scale: 1.0 / root.renderScale
    transformOrigin: Item.Center

    Rectangle {
        id: itemBg
        anchors.centerIn: parent
        width: root.width
        height: root.height
        radius: Math.round(12 * root.renderScale)

        color: root.isPressed
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
            : "transparent"
        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: DockConfig.animDragHoverDuration }
        }

        scale: root.hovered ? 1.10 : 1.0
        Behavior on scale {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: DockConfig.animDragHoverDuration; easing.type: Easing.OutCubic }
        }

        opacity: root.closeOpacity

        transform: [
            Translate {
                x: (root.effectivePosition === "left" ? root.bounceOffset : (root.effectivePosition === "right" ? -root.bounceOffset : 0))
                y: (root.effectivePosition === "bottom" ? -root.bounceOffset : (root.effectivePosition === "top" ? root.bounceOffset : 0))
            },
            Scale {
                xScale: root.closeScale
                yScale: root.closeScale
                origin.x: itemBg.width / 2
                origin.y: itemBg.height
            }
        ]

        ClippingRectangle {
            id: iconClip
            anchors.centerIn: parent
            width:  Math.round(DockConfig.iconSize * root.renderScale)
            height: Math.round(DockConfig.iconSize * root.renderScale)
            radius: GeneralConfig.iconRadius * (DockConfig.iconSize * root.renderScale) / 200
            color: "transparent"

            Image {
                id: appIco
                property int _tryIdx: 0
                anchors.fill: parent
                asynchronous: false
                cache: true
                smooth: true
                mipmap: true
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(256, 256)

                function _resolveCandidates() {
                    if (!root.item) return []
                    var rawId = root.item.appId || root.item.windowClass || ""
                    var cleanId = rawId.replace(/^__cls:/, "")

                    var candidates = cleanId ? AppService.iconCandidates(cleanId) : []
                    if (candidates.length === 0 && rawId && rawId !== cleanId) {
                        candidates = AppService.iconCandidates(rawId)
                    }
                    if (candidates.length === 0 && root.fallbackIcon) {
                        candidates = AppService.iconCandidates(root.fallbackIcon)
                    }

                    if (candidates.length === 0) {
                        var genericFallbacks = [
                            "application-x-executable",
                            "application-x-generic",
                            "application-default-icon",
                            "system-run",
                            "exec"
                        ]
                        for (var f = 0; f < genericFallbacks.length; f++) {
                            var gName = genericFallbacks[f]
                            if (typeof IconResolver !== "undefined" && IconResolver.ready && IconResolver.hasIcon(gName)) {
                                candidates.push("image://icon/" + gName)
                            }
                        }
                    }
                    return candidates
                }

                property var _srcs: _resolveCandidates()
                source: _srcs.length > 0 ? _srcs[_tryIdx] : ""

                Connections {
                    target: AppService
                    function onAppsReady() { appIco.reloadIcon() }
                }

                function reloadIcon() {
                    var cands = _resolveCandidates()
                    var target = cands.length > 0 ? cands[0] : ""
                    if (source === target && status === Image.Ready) return
                    _srcs = cands
                    _tryIdx = 0
                    source = target
                }

                visible: status === Image.Ready && paintedWidth > 0
                onStatusChanged: {
                    if (status !== Image.Error) return
                    var next = _tryIdx + 1
                    if (next < _srcs.length) {
                        _tryIdx = next
                        source = _srcs[next]
                    }
                }
            }
        }

        Rectangle {
            visible: appIco.source === "" || appIco.status === Image.Null
                || ((appIco.status === Image.Error || (appIco.status === Image.Ready && appIco.paintedWidth === 0))
                    && appIco._tryIdx >= appIco._srcs.length - 1)
            anchors.centerIn: parent
            width: Math.round(DockConfig.iconSize * root.renderScale)
            height: Math.round(DockConfig.iconSize * root.renderScale)
            radius: GeneralConfig.iconRadius * (DockConfig.iconSize * root.renderScale) / 200
            color: Qt.hsva(Theme.accent.hsvHue,
                           Math.min(1, Theme.accent.hsvSaturation * 0.55),
                           Math.min(1, Theme.accent.hsvValue), 0.24)
            Text {
                anchors.centerIn: parent
                text: {
                    var n = (root.item && root.item.app && root.item.app.name) ? root.item.app.name : (root.fallbackIcon || "?")
                    return n ? n.charAt(0).toUpperCase() : "?"
                }
                color: Theme.accent
                font { pixelSize: Math.round(DockConfig.iconSize * root.renderScale * 0.4); bold: true; family: Theme.fontFamily }
            }
        }
    }

    // ── Indicadores de instancias de ventana ──────────────────────────────
    Row {
        visible: root.showIndicators && DockConfig.indicators !== "none" && root.isHorizontal && root.hasInstance
        spacing: Math.round(3 * root.renderScale)
        anchors.horizontalCenter: parent.horizontalCenter
        height: Math.round(4 * root.renderScale)
        y: root.effectivePosition === "top"
           ? Math.round((itemBg.y + (itemBg.height - Math.round(DockConfig.iconSize * root.renderScale)) / 2) / 2 - height / 2)
           : Math.round(((itemBg.y + (itemBg.height + Math.round(DockConfig.iconSize * root.renderScale)) / 2) + root.height) / 2 - height / 2)

        Repeater {
            model: DockConfig.indicators === "single"
                ? 1
                : Math.min(5, (root.item && root.item.toplevels ? root.item.toplevels.length : 0))
            delegate: Rectangle {
                width: Math.round(4 * root.renderScale)
                height: Math.round(4 * root.renderScale)
                radius: Math.round(2 * root.renderScale)
                color: Theme.accent
            }
        }
    }

    Column {
        visible: root.showIndicators && DockConfig.indicators !== "none" && !root.isHorizontal && root.hasInstance
        spacing: Math.round(3 * root.renderScale)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(4 * root.renderScale)
        x: root.effectivePosition === "right"
           ? Math.round(((itemBg.x + (itemBg.width + Math.round(DockConfig.iconSize * root.renderScale)) / 2) + root.width) / 2 - width / 2)
           : Math.round((itemBg.x + (itemBg.width - Math.round(DockConfig.iconSize * root.renderScale)) / 2) / 2 - width / 2)

        Repeater {
            model: DockConfig.indicators === "single"
                ? 1
                : Math.min(5, (root.item && root.item.toplevels ? root.item.toplevels.length : 0))
            delegate: Rectangle {
                width: Math.round(4 * root.renderScale)
                height: Math.round(4 * root.renderScale)
                radius: Math.round(2 * root.renderScale)
                color: Theme.accent
            }
        }
    }
}
