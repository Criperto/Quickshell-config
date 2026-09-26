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

    readonly property bool shouldBounce: root.isLaunching && root.closeScale > 0.7 && DockConfig.effectiveMacosBounce && Theme.animationsEnabled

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

    SequentialAnimation {
        id: bounceAnim
        loops: Animation.Infinite
        running: root.shouldBounce

        // 1. Anticipación: micro-compresión elástica antes del despegue (45ms)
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

        // 2. Despegue explosivo y vuelo al ápice (160ms): aceleración balística con estiramiento elástico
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

        // 3. Caída libre acelerada por gravedad (150ms): gana velocidad hacia el suelo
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

        // 4. Impacto elástico en el dock: compresión de rebote (40ms)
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

        // 5. Rebote elástico secundario (75ms): micro-hop con energía cinética residual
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

        // 6. Aterrizaje del rebote secundario (75ms)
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

        // 7. Pausa rítmica entre saltos (85ms): latido característico de macOS
        PauseAnimation {
            duration: 85
        }
    }

    onShouldBounceChanged: {
        if (!shouldBounce) {
            bounceAnim.stop()
            bounceSettleAnim.restart()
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
        opacity: root.closeOpacity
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
        opacity: root.closeOpacity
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
