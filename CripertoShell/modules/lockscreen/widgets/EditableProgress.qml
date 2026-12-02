import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import CripertoShell 1.0
import ".."
import "."

WidgetWrapper {
    id: root

    property var progressData: null
    objectData: progressData

    readonly property string progressSource: effectiveData ? (effectiveData.progressSource ?? "mediaProgress") : "mediaProgress"
    readonly property string progressStyle: effectiveData ? (effectiveData.progressStyle ?? "bar") : "bar"
    readonly property real progressThickness: effectiveData ? Math.max(2, Math.min(48, Number(effectiveData.progressThickness ?? 8.0) || 8.0)) : 8.0
    readonly property bool progressShowLabel: effectiveData ? (effectiveData.progressShowLabel !== undefined ? Boolean(effectiveData.progressShowLabel) : true) : true
    readonly property bool allowSeek: effectiveData ? (effectiveData.allowSeek !== false) : true

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 220) : 220
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 22) : 22
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real minScale: Math.min(effScaleX, effScaleY)

    contentWidth: Math.max(20, Math.round(baseW * effScaleX))
    contentHeight: Math.max(12, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    // Registro bajo demanda de estadísticas (/proc) solo si usa CPU/RAM
    property bool _registeredSysStats: false
    readonly property bool _wantsSysStats: progressSource === "cpuUsage" || progressSource === "ramUsage"

    function _syncSysStatsDemand() {
        if (_wantsSysStats && !_registeredSysStats) {
            _registeredSysStats = true
            LockEnv.sysStatsDemandCount++
        } else if (!_wantsSysStats && _registeredSysStats) {
            _registeredSysStats = false
            if (LockEnv.sysStatsDemandCount > 0) LockEnv.sysStatsDemandCount--
        }
    }

    on_WantsSysStatsChanged: _syncSysStatsDemand()
    Component.onCompleted: _syncSysStatsDemand()
    Component.onDestruction: {
        if (_registeredSysStats && LockEnv.sysStatsDemandCount > 0) {
            LockEnv.sysStatsDemandCount--
        }
        _registeredSysStats = false
    }

    readonly property real rawSourceRatio: {
        if (progressSource === "mediaProgress") return Math.max(0.0, Math.min(1.0, Number(LockEnv.mediaProgress) || 0.0))
        if (progressSource === "battery") return Math.max(0.0, Math.min(1.0, (Number(LockEnv.batteryPercentage) || 0.0) / 100.0))
        if (progressSource === "cpuUsage") return Math.max(0.0, Math.min(1.0, (Number(LockEnv.cpuUsage) || 0.0) / 100.0))
        if (progressSource === "ramUsage") return Math.max(0.0, Math.min(1.0, (Number(LockEnv.ramUsage) || 0.0) / 100.0))
        if (progressSource === "dayProgress") return Math.max(0.0, Math.min(1.0, Number(LockEnv.dayProgress) || 0.0))
        if (progressSource === "volume") return Math.max(0.0, Math.min(1.0, Number(LockEnv.masterVolume) || 0.0))
        return 0.5
    }

    readonly property string exprProgressVal: root.getExpr("progressValue")
    LockPropertyDriver {
        id: driverProgressVal
        propName: "progressValue"
        baseValue: root.rawSourceRatio
        expression: root.exprProgressVal
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
        scopeId: (root.effectiveData && root.effectiveData.groupId) ? root.effectiveData.groupId : "@"
    }

    readonly property real targetRatio: {
        var v = root.exprProgressVal !== "" ? Number(driverProgressVal.value) : root.rawSourceRatio
        if (isNaN(v)) return 0.0
        if (v > 1.5 && (progressSource === "custom" || root.exprProgressVal !== "")) v = v / 100.0
        return Math.max(0.0, Math.min(1.0, v))
    }

    property real smoothRatio: targetRatio
    Binding {
        target: root
        property: "smoothRatio"
        value: root.targetRatio
    }
    Behavior on smoothRatio {
        enabled: LockEnv.animationsAllowed
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }

    readonly property color baseFillCol: {
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "accent")
    }

    readonly property string exprTextColor: root.getExpr("textColor")
    LockColorPropertyDriver {
        id: driverFillCol
        propName: "textColor"
        baseColor: root.baseFillCol
        expression: root.exprTextColor
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
        scopeId: (root.effectiveData && root.effectiveData.groupId) ? root.effectiveData.groupId : "@"
        objId: root.effectiveData ? (root.effectiveData.id || "") : ""
    }

    readonly property color activeFillCol: {
        var col = root.exprTextColor !== "" ? driverFillCol.value : root.baseFillCol
        var fa = effectiveData ? Math.max(0.0, Math.min(1.0, effectiveData.fillAlpha ?? 1.0)) : 1.0
        return Qt.rgba(col.r, col.g, col.b, col.a * fa)
    }

    readonly property color trackCol: {
        if (root.progressSource === "mediaProgress") {
            var tc = Theme.text
            return Qt.rgba(tc.r, tc.g, tc.b, 0.22)
        }
        var s = Theme.surface
        var a = effectiveData ? Math.max(0.08, Math.min(0.65, (effectiveData.fillAlpha ?? 1.0) * 0.32)) : 0.28
        return Qt.rgba(s.r, s.g, s.b, a)
    }

    readonly property color borderCol: {
        if (!effectiveData || !effectiveData.strokeEnabled) return "transparent"
        if (effectiveData.isCustomStrokeColor) return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 0, 1.0)
        return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
    }
    readonly property real borderW: (effectiveData && effectiveData.strokeEnabled) ? (effectiveData.strokeWidth ?? 1.5) : 0.0

    readonly property var effectiveFillGradient: effectiveData ? (effectiveData.gradient || null) : null
    readonly property bool hasFillGradient: Boolean(!root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled)
    readonly property var effectiveGlassTintGradient: (root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled) ? root.effectiveFillGradient : null

    readonly property string labelFontFamily: {
        if (!effectiveData) return Theme.fontFamily
        if (effectiveData.useSystemFont && effectiveData.customFontFamily) return effectiveData.customFontFamily
        var fc = effectiveData.fontChoice ?? 0
        if (fc === 0) return Theme.fontFamilyDisplay || Theme.fontFamily
        if (fc === 2) return Theme.fontFamilyRounded || Theme.fontFamily
        if (fc === 3) return "monospace"
        return Theme.fontFamily
    }

    Item {
        x: Math.round(root.objPosX - root.contentWidth / 2)
        y: Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        opacity: root.objOpacity
        transformOrigin: Item.Center

        transform: PerspectiveTransform {
            originX: root.contentWidth * root.objPivotX
            originY: root.contentHeight * root.objPivotY
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        // Modo BARRA
        RowLayout {
            anchors.fill: parent
            visible: root.progressStyle !== "ring"
            spacing: Math.max(4, Math.round(8 * root.effScaleX))

            Item {
                id: barTrackContainer
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                readonly property real barH: Math.min(root.contentHeight, Math.max(4, Math.round(root.progressThickness * root.minScale)))
                Layout.preferredHeight: barH

                Loader {
                    anchors.fill: parent
                    active: root.visible && root.progressStyle !== "ring" && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
                    sourceComponent: LockLiquidGlass {
                        anchors.fill: parent
                        shapeMode: 0.0
                        radiusTopLeft: height * 0.5
                        radiusTopRight: radiusTopLeft
                        radiusBottomRight: radiusTopLeft
                        radiusBottomLeft: radiusTopLeft
                        sharedSource: root.sharedWallpaperGlassSource
                        wallpaperItem: root.wallpaperItem
                        centerPos: {
                            var dx = (barTrackContainer.x + barTrackContainer.width * 0.5) - root.contentWidth * 0.5
                            var rad = root.objRotation * Math.PI / 180.0
                            return Qt.point(root.objPosX + dx * Math.cos(rad), root.objPosY + dx * Math.sin(rad))
                        }
                        screenSize: Qt.size(root.screenWidth, root.screenHeight)
                        rotation: root.objRotation
                        bezel: root.objLiquidBezel
                        thickness: root.objLiquidThickness
                        ior: root.objLiquidIor
                        dispersion: root.objLiquidDispersion
                        frost: root.objLiquidFrost
                        saturation: root.objLiquidSaturation
                        rim: root.objLiquidRim
                        lightAngle: root.objLiquidLightAngle
                        tintColor: root.trackCol
                        tintGradient: root.effectiveGlassTintGradient
                        tintAmount: root.objLiquidTintAmount
                    }
                }

                Rectangle {
                    id: barTrack
                    anchors.fill: parent
                    radius: height * 0.5
                    color: root.objLiquidGlassEnabled ? "transparent" : root.trackCol
                    border.color: root.borderCol
                    border.width: root.borderW
                    clip: true

                    Rectangle {
                        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                        width: Math.max(root.smoothRatio > 0.005 ? parent.height * 0.5 : 0, Math.round(parent.width * root.smoothRatio))
                        radius: parent.radius
                        color: root.hasFillGradient ? "transparent" : root.activeFillCol

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            visible: root.hasFillGradient
                            color: "#ffffff"
                            layer.enabled: root.hasFillGradient && root.visible && root.progressStyle !== "ring"
                            layer.smooth: true
                            layer.effect: (root.hasFillGradient && root.visible && root.progressStyle !== "ring") ? fillGradEffectComp : null
                        }
                    }
                }

                Rectangle {
                    id: mediaScrubberThumb
                    visible: root.progressSource === "mediaProgress" && root.allowSeek
                    width: Math.max(4, Math.round(6 * root.minScale))
                    height: Math.max(barTrack.height + 6, Math.round(20 * root.minScale))
                    radius: width * 0.5
                    anchors.verticalCenter: barTrack.verticalCenter
                    x: Math.max(0, Math.min(barTrack.width - width, Math.round(barTrack.width * root.smoothRatio - width * 0.5)))
                    color: root.activeFillCol
                    scale: seekMouseArea.pressed ? 1.25 : 1.0
                    Behavior on scale {
                        enabled: LockEnv.animationsAllowed
                        NumberAnimation { duration: 100; easing.type: Easing.OutQuad }
                    }
                }

                MouseArea {
                    id: seekMouseArea
                    anchors.left: barTrack.left
                    anchors.right: barTrack.right
                    anchors.verticalCenter: barTrack.verticalCenter
                    height: Math.max(barTrack.height, Math.round(22 * root.minScale))
                    readonly property bool canSeekMedia: root.isRuntimeInteractive && !root.hasActions && root.allowSeek && root.progressSource === "mediaProgress" && root.hasPlayer && root.player.lengthSupported && root.player.length > 0
                    enabled: canSeekMedia && root.objOpacity > 0.01
                    hoverEnabled: enabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    function seekAt(mx) {
                        if (!canSeekMedia || barTrack.width <= 0) return
                        var ratio = Math.max(0.0, Math.min(1.0, mx / barTrack.width))
                        root.player.position = ratio * root.player.length
                        LockEnv._mediaPollTick++
                    }
                    onPressed: mouse => {
                        seekAt(mouse.x)
                        mouse.accepted = true
                    }
                    onPositionChanged: mouse => {
                        if (pressed) seekAt(mouse.x)
                    }
                }
            }

            Text {
                visible: root.progressShowLabel
                text: Math.round(root.smoothRatio * 100) + "%"
                color: Theme.text
                font {
                    family: root.labelFontFamily
                    pixelSize: Math.max(9, Math.round((effectiveData ? (effectiveData.baseFontSize ?? 12) : 12) * root.minScale))
                    bold: true
                }
                Layout.alignment: Qt.AlignVCenter
            }
        }

        // Modo ANILLO
        Item {
            id: ringBox
            anchors.centerIn: parent
            visible: root.progressStyle === "ring"
            readonly property real side: Math.max(20, Math.min(root.contentWidth, root.contentHeight))
            width: side
            height: side
            readonly property real strokeW: Math.max(2, Math.min(side * 0.35, root.progressThickness * root.minScale))
            readonly property real arcRadius: Math.max(4, (side - strokeW) / 2.0)

            Loader {
                anchors.fill: parent
                active: root.visible && root.progressStyle === "ring" && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
                sourceComponent: LockLiquidGlass {
                    anchors.fill: parent
                    shapeMode: 0.0
                    radiusTopLeft: ringBox.width * 0.5
                    radiusTopRight: radiusTopLeft
                    radiusBottomRight: radiusTopLeft
                    radiusBottomLeft: radiusTopLeft
                    sharedSource: root.sharedWallpaperGlassSource
                    wallpaperItem: root.wallpaperItem
                    centerPos: Qt.point(root.objPosX, root.objPosY)
                    screenSize: Qt.size(root.screenWidth, root.screenHeight)
                    rotation: root.objRotation
                    bezel: root.objLiquidBezel
                    thickness: root.objLiquidThickness
                    ior: root.objLiquidIor
                    dispersion: root.objLiquidDispersion
                    frost: root.objLiquidFrost
                    saturation: root.objLiquidSaturation
                    rim: root.objLiquidRim
                    lightAngle: root.objLiquidLightAngle
                    tintColor: root.trackCol
                    tintGradient: root.effectiveGlassTintGradient
                    tintAmount: root.objLiquidTintAmount
                }
            }

            Shape {
                id: ringShape
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.trackCol
                    strokeWidth: ringBox.strokeW
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: ringBox.width / 2.0
                        centerY: ringBox.height / 2.0
                        radiusX: ringBox.arcRadius
                        radiusY: ringBox.arcRadius
                        startAngle: -90
                        sweepAngle: 360
                    }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.smoothRatio > 0.002 ? root.activeFillCol : "transparent"
                    strokeWidth: ringBox.strokeW
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: ringBox.width / 2.0
                        centerY: ringBox.height / 2.0
                        radiusX: ringBox.arcRadius
                        radiusY: ringBox.arcRadius
                        startAngle: -90
                        sweepAngle: root.smoothRatio > 0.002 ? Math.max(0.5, root.smoothRatio * 360.0) : 0
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.progressShowLabel
                text: Math.round(root.smoothRatio * 100) + "%"
                color: Theme.text
                font {
                    family: root.labelFontFamily
                    pixelSize: Math.max(8, Math.round(Math.min(ringBox.width * 0.28, (effectiveData ? (effectiveData.baseFontSize ?? 12) : 12) * root.minScale)))
                    bold: true
                }
            }
        }
    }

    Component {
        id: fillGradEffectComp
        LockGradientEffect {
            gradientData: root.effectiveFillGradient
        }
    }
}
