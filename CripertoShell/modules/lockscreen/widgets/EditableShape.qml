import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell.Services.Mpris
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var shapeData: null
    objectData: shapeData

    readonly property bool isMask: effectiveData ? (effectiveData.isMask ?? false) : false
    readonly property string maskTargetId: effectiveData ? (effectiveData.maskTargetId ?? "") : ""
    readonly property bool hasMaskTargets: {
        if (!root.isMask) return false
        var targets = (effectiveData && effectiveData.maskTargetIds) ? effectiveData.maskTargetIds : (root.maskTargetId ? [root.maskTargetId] : [])
        return targets && targets.length > 0
    }
    readonly property bool isMaskTransparentFill: root.isMask && root.hasMaskTargets

    // ── MPRIS & Reproductor Multimedia ──
    property var playerOverride: undefined
    readonly property var player: playerOverride !== undefined ? playerOverride : LockEnv.player
    readonly property bool hasPlayer: Boolean(player)
    readonly property bool hideWhenNoMedia: effectiveData ? (effectiveData.hideWhenNoMedia ?? false) : false

    // ── Propiedades de Forma ──
    readonly property string shapeType: effectiveData ? (effectiveData.shapeType ?? "rectangle") : "rectangle"
    readonly property bool isCircle: shapeType === "circle"
    LockPropertyDriver {
        id: driverRadiusUniform
        propName: "radiusUniform"
        baseValue: effectiveData ? (effectiveData.radiusUniform ?? 16.0) : 16.0
        expression: root.getExpr("radiusUniform")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real radiusUniform: driverRadiusUniform.value
    readonly property bool radiusIndependent: effectiveData ? (effectiveData.radiusIndependent ?? false) : false
    LockPropertyDriver {
        id: driverRadiusTopLeft
        propName: "radiusTopLeft"
        baseValue: effectiveData ? (effectiveData.radiusTopLeft ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
        expression: root.getExpr("radiusTopLeft")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real radiusTopLeft: Math.max(0.0, driverRadiusTopLeft.value)

    LockPropertyDriver {
        id: driverRadiusTopRight
        propName: "radiusTopRight"
        baseValue: effectiveData ? (effectiveData.radiusTopRight ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
        expression: root.getExpr("radiusTopRight")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real radiusTopRight: Math.max(0.0, driverRadiusTopRight.value)

    LockPropertyDriver {
        id: driverRadiusBottomRight
        propName: "radiusBottomRight"
        baseValue: effectiveData ? (effectiveData.radiusBottomRight ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
        expression: root.getExpr("radiusBottomRight")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real radiusBottomRight: Math.max(0.0, driverRadiusBottomRight.value)

    LockPropertyDriver {
        id: driverRadiusBottomLeft
        propName: "radiusBottomLeft"
        baseValue: effectiveData ? (effectiveData.radiusBottomLeft ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
        expression: root.getExpr("radiusBottomLeft")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real radiusBottomLeft: Math.max(0.0, driverRadiusBottomLeft.value)

    // Polígono / Triángulo
    LockPropertyDriver {
        id: driverPolygonSides
        propName: "polygonSides"
        baseValue: effectiveData ? (effectiveData.polygonSides ?? 3) : 3
        expression: root.getExpr("polygonSides")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property int polygonSides: Math.max(3, Math.round(driverPolygonSides.value))

    LockPropertyDriver {
        id: driverPolygonRadius
        propName: "polygonRadius"
        baseValue: effectiveData ? (effectiveData.polygonRadius ?? 0.0) : 0.0
        expression: root.getExpr("polygonRadius")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real polygonRadius: Math.max(0.0, driverPolygonRadius.value)

    // Círculo / Arco / Dona
    LockPropertyDriver {
        id: driverCircleStart
        propName: "circleStart"
        baseValue: effectiveData ? (effectiveData.circleStart ?? 0.0) : 0.0
        expression: root.getExpr("circleStart")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real circleStart: driverCircleStart.value

    LockPropertyDriver {
        id: driverCircleSweep
        propName: "circleSweep"
        baseValue: effectiveData ? (effectiveData.circleSweep ?? 360.0) : 360.0
        expression: root.getExpr("circleSweep")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real circleSweep: driverCircleSweep.value

    LockPropertyDriver {
        id: driverCircleRatio
        propName: "circleRatio"
        baseValue: effectiveData ? (effectiveData.circleRatio ?? 0.0) : 0.0
        expression: root.getExpr("circleRatio")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real circleRatio: {
        var cr = driverCircleRatio.value
        return cr > 1.0 ? Math.max(0.0, Math.min(0.99, cr / 100.0)) : Math.max(0.0, Math.min(0.99, cr))
    }

    // Estrella
    LockPropertyDriver {
        id: driverStarPoints
        propName: "starPoints"
        baseValue: effectiveData ? (effectiveData.starPoints ?? 5) : 5
        expression: root.getExpr("starPoints")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property int starPoints: Math.max(3, Math.round(driverStarPoints.value))

    LockPropertyDriver {
        id: driverStarRatio
        propName: "starRatio"
        baseValue: effectiveData ? (effectiveData.starRatio ?? 0.382) : 0.382
        expression: root.getExpr("starRatio")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real starRatio: {
        var sr = driverStarRatio.value
        return sr > 1.0 ? Math.max(0.05, Math.min(0.95, sr / 100.0)) : Math.max(0.05, Math.min(0.95, sr))
    }

    LockPropertyDriver {
        id: driverStarRadius
        propName: "starRadius"
        baseValue: effectiveData ? (effectiveData.starRadius ?? 0.0) : 0.0
        expression: root.getExpr("starRadius")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real starRadius: Math.max(0.0, driverStarRadius.value)

    baseContentWidth: effectiveData ? (effectiveData.baseWidth ?? 240) : 240
    baseContentHeight: effectiveData ? (effectiveData.baseHeight ?? 160) : 160

    // ── Dimensiones y Transformación ──
    readonly property real baseW: driverWidth.value
    readonly property real baseH: driverHeight.value
    readonly property real effScaleX: Math.max(0.01, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.01, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(0, (root.isPositionAnimating || root.isSizeAnimating) ? (baseW * effScaleX) : Math.round(baseW * effScaleX))
    contentHeight: Math.max(0, (root.isPositionAnimating || root.isSizeAnimating) ? (baseH * effScaleY) : Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    readonly property alias contentW: root.contentWidth
    readonly property alias contentH: root.contentHeight
    objectDisplayName: (root.shapeData && root.shapeData.name) ? root.shapeData.name : "Forma"


    // ── Colores de Relleno y Trazado ──
    LockPropertyDriver {
        id: driverFillAlpha
        propName: "fillAlpha"
        baseValue: effectiveData ? (effectiveData.fillAlpha ?? 1.0) : 1.0
        expression: root.getExpr("fillAlpha")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real effFillAlpha: {
        var fa = driverFillAlpha.value
        return fa > 1.0 ? Math.max(0.0, Math.min(1.0, fa / 100.0)) : Math.max(0.0, Math.min(1.0, fa))
    }

    readonly property color objFillColor: {
        if (!effectiveData) return ColorUtils.resolveColorWithAlpha("surface", 1.0)
        if (effectiveData.isCustomColor) {
            return Qt.hsva(effectiveData.customHue ?? 0, effectiveData.customSat ?? 0, effectiveData.customVal ?? 1, root.effFillAlpha)
        }
        return ColorUtils.resolveColorWithAlpha(effectiveData.textColorChoice ?? "surface", root.effFillAlpha)
    }

    readonly property bool objStrokeEnabled: effectiveData ? (effectiveData.strokeEnabled ?? false) : false
    LockPropertyDriver {
        id: driverStrokeWidth
        propName: "strokeWidth"
        baseValue: effectiveData ? (effectiveData.strokeWidth ?? 1.5) : 1.5
        expression: root.getExpr("strokeWidth")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real objStrokeWidth: Math.max(0.0, driverStrokeWidth.value)

    readonly property color objStrokeColor: {
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomStrokeColor) {
            return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 1, 1.0)
        }
        return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
    }

    LockColorPropertyDriver {
        id: driverFillColor
        propName: "fillColor"
        baseColor: root.objFillColor
        expression: root.getExpr("fillColor")
        scopeId: root.scopeId
        objId: root.effectiveData ? (root.effectiveData.id ?? "") : ""
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }

    LockColorPropertyDriver {
        id: driverStrokeColor
        propName: "strokeColor"
        baseColor: root.objStrokeColor
        expression: root.getExpr("strokeColor")
        scopeId: root.scopeId
        objId: root.effectiveData ? (root.effectiveData.id ?? "") : ""
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }

    readonly property color activeFillColor: root.getExpr("fillColor") !== "" ? driverFillColor.value : objFillColor

    readonly property color effectiveFillColor: root.objLiquidGlassEnabled
        ? "transparent"
        : (root.objBlurEnabled
            ? Qt.hsva(activeFillColor.hsvHue, activeFillColor.hsvSaturation, activeFillColor.hsvValue, root.objGlassTintOpacity)
            : activeFillColor)

    readonly property color effectiveStrokeColor: root.getExpr("strokeColor") !== "" ? driverStrokeColor.value : objStrokeColor

    readonly property var effectiveFillGradient: effectiveData ? (effectiveData.gradient || null) : null
    readonly property bool hasFillGradient: Boolean(!root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled)
    readonly property var effectiveStrokeGradient: effectiveData ? (effectiveData.strokeGradient || null) : null
    readonly property bool hasStrokeGradient: Boolean(!root.isMask && root.objStrokeEnabled && root.effectiveStrokeGradient && root.effectiveStrokeGradient.enabled)
    readonly property var effectiveGlassTintGradient: (root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled) ? root.effectiveFillGradient : null

    // ── Sombra Proyectada ──
    readonly property bool objShadowEnabled: (!root.isMask) && (effectiveData ? (effectiveData.shadowEnabled ?? false) : false)

    readonly property real baseShadowOffsetX: effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0
    readonly property string exprShadowOffsetX: root.getExpr("shadowOffsetX")
    LockPropertyDriver {
        id: driverShadowOffsetX
        propName: "shadowOffsetX"
        baseValue: root.baseShadowOffsetX
        expression: root.exprShadowOffsetX
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real objShadowOffsetX: root.exprShadowOffsetX !== "" ? driverShadowOffsetX.value : root.baseShadowOffsetX

    readonly property real baseShadowOffsetY: effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0
    readonly property string exprShadowOffsetY: root.getExpr("shadowOffsetY")
    LockPropertyDriver {
        id: driverShadowOffsetY
        propName: "shadowOffsetY"
        baseValue: root.baseShadowOffsetY
        expression: root.exprShadowOffsetY
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real objShadowOffsetY: root.exprShadowOffsetY !== "" ? driverShadowOffsetY.value : root.baseShadowOffsetY

    readonly property real baseShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property string exprShadowBlur: root.getExpr("shadowBlur")
    LockPropertyDriver {
        id: driverShadowBlur
        propName: "shadowBlur"
        baseValue: root.baseShadowBlur
        expression: root.exprShadowBlur
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real objShadowBlur: {
        var sb = root.exprShadowBlur !== "" ? driverShadowBlur.value : root.baseShadowBlur
        return sb > 1.0 ? Math.max(0.0, Math.min(1.0, sb / 100.0)) : Math.max(0.0, Math.min(1.0, sb))
    }

    readonly property color objShadowColor: {
        if (!effectiveData) return Qt.rgba(0, 0, 0, 0.85)
        var a = effectiveData.customShadowAlpha ?? 0.85
        if (effectiveData.isCustomShadowColor) {
            return Qt.hsva(effectiveData.customShadowHue ?? 0, effectiveData.customShadowSat ?? 0, effectiveData.customShadowVal ?? 0, a)
        }
        return ColorUtils.resolveColorWithAlpha(effectiveData.shadowColorChoice ?? "black", a)
    }

    // ── Frosted Glass ──
    readonly property bool objBlurEnabled: (!root.isMask) && (effectiveData ? (effectiveData.blurEnabled ?? false) : false)

    readonly property real baseBlurAmount: effectiveData ? (effectiveData.blurAmount ?? 0.85) : 0.85
    readonly property string exprBlurAmount: root.getExpr("blurAmount")
    LockPropertyDriver {
        id: driverBlurAmount
        propName: "blurAmount"
        baseValue: root.baseBlurAmount
        expression: root.exprBlurAmount
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real objBlurAmount: {
        var ba = root.exprBlurAmount !== "" ? driverBlurAmount.value : root.baseBlurAmount
        return ba > 1.0 ? Math.max(0.0, Math.min(1.0, ba / 100.0)) : Math.max(0.0, Math.min(1.0, ba))
    }

    readonly property real baseBlurMax: effectiveData ? (effectiveData.blurMax ?? 48.0) : 48.0
    readonly property string exprBlurMax: root.getExpr("blurMax")
    LockPropertyDriver {
        id: driverBlurMax
        propName: "blurMax"
        baseValue: root.baseBlurMax
        expression: root.exprBlurMax
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real objBlurMax: Math.max(0.0, root.exprBlurMax !== "" ? driverBlurMax.value : root.baseBlurMax)

    readonly property real baseGlassTintOpacity: effectiveData ? (effectiveData.glassTintOpacity ?? 0.35) : 0.35
    readonly property string exprGlassTintOpacity: root.getExpr("glassTintOpacity")
    LockPropertyDriver {
        id: driverGlassTintOpacity
        propName: "glassTintOpacity"
        baseValue: root.baseGlassTintOpacity
        expression: root.exprGlassTintOpacity
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real objGlassTintOpacity: {
        var gto = root.exprGlassTintOpacity !== "" ? driverGlassTintOpacity.value : root.baseGlassTintOpacity
        return gto > 1.0 ? Math.max(0.0, Math.min(1.0, gto / 100.0)) : Math.max(0.0, Math.min(1.0, gto))
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 1. CAPA DE SOMBRA EXTERIOR
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: !root.isMask && root.objShadowEnabled && (root.isEditMode || root.objOpacity > 0.001)

        Item {
            id: shadowInnerContainer
            x: root.isAnyTransformAnimating ? (root.objPosX + root.objShadowOffsetX - root.contentW / 2) : Math.round(root.objPosX + root.objShadowOffsetX - root.contentW / 2)
            y: root.isAnyTransformAnimating ? (root.objPosY + root.objShadowOffsetY - root.contentH / 2) : Math.round(root.objPosY + root.objShadowOffsetY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            opacity: root.objOpacity
            transformOrigin: Item.Center
            smooth: true
            antialiasing: true

            transform: PerspectiveTransform {
                originX: shadowInnerContainer.width * root.objPivotX
                originY: shadowInnerContainer.height * root.objPivotY
                perspX: root.objPerspX
                perspY: root.objPerspY
                focalDistance: root.objPerspDist
            }

            // Sombra para Rectángulo (Radio Unificado)
            Rectangle {
                anchors.fill: parent
                visible: root.shapeType === "rectangle" && !root.radiusIndependent
                color: root.objShadowColor
                radius: root.radiusUniform
                antialiasing: true
                smooth: true

                layer.enabled: root.objShadowBlur > 0.0 && visible
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
            }

            // Sombra para Rectángulo (Radio Independiente)
            Shape {
                id: shadowRectIndepShape
                anchors.fill: parent
                visible: root.shapeType === "rectangle" && root.radiusIndependent
                layer.enabled: root.objShadowBlur > 0.0 && visible
                layer.smooth: true
                smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    startX: root.radiusTopLeft; startY: 0
                    PathLine { x: shadowInnerContainer.width - root.radiusTopRight; y: 0 }
                    PathArc {
                        x: shadowInnerContainer.width; y: root.radiusTopRight
                        radiusX: root.radiusTopRight; radiusY: root.radiusTopRight
                    }
                    PathLine { x: shadowInnerContainer.width; y: shadowInnerContainer.height - root.radiusBottomRight }
                    PathArc {
                        x: shadowInnerContainer.width - root.radiusBottomRight; y: shadowInnerContainer.height
                        radiusX: root.radiusBottomRight; radiusY: root.radiusBottomRight
                    }
                    PathLine { x: root.radiusBottomLeft; y: shadowInnerContainer.height }
                    PathArc {
                        x: 0; y: shadowInnerContainer.height - root.radiusBottomLeft
                        radiusX: root.radiusBottomLeft; radiusY: root.radiusBottomLeft
                    }
                    PathLine { x: 0; y: root.radiusTopLeft }
                    PathArc {
                        x: root.radiusTopLeft; y: 0
                        radiusX: root.radiusTopLeft; radiusY: root.radiusTopLeft
                    }
                }
            }

            // Sombra para Círculo / Elipse / Arco
            Shape {
                id: shadowCircleShape
                anchors.fill: parent
                visible: root.shapeType === "circle"
                layer.enabled: root.objShadowBlur > 0.0 && visible
                layer.smooth: true
                smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: ShapeGeometryUtils.getCircleArcSvg(shadowCircleShape.width, shadowCircleShape.height, root.circleStart, root.circleSweep, root.circleRatio, 0)
                    }
                }
            }

            // Sombra para Polígono / Triángulo
            Shape {
                id: shadowTriShape
                anchors.fill: parent
                visible: root.shapeType === "triangle" || root.shapeType === "polygon"
                layer.enabled: root.objShadowBlur > 0.0 && visible
                layer.smooth: true
                smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: ShapeGeometryUtils.getPolygonSvg(shadowTriShape.width, shadowTriShape.height, root.polygonSides, root.polygonRadius, 0)
                    }
                }
            }

            // Sombra para Estrella
            Shape {
                id: shadowStarShape
                anchors.fill: parent
                visible: root.shapeType === "star"
                layer.enabled: root.objShadowBlur > 0.0 && visible
                layer.smooth: true
                smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: ShapeGeometryUtils.getStarSvg(shadowStarShape.width, shadowStarShape.height, root.starPoints, root.starRatio, root.starRadius, 0)
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 1.5. CAPA DE DESENFOQUE FROSTED GLASS (Carga Diferida GPU)
    // ─────────────────────────────────────────────────────────────────────────
    Loader {
        id: frostedGlassLoader
        anchors.fill: parent
        active: !root.isMask && root.objBlurEnabled && HyprlandConfig.blurEnabled && !LockEnv.gamemodeActive && (root.wallpaperPath !== "" || root.wallpaperItem !== null)
        sourceComponent: Item {
            anchors.fill: parent

            Item {
                id: wallpaperSourceItem
                anchors.fill: parent
                width: root.screenWidth
                height: root.screenHeight
                visible: false
                layer.enabled: true
                layer.smooth: true
                clip: true

                Image {
                    source: root.wallpaperPath !== "" ? root.wallpaperPath : (root.wallpaperItem ? root.wallpaperItem.source : "")
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    x: root.wallpaperItem ? root.wallpaperItem.x : 0
                    y: root.wallpaperItem ? root.wallpaperItem.y : 0
                    width: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
                    height: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight
                    sourceSize: root.wallpaperItem ? root.wallpaperItem.sourceSize : Qt.size(Math.ceil(root.screenWidth * 1.15), Math.ceil(root.screenHeight * 1.15))
                }
            }

            MultiEffect {
                id: blurredWallpaper
                anchors.fill: parent
                width: root.screenWidth
                height: root.screenHeight
                visible: false
                source: wallpaperSourceItem
                blurEnabled: true
                blur: root.objBlurAmount
                blurMax: root.objBlurMax
            }

            Item {
                id: shapeStencilMask
                anchors.fill: parent
                width: root.screenWidth
                height: root.screenHeight
                visible: false
                layer.enabled: true
                layer.smooth: true

                Item {
                    id: stencilInnerContainer
                    x: root.isAnyTransformAnimating ? (root.objPosX - root.contentW / 2) : Math.round(root.objPosX - root.contentW / 2)
                    y: root.isAnyTransformAnimating ? (root.objPosY - root.contentH / 2) : Math.round(root.objPosY - root.contentH / 2)
                    width: root.contentW
                    height: root.contentH
                    rotation: root.objRotation
                    transformOrigin: Item.Center

                    transform: PerspectiveTransform {
                        originX: stencilInnerContainer.width * root.objPivotX
                        originY: stencilInnerContainer.height * root.objPivotY
                        perspX: root.objPerspX
                        perspY: root.objPerspY
                        focalDistance: root.objPerspDist
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: root.shapeType === "rectangle" && !root.radiusIndependent
                        color: "#ffffff"
                        radius: root.radiusUniform
                    }

                    Shape {
                        id: stencilRectIndepShape
                        anchors.fill: parent
                        visible: root.shapeType === "rectangle" && root.radiusIndependent
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true
                        smooth: true
                        ShapePath {
                            fillColor: "#ffffff"
                            strokeColor: "transparent"
                            strokeWidth: 0
                            startX: root.radiusTopLeft; startY: 0
                            PathLine { x: stencilInnerContainer.width - root.radiusTopRight; y: 0 }
                            PathArc {
                                x: stencilInnerContainer.width; y: root.radiusTopRight
                                radiusX: root.radiusTopRight; radiusY: root.radiusTopRight
                            }
                            PathLine { x: stencilInnerContainer.width; y: stencilInnerContainer.height - root.radiusBottomRight }
                            PathArc {
                                x: stencilInnerContainer.width - root.radiusBottomRight; y: stencilInnerContainer.height
                                radiusX: root.radiusBottomRight; radiusY: root.radiusBottomRight
                            }
                            PathLine { x: root.radiusBottomLeft; y: stencilInnerContainer.height }
                            PathArc {
                                x: 0; y: stencilInnerContainer.height - root.radiusBottomLeft
                                radiusX: root.radiusBottomLeft; radiusY: root.radiusBottomLeft
                            }
                            PathLine { x: 0; y: root.radiusTopLeft }
                            PathArc {
                                x: root.radiusTopLeft; y: 0
                                radiusX: root.radiusTopLeft; radiusY: root.radiusTopLeft
                            }
                        }
                    }

                    Shape {
                        id: maskCircleShape
                        anchors.fill: parent
                        visible: root.shapeType === "circle"
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true
                        smooth: true
                        ShapePath {
                            fillColor: "#ffffff"
                            strokeColor: "transparent"
                            strokeWidth: 0
                            PathSvg {
                                path: ShapeGeometryUtils.getCircleArcSvg(maskCircleShape.width, maskCircleShape.height, root.circleStart, root.circleSweep, root.circleRatio, 0)
                            }
                        }
                    }

                    Shape {
                        id: maskTriShape
                        anchors.fill: parent
                        visible: root.shapeType === "triangle" || root.shapeType === "polygon"
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true
                        smooth: true
                        ShapePath {
                            fillColor: "#ffffff"
                            strokeColor: "transparent"
                            strokeWidth: 0
                            PathSvg {
                                path: ShapeGeometryUtils.getPolygonSvg(maskTriShape.width, maskTriShape.height, root.polygonSides, root.polygonRadius, 0)
                            }
                        }
                    }

                    Shape {
                        id: maskStarShape
                        anchors.fill: parent
                        visible: root.shapeType === "star"
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true
                        smooth: true
                        ShapePath {
                            fillColor: "#ffffff"
                            strokeColor: "transparent"
                            strokeWidth: 0
                            PathSvg {
                                path: ShapeGeometryUtils.getStarSvg(maskStarShape.width, maskStarShape.height, root.starPoints, root.starRatio, root.starRadius, 0)
                            }
                        }
                    }
                }
            }

            MultiEffect {
                anchors.fill: parent
                width: root.screenWidth
                height: root.screenHeight
                source: blurredWallpaper
                maskSource: shapeStencilMask
                maskEnabled: true
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 1.6. CAPA DE VIDRIO LÍQUIDO (Liquid Glass Shader)
    // ─────────────────────────────────────────────────────────────────────────
    Loader {
        id: liquidGlassLoader
        anchors.fill: parent
        active: !root.isMask && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
        sourceComponent: Item {
            anchors.fill: parent

            LockLiquidGlass {
                x: root.isAnyTransformAnimating ? (root.objPosX - root.contentW / 2) : Math.round(root.objPosX - root.contentW / 2)
                y: root.isAnyTransformAnimating ? (root.objPosY - root.contentH / 2) : Math.round(root.objPosY - root.contentH / 2)
                width: root.contentW
                height: root.contentH
                rotation: root.objRotation
                transformOrigin: Item.Center

                shapeMode: root.shapeType === "circle" ? 2.0 : (root.shapeType === "star" ? 4.0 : ((root.shapeType === "polygon" || root.shapeType === "triangle") ? 3.0 : 0.0))
                shapeParams: {
                    if (root.shapeType === "circle") {
                        return Qt.vector4d(root.circleStart, root.circleSweep, root.circleRatio, 0.0)
                    }
                    if (root.shapeType === "star") {
                        return Qt.vector4d(root.starPoints, root.starRatio, root.starRadius, 0.0)
                    }
                    if (root.shapeType === "polygon" || root.shapeType === "triangle") {
                        return Qt.vector4d(root.polygonSides, root.polygonRadius, 0.0, 0.0)
                    }
                    return Qt.vector4d(0.0, 0.0, 0.0, 0.0)
                }
                maskSource: null
                sharedSource: root.sharedWallpaperGlassSource
                wallpaperItem: root.wallpaperItem
                centerPos: Qt.point(root.objPosX, root.objPosY)
                screenSize: Qt.size(root.screenWidth, root.screenHeight)

                radiusTopLeft: root.radiusIndependent ? root.radiusTopLeft : root.radiusUniform
                radiusTopRight: root.radiusIndependent ? root.radiusTopRight : root.radiusUniform
                radiusBottomRight: root.radiusIndependent ? root.radiusBottomRight : root.radiusUniform
                radiusBottomLeft: root.radiusIndependent ? root.radiusBottomLeft : root.radiusUniform

                bezel: root.objLiquidBezel
                thickness: root.objLiquidThickness
                ior: root.objLiquidIor
                dispersion: root.objLiquidDispersion
                frost: root.objLiquidFrost
                saturation: root.objLiquidSaturation
                rim: root.objLiquidRim
                lightAngle: root.objLiquidLightAngle
                tintColor: root.objFillColor
                tintGradient: root.effectiveGlassTintGradient
                tintAmount: root.objLiquidTintAmount
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. FORMA GEOMÉTRICA PRINCIPAL
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        opacity: root.objOpacity
        visible: root.visible && (root.isEditMode || root.objOpacity > 0.001)

        Item {
            id: shapeContainer
            x: root.isAnyTransformAnimating ? (root.objPosX - root.contentW / 2) : Math.round(root.objPosX - root.contentW / 2)
            y: root.isAnyTransformAnimating ? (root.objPosY - root.contentH / 2) : Math.round(root.objPosY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            transformOrigin: Item.Center
            smooth: true
            antialiasing: true

            transform: PerspectiveTransform {
                originX: shapeContainer.width * root.objPivotX
                originY: shapeContainer.height * root.objPivotY
                perspX: root.objPerspX
                perspY: root.objPerspY
                focalDistance: root.objPerspDist
            }

            // ── A. RECTÁNGULO CON RADIO UNIFICADO O POR ESQUINA ──
            Item {
                id: rectGroup
                anchors.fill: parent
                visible: root.shapeType === "rectangle"
                readonly property real hsw: (root.objStrokeEnabled && root.objStrokeWidth > 0) ? (root.objStrokeWidth * 0.5 + 0.5) : (root.hasFillGradient ? 0.5 : 0.0)
                readonly property real maxR: Math.max(0.0, Math.min(shapeContainer.width, shapeContainer.height) * 0.5 - hsw)
                readonly property real rtl: Math.min(maxR, Math.max(0.0, root.radiusTopLeft - hsw))
                readonly property real rtr: Math.min(maxR, Math.max(0.0, root.radiusTopRight - hsw))
                readonly property real rbr: Math.min(maxR, Math.max(0.0, root.radiusBottomRight - hsw))
                readonly property real rbl: Math.min(maxR, Math.max(0.0, root.radiusBottomLeft - hsw))

                // Relleno (Radio Unificado)
                Rectangle {
                    anchors.fill: parent
                    visible: !root.radiusIndependent && !root.isMaskTransparentFill
                    color: root.hasFillGradient ? "#ffffff" : (root.isMaskTransparentFill ? "transparent" : root.effectiveFillColor)
                    opacity: (root.hasFillGradient && root.objBlurEnabled) ? root.objGlassTintOpacity : 1.0
                    radius: root.radiusUniform
                    antialiasing: true
                    smooth: true
                    border.color: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.effectiveStrokeColor : "transparent"
                    border.width: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.objStrokeWidth : 0
                    layer.enabled: root.hasFillGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasFillGradient && root.visible) ? fillGradEffectComp : null
                }

                // Relleno (Radio Independiente)
                Shape {
                    anchors.fill: parent
                    visible: root.radiusIndependent && !root.isMaskTransparentFill
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true
                    asynchronous: false
                    opacity: (root.hasFillGradient && root.objBlurEnabled) ? root.objGlassTintOpacity : 1.0
                    layer.enabled: root.hasFillGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasFillGradient && root.visible) ? fillGradEffectComp : null

                    ShapePath {
                        fillColor: root.hasFillGradient ? "#ffffff" : (root.isMaskTransparentFill ? "transparent" : root.effectiveFillColor)
                        strokeColor: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.effectiveStrokeColor : "transparent"
                        strokeWidth: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.objStrokeWidth : 0

                        startX: rectGroup.hsw + rectGroup.rtl; startY: rectGroup.hsw
                        PathLine { x: shapeContainer.width - rectGroup.hsw - rectGroup.rtr; y: rectGroup.hsw }
                        PathArc {
                            x: shapeContainer.width - rectGroup.hsw; y: rectGroup.hsw + rectGroup.rtr
                            radiusX: rectGroup.rtr; radiusY: rectGroup.rtr
                        }
                        PathLine { x: shapeContainer.width - rectGroup.hsw; y: shapeContainer.height - rectGroup.hsw - rectGroup.rbr }
                        PathArc {
                            x: shapeContainer.width - rectGroup.hsw - rectGroup.rbr; y: shapeContainer.height - rectGroup.hsw
                            radiusX: rectGroup.rbr; radiusY: rectGroup.rbr
                        }
                        PathLine { x: rectGroup.hsw + rectGroup.rbl; y: shapeContainer.height - rectGroup.hsw }
                        PathArc {
                            x: rectGroup.hsw; y: shapeContainer.height - rectGroup.hsw - rectGroup.rbl
                            radiusX: rectGroup.rbl; radiusY: rectGroup.rbl
                        }
                        PathLine { x: rectGroup.hsw; y: rectGroup.hsw + rectGroup.rtl }
                        PathArc {
                            x: rectGroup.hsw + rectGroup.rtl; y: rectGroup.hsw
                            radiusX: rectGroup.rtl; radiusY: rectGroup.rtl
                        }
                    }
                }

                // Contorno independiente cuando hay degradado en relleno o en borde (Rectángulo Unificado)
                Rectangle {
                    anchors.fill: parent
                    visible: !root.radiusIndependent && !root.isMask && root.objStrokeEnabled && (root.hasStrokeGradient || root.hasFillGradient)
                    color: "transparent"
                    radius: root.radiusUniform
                    antialiasing: true
                    smooth: true
                    border.color: root.hasStrokeGradient ? "#ffffff" : root.effectiveStrokeColor
                    border.width: root.objStrokeWidth
                    layer.enabled: root.hasStrokeGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
                }

                // Contorno independiente (Rectángulo Independiente)
                Shape {
                    anchors.fill: parent
                    visible: root.radiusIndependent && !root.isMask && root.objStrokeEnabled && (root.hasStrokeGradient || root.hasFillGradient)
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true
                    layer.enabled: root.hasStrokeGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: root.hasStrokeGradient ? "#ffffff" : root.effectiveStrokeColor
                        strokeWidth: root.objStrokeWidth
                        startX: rectGroup.hsw + rectGroup.rtl; startY: rectGroup.hsw
                        PathLine { x: shapeContainer.width - rectGroup.hsw - rectGroup.rtr; y: rectGroup.hsw }
                        PathArc { x: shapeContainer.width - rectGroup.hsw; y: rectGroup.hsw + rectGroup.rtr; radiusX: rectGroup.rtr; radiusY: rectGroup.rtr }
                        PathLine { x: shapeContainer.width - rectGroup.hsw; y: shapeContainer.height - rectGroup.hsw - rectGroup.rbr }
                        PathArc { x: shapeContainer.width - rectGroup.hsw - rectGroup.rbr; y: shapeContainer.height - rectGroup.hsw; radiusX: rectGroup.rbr; radiusY: rectGroup.rbr }
                        PathLine { x: rectGroup.hsw + rectGroup.rbl; y: shapeContainer.height - rectGroup.hsw }
                        PathArc { x: rectGroup.hsw; y: shapeContainer.height - rectGroup.hsw - rectGroup.rbl; radiusX: rectGroup.rbl; radiusY: rectGroup.rbl }
                        PathLine { x: rectGroup.hsw; y: rectGroup.hsw + rectGroup.rtl }
                        PathArc { x: rectGroup.hsw + rectGroup.rtl; y: rectGroup.hsw; radiusX: rectGroup.rtl; radiusY: rectGroup.rtl }
                    }
                }
            }

            // ── B. CÍRCULO / ELIPSE / ARCO VECTORIAL ──
            Item {
                id: circleGroup
                anchors.fill: parent
                visible: root.shapeType === "circle"
                readonly property real sw: (root.objStrokeEnabled && root.objStrokeWidth > 0) ? (root.objStrokeWidth + 1.0) : (root.hasFillGradient ? 1.0 : 0.0)

                Shape {
                    id: mainCircleShape
                    anchors.fill: parent
                    visible: !root.isMaskTransparentFill
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true
                    opacity: (root.hasFillGradient && root.objBlurEnabled) ? root.objGlassTintOpacity : 1.0
                    layer.enabled: root.hasFillGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasFillGradient && root.visible) ? fillGradEffectComp : null
                    ShapePath {
                        fillColor: root.hasFillGradient ? "#ffffff" : (root.isMaskTransparentFill ? "transparent" : root.effectiveFillColor)
                        strokeColor: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.effectiveStrokeColor : "transparent"
                        strokeWidth: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.objStrokeWidth : 0
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg {
                            path: ShapeGeometryUtils.getCircleArcSvg(mainCircleShape.width, mainCircleShape.height, root.circleStart, root.circleSweep, root.circleRatio, circleGroup.sw)
                        }
                    }
                }

                Shape {
                    id: strokeCircleShape
                    anchors.fill: parent
                    visible: !root.isMask && root.objStrokeEnabled && (root.hasStrokeGradient || root.hasFillGradient)
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true
                    layer.enabled: root.hasStrokeGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: root.hasStrokeGradient ? "#ffffff" : root.effectiveStrokeColor
                        strokeWidth: root.objStrokeWidth
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg {
                            path: ShapeGeometryUtils.getCircleArcSvg(strokeCircleShape.width, strokeCircleShape.height, root.circleStart, root.circleSweep, root.circleRatio, circleGroup.sw)
                        }
                    }
                }
            }

            // ── C. POLÍGONO / TRIÁNGULO VECTORIAL ──
            Item {
                id: triGroup
                anchors.fill: parent
                visible: root.shapeType === "triangle" || root.shapeType === "polygon"
                readonly property real sw: (root.objStrokeEnabled && root.objStrokeWidth > 0) ? (root.objStrokeWidth + 1.0) : (root.hasFillGradient ? 1.0 : 0.0)

                Shape {
                    id: mainTriShape
                    anchors.fill: parent
                    visible: !root.isMaskTransparentFill
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true
                    opacity: (root.hasFillGradient && root.objBlurEnabled) ? root.objGlassTintOpacity : 1.0
                    layer.enabled: root.hasFillGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasFillGradient && root.visible) ? fillGradEffectComp : null
                    ShapePath {
                        fillColor: root.hasFillGradient ? "#ffffff" : (root.isMaskTransparentFill ? "transparent" : root.effectiveFillColor)
                        strokeColor: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.effectiveStrokeColor : "transparent"
                        strokeWidth: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.objStrokeWidth : 0
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap
                        PathSvg {
                            path: ShapeGeometryUtils.getPolygonSvg(mainTriShape.width, mainTriShape.height, root.polygonSides, root.polygonRadius, triGroup.sw)
                        }
                    }
                }

                Shape {
                    id: strokeTriShape
                    anchors.fill: parent
                    visible: !root.isMask && root.objStrokeEnabled && (root.hasStrokeGradient || root.hasFillGradient)
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true
                    layer.enabled: root.hasStrokeGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: root.hasStrokeGradient ? "#ffffff" : root.effectiveStrokeColor
                        strokeWidth: root.objStrokeWidth
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap
                        PathSvg {
                            path: ShapeGeometryUtils.getPolygonSvg(strokeTriShape.width, strokeTriShape.height, root.polygonSides, root.polygonRadius, triGroup.sw)
                        }
                    }
                }
            }

            // ── D. ESTRELLA VECTORIAL ──
            Item {
                id: starGroup
                anchors.fill: parent
                visible: root.shapeType === "star"
                readonly property real sw: (root.objStrokeEnabled && root.objStrokeWidth > 0) ? (root.objStrokeWidth + 1.0) : (root.hasFillGradient ? 1.0 : 0.0)

                Shape {
                    id: mainStarShape
                    anchors.fill: parent
                    visible: !root.isMaskTransparentFill
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true
                    opacity: (root.hasFillGradient && root.objBlurEnabled) ? root.objGlassTintOpacity : 1.0
                    layer.enabled: root.hasFillGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasFillGradient && root.visible) ? fillGradEffectComp : null
                    ShapePath {
                        fillColor: root.hasFillGradient ? "#ffffff" : (root.isMaskTransparentFill ? "transparent" : root.effectiveFillColor)
                        strokeColor: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.effectiveStrokeColor : "transparent"
                        strokeWidth: (!root.hasStrokeGradient && !root.hasFillGradient && root.objStrokeEnabled) ? root.objStrokeWidth : 0
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap
                        PathSvg {
                            path: ShapeGeometryUtils.getStarSvg(mainStarShape.width, mainStarShape.height, root.starPoints, root.starRatio, root.starRadius, starGroup.sw)
                        }
                    }
                }

                Shape {
                    id: strokeStarShape
                    anchors.fill: parent
                    visible: !root.isMask && root.objStrokeEnabled && (root.hasStrokeGradient || root.hasFillGradient)
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true
                    layer.enabled: root.hasStrokeGradient && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: root.hasStrokeGradient ? "#ffffff" : root.effectiveStrokeColor
                        strokeWidth: root.objStrokeWidth
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap
                        PathSvg {
                            path: ShapeGeometryUtils.getStarSvg(strokeStarShape.width, strokeStarShape.height, root.starPoints, root.starRatio, root.starRadius, starGroup.sw)
                        }
                    }
                }
            }

            // Indicador sutil de contorno para máscaras en Modo Edición cuando no están seleccionadas (sin relleno para no desteñir capas inferiores)
            Rectangle {
                anchors.fill: parent
                visible: root.isMask && root.isEditMode && !root.isSelected && root.stateRef && root.stateRef.hudVisible
                color: "transparent"
                border.width: 1
                border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.40)
                radius: root.shapeType === "rectangle" ? (!root.radiusIndependent ? root.radiusUniform : 0) : (root.isCircle ? width / 2 : 0)
            }
        }
    }

    Component {
        id: fillGradEffectComp
        LockGradientEffect {
            gradientData: root.effectiveFillGradient
        }
    }

    Component {
        id: strokeGradEffectComp
        LockGradientEffect {
            gradientData: root.effectiveStrokeGradient
        }
    }

}

