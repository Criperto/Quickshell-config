import CripertoShell 1.0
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
    property int effectiveIconSize: DockConfig.iconSize
    property int unreadCount: 0
    property bool isUrgent: false

    onIsUrgentChanged: {
        if (isUrgent) bounceOnce()
    }

    property bool isLaunching: false

    readonly property bool shouldBounce: root.isLaunching && root.closeScale > 0.7 && DockConfig.effectiveMacosBounce && Theme.animationsEnabled && !GamemodeService.gamemodeActive

    // Altura del salto en píxeles (calibrada para no desbordar la superficie Wayland)
    readonly property real _maxBounceHop: Math.round(14 * root.renderScale)
    property real _bouncePos: 0
    property real _squashX: 1.0
    property real _squashY: 1.0

    // Animación de asentamiento suave al finalizar o cancelar mid-air
    ParallelAnimation {
        id: bounceSettleAnim
        NumberAnimation {
            target: root
            property: "_bouncePos"
            to: 0
            duration: 140
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "_squashX"
            to: 1.0
            duration: 140
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "_squashY"
            to: 1.0
            duration: 140
            easing.type: Easing.OutCubic
        }
    }

    property bool _singleBounceMode: false

    SequentialAnimation {
        id: bounceAnim
        loops: root._singleBounceMode ? 1 : Animation.Infinite
        running: root.shouldBounce

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "_squashY"
                from: 1.0
                to: 0.92
                duration: 45
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "_squashX"
                from: 1.0
                to: 1.06
                duration: 45
                easing.type: Easing.OutQuad
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "_bouncePos"
                from: 0
                to: root._maxBounceHop
                duration: 160
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "_squashY"
                from: 0.92
                to: 1.08
                duration: 110
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "_squashX"
                from: 1.06
                to: 0.94
                duration: 110
                easing.type: Easing.OutQuad
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "_bouncePos"
                from: root._maxBounceHop
                to: 0
                duration: 150
                easing.type: Easing.InQuad
            }
            NumberAnimation {
                target: root
                property: "_squashY"
                to: 1.0
                duration: 110
                easing.type: Easing.InQuad
            }
            NumberAnimation {
                target: root
                property: "_squashX"
                to: 1.0
                duration: 110
                easing.type: Easing.InQuad
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "_squashY"
                from: 1.0
                to: 0.88
                duration: 40
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "_squashX"
                from: 1.0
                to: 1.10
                duration: 40
                easing.type: Easing.OutQuad
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "_bouncePos"
                from: 0
                to: Math.round(root._maxBounceHop * 0.30)
                duration: 75
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "_squashY"
                from: 0.88
                to: 1.03
                duration: 75
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "_squashX"
                from: 1.10
                to: 0.98
                duration: 75
                easing.type: Easing.OutQuad
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "_bouncePos"
                from: Math.round(root._maxBounceHop * 0.30)
                to: 0
                duration: 75
                easing.type: Easing.InQuad
            }
            NumberAnimation {
                target: root
                property: "_squashY"
                to: 1.0
                duration: 75
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: root
                property: "_squashX"
                to: 1.0
                duration: 75
                easing.type: Easing.OutCubic
            }
        }

        PauseAnimation {
            duration: root._singleBounceMode ? 0 : 85
        }

        onFinished: {
            if (root._singleBounceMode) {
                root._singleBounceMode = false
                bounceSettleAnim.restart()
            }
        }
    }

    onShouldBounceChanged: {
        if (shouldBounce) {
            if (_singleBounceMode) {
                _singleBounceMode = false
                bounceAnim.restart()
            }
        } else if (!_singleBounceMode) {
            bounceAnim.stop()
            if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                bounceSettleAnim.restart()
            } else {
                bounceSettleAnim.stop()
                _bouncePos = 0
                _squashX = 1.0
                _squashY = 1.0
            }
        }
    }

    function bounceOnce() {
        if (!DockConfig.effectiveMacosBounce || !Theme.animationsEnabled || GamemodeService.gamemodeActive) return
        if (bounceAnim.running) return
        _singleBounceMode = true
        bounceAnim.restart()
    }

    readonly property bool isSpecialIcon: !!(root.item && (root.item.isLauncher || root.item.isStack))
    readonly property bool hasInstance: !!(item && !item.isSeparator && !isSpecialIcon && item.toplevels && item.toplevels.length > 0)
    readonly property real _dimOpacity: (DockConfig.dimUnlaunchedPinned && root.item && root.item.pinned && !root.hasInstance && !root.hovered && !root.isSpecialIcon) ? 0.62 : 1.0
    readonly property real _shapeRadius: {
        var sz = root.effectiveIconSize * root.renderScale
        if (DockConfig.iconShape === "squircle") return Math.round(sz * 0.28)
        if (DockConfig.iconShape === "circle") return Math.round(sz / 2)
        return GeneralConfig.iconRadius * sz / 200
    }
    readonly property bool _hasFocusedInstance: {
        if (!root.hasInstance || !root.item || !root.item.toplevels) return false
        var activeAddr = HyprlandEvents.activeWindowAddress ? String(HyprlandEvents.activeWindowAddress).toLowerCase() : ""
        if (!activeAddr) return false
        if (!activeAddr.startsWith("0x")) activeAddr = "0x" + activeAddr
        for (var i = 0; i < root.item.toplevels.length; i++) {
            var a = String(root.item.toplevels[i].address || "").toLowerCase()
            if (a && !a.startsWith("0x")) a = "0x" + a
            if (a === activeAddr) return true
        }
        return false
    }
    readonly property color _indicatorColor: {
        var base = Theme.accent
        if (DockConfig.indicatorColorMode === "custom") base = DockConfig.customIndicatorColor
        if (DockConfig.indicatorColorMode === "dim_inactive" && !root._hasFocusedInstance) {
            return Qt.rgba(base.r, base.g, base.b, 0.45)
        }
        return base
    }

    width: Math.round((root.effectiveIconSize + 8) * root.renderScale)
    height: Math.round((root.effectiveIconSize + 8) * root.renderScale)
    scale: 1.0 / root.renderScale
    transformOrigin: Item.Center

    Rectangle {
        id: itemBg
        anchors.centerIn: parent
        width: root.width
        height: root.height
        radius: Math.round(12 * root.renderScale)

        color: (root.isPressed && !DockConfig.macosAnimation)
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
            : "transparent"
        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !DockConfig.macosAnimation
            ColorAnimation { duration: DockConfig.animDragHoverDuration }
        }

        scale: root.hovered ? 1.10 : 1.0
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: DockConfig.animDragHoverDuration; easing.type: Easing.OutCubic }
        }

        opacity: root.closeOpacity

        transform: [
            Translate {
                x: (root.effectivePosition === "left" ? root._bouncePos : (root.effectivePosition === "right" ? -root._bouncePos : 0))
                y: (root.effectivePosition === "bottom" ? -root._bouncePos : (root.effectivePosition === "top" ? root._bouncePos : 0))
            },
            Scale {
                xScale: root.closeScale * (root.isHorizontal ? root._squashX : root._squashY)
                yScale: root.closeScale * (root.isHorizontal ? root._squashY : root._squashX)
                origin.x: root.effectivePosition === "left" ? 0 : (root.effectivePosition === "right" ? itemBg.width : itemBg.width / 2)
                origin.y: root.effectivePosition === "top" ? 0 : (root.effectivePosition === "bottom" ? itemBg.height : itemBg.height / 2)
            }
        ]

        ClippingRectangle {
            id: iconClip
            anchors.centerIn: parent
            width:  Math.round(root.effectiveIconSize * root.renderScale)
            height: Math.round(root.effectiveIconSize * root.renderScale)
            radius: root._shapeRadius
            color: "transparent"
            opacity: root._dimOpacity
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            Item {
                id: specialIconBox
                visible: root.isSpecialIcon
                anchors.centerIn: parent
                width: Math.round(iconClip.width * 0.72)
                height: Math.round(iconClip.height * 0.72)

                Image {
                    id: specialIco
                    anchors.fill: parent
                    asynchronous: true
                    smooth: true
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(width, height)
                    source: !root.isSpecialIcon ? "" : (
                        root.item.isLauncher
                            ? (Theme.iconsPath + "apps.svg")
                            : (Theme.iconsPath + ((root.item.stackData && root.item.stackData.icon) ? root.item.stackData.icon : "folder.svg"))
                    )
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: (root.item && root.item.isStack) ? Theme.accent : Theme.text
                    }
                }
            }

            Image {
                id: appIco
                property int _tryIdx: 0
                property string _lastResolvedBase: ""
                property bool _hasLoadedOnce: false

                anchors.fill: parent
                asynchronous: true
                cache: true
                smooth: true
                mipmap: root.renderScale > 1.0
                fillMode: Image.PreserveAspectFit
                sourceSize: root.renderScale > 1.0 ? Qt.size(256, 256) : Qt.size(64, 64)

                function _resolveCandidates() {
                    if (!root.item || root.isSpecialIcon) return []
                    var appObj = root.item.app || null
                    var rawId = (appObj && appObj.id) ? appObj.id : (root.item.appId || root.item.windowClass || "")
                    var cleanId = rawId.replace(/^__cls:/, "")

                    var candidates = []
                    if (appObj && appObj.icon) {
                        candidates = AppService.iconCandidates(appObj.icon)
                    }
                    if (candidates.length === 0 && cleanId) {
                        candidates = AppService.iconCandidates(cleanId)
                    }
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

                    var rev = AppService.iconRevision
                    return candidates.map(function(c) {
                        if (c.startsWith("file://") && c.indexOf("?v=") === -1) {
                            return c + "?v=" + rev
                        }
                        return c
                    })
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
                    var targetBase = target.replace(/\?v=\d+/, "")

                    var wasModified = false
                    if (_hasLoadedOnce && _lastResolvedBase !== "") {
                        if (_lastResolvedBase !== targetBase) {
                            wasModified = true
                        } else {
                            var curId = (root.item && (root.item.appId || (root.item.app && root.item.app.id))) || ""
                            if (curId && AppService.updatedAppIds && AppService.updatedAppIds[curId]) {
                                wasModified = true
                            }
                        }
                    }

                    _lastResolvedBase = targetBase
                    _hasLoadedOnce = true
                    _tryIdx = 0
                    _srcs = Qt.binding(function() { return appIco._resolveCandidates() })

                    if (source === target) {
                        source = ""
                    }
                    source = Qt.binding(function() {
                        return (appIco._srcs && appIco._tryIdx >= 0 && appIco._tryIdx < appIco._srcs.length)
                            ? appIco._srcs[appIco._tryIdx]
                            : ""
                    })

                    // Si es un icono fijado que se actualizó de forma independiente (no cambio de tema global), dar saltito
                    if (wasModified && root.item && root.item.pinned && AppService.lastUpdateReason === "desktop") {
                        Qt.callLater(function() {
                            root.bounceOnce()
                        })
                    }
                }

                Component.onCompleted: {
                    if (_srcs && _srcs.length > 0) {
                        _lastResolvedBase = _srcs[0].replace(/\?v=\d+/, "")
                        _hasLoadedOnce = true
                    }
                }

                visible: !root.isSpecialIcon && status === Image.Ready && paintedWidth > 0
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
            visible: !root.isSpecialIcon && (appIco.source === "" || appIco.status === Image.Null
                || ((appIco.status === Image.Error || (appIco.status === Image.Ready && appIco.paintedWidth === 0))
                    && appIco._tryIdx >= appIco._srcs.length - 1))
            anchors.centerIn: parent
            width: Math.round(root.effectiveIconSize * root.renderScale)
            height: Math.round(root.effectiveIconSize * root.renderScale)
            radius: root._shapeRadius
            opacity: root._dimOpacity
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
                font { pixelSize: Math.round(root.effectiveIconSize * root.renderScale * 0.4); bold: true; family: Theme.fontFamily }
            }
        }
        Rectangle {
            id: notifBadge
            visible: DockConfig.showNotificationBadges && root.unreadCount > 0 && !root.isSpecialIcon
            z: 5
            readonly property int _minSz: Math.round(16 * root.renderScale)
            readonly property bool _isDot: DockConfig.notificationBadgeStyle === "dot"
            readonly property color _badgeBg: DockConfig.notificationBadgeColorMode === "accent" ? Theme.accent : Theme.danger
            height: _isDot ? Math.round(9 * root.renderScale) : _minSz
            width: _isDot ? height : Math.max(_minSz, badgeText.implicitWidth + Math.round(8 * root.renderScale))
            radius: _isDot
                ? (height / 2)
                : (DockConfig.notificationBadgeRadius < 0
                    ? (height / 2)
                    : Math.min(height / 2, Math.round(DockConfig.notificationBadgeRadius * root.renderScale)))
            color: _badgeBg
            border.width: 0
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Math.round(1 * root.renderScale)
            anchors.rightMargin: Math.round(1 * root.renderScale)

            Text {
                id: badgeText
                visible: !notifBadge._isDot
                anchors.centerIn: parent
                text: root.unreadCount > 99 ? "99+" : String(root.unreadCount)
                color: Theme.textOn(notifBadge._badgeBg)
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(8, Math.round(9 * root.renderScale))
                font.bold: true
            }
        }
    }

    // Indicadores de instancias de ventana
    Row {
        visible: root.showIndicators && DockConfig.indicators !== "none" && root.isHorizontal && root.hasInstance
        opacity: root.closeOpacity
        spacing: Math.round(3 * root.renderScale)
        anchors.horizontalCenter: parent.horizontalCenter
        height: Math.round(5 * root.renderScale)
        y: root.effectivePosition === "top"
           ? Math.round(2 * root.renderScale)
           : Math.round(root.height - 6 * root.renderScale)

        Repeater {
            model: DockConfig.indicators === "single"
                ? 1
                : Math.min(5, (root.item && root.item.toplevels ? root.item.toplevels.length : 0))
            delegate: Rectangle {
                readonly property string _style: DockConfig.indicatorStyle || "dot"
                width: _style === "underline" ? Math.round(18 * root.renderScale)
                     : (_style === "glow" ? Math.round(14 * root.renderScale)
                     : (_style === "pill" ? Math.round(12 * root.renderScale)
                     : (_style === "ring" ? Math.round(5 * root.renderScale)
                     : Math.round(4 * root.renderScale))))
                height: _style === "underline" ? Math.round(2 * root.renderScale)
                      : (_style === "pill" ? Math.round(3.5 * root.renderScale)
                      : (_style === "ring" ? Math.round(5 * root.renderScale)
                      : Math.round(4 * root.renderScale)))
                radius: _style === "ring" ? width / 2 : Math.round(2 * root.renderScale)
                color: _style === "ring" ? "transparent" : root._indicatorColor
                border.width: _style === "ring" ? Math.max(1, Math.round(1.5 * root.renderScale)) : 0
                border.color: root._indicatorColor

                Rectangle {
                    visible: parent._style === "glow"
                    anchors.centerIn: parent
                    width: parent.width + Math.round(4 * root.renderScale)
                    height: parent.height + Math.round(4 * root.renderScale)
                    radius: height / 2
                    color: Qt.rgba(root._indicatorColor.r, root._indicatorColor.g, root._indicatorColor.b, 0.35)
                    z: -1
                }
            }
        }
    }

    Column {
        visible: root.showIndicators && DockConfig.indicators !== "none" && !root.isHorizontal && root.hasInstance
        opacity: root.closeOpacity
        spacing: Math.round(3 * root.renderScale)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(5 * root.renderScale)
        x: root.effectivePosition === "right"
           ? Math.round(root.width - 6 * root.renderScale)
           : Math.round(2 * root.renderScale)

        Repeater {
            model: DockConfig.indicators === "single"
                ? 1
                : Math.min(5, (root.item && root.item.toplevels ? root.item.toplevels.length : 0))
            delegate: Rectangle {
                readonly property string _style: DockConfig.indicatorStyle || "dot"
                width: _style === "underline" ? Math.round(2 * root.renderScale)
                     : (_style === "pill" ? Math.round(3.5 * root.renderScale)
                     : (_style === "ring" ? Math.round(5 * root.renderScale)
                     : Math.round(4 * root.renderScale)))
                height: _style === "underline" ? Math.round(18 * root.renderScale)
                      : (_style === "glow" ? Math.round(14 * root.renderScale)
                      : (_style === "pill" ? Math.round(12 * root.renderScale)
                      : (_style === "ring" ? Math.round(5 * root.renderScale)
                      : Math.round(4 * root.renderScale))))
                radius: _style === "ring" ? width / 2 : Math.round(2 * root.renderScale)
                color: _style === "ring" ? "transparent" : root._indicatorColor
                border.width: _style === "ring" ? Math.max(1, Math.round(1.5 * root.renderScale)) : 0
                border.color: root._indicatorColor

                Rectangle {
                    visible: parent._style === "glow"
                    anchors.centerIn: parent
                    width: parent.width + Math.round(4 * root.renderScale)
                    height: parent.height + Math.round(4 * root.renderScale)
                    radius: width / 2
                    color: Qt.rgba(root._indicatorColor.r, root._indicatorColor.g, root._indicatorColor.b, 0.35)
                    z: -1
                }
            }
        }
    }
}
