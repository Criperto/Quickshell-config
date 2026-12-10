// MicroShapeRenderer — Renderizador vectorial de alta fidelidad geométrica (1:1 con EditableShape)
// para glifos en el campo de contraseña, con soporte para máscaras de recorte/cutout,
// gradientes, sombras y perspectiva 3D.
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import CripertoShell 1.0
import ".."
import "../LockExprAccess.js" as LockExprAccess

Item {
    id: root

    /** Datos del objeto forma provenientes de EditorState.objects */
    property var shapeData: null

    /** Referencia al EditorState / LockscreenState para consultar máscaras e interactividad en vivo */
    property var stateRef: null

    /** Scope de variables de estado heredado del grupo de glifos o del password_input */
    property string scopeId: "@"
    readonly property string objId: shapeData && shapeData.id ? shapeData.id : ""

    /** Ancho y alto disponibles del slot del glifo (en píxeles) */
    property real glyphWidth: 16
    property real glyphHeight: 16

    /** Color de reserva si la forma no define un color semántico o personalizado */
    property color fallbackColor: "#ffffff"

    implicitWidth: glyphWidth
    implicitHeight: glyphHeight

    readonly property bool isShapeSelected: Boolean(stateRef && stateRef.selectedObjectId && shapeData && stateRef.selectedObjectId === shapeData.id)

    function getExpr(prop) {
        return LockExprAccess.getExpr(prop, shapeData, stateRef, isShapeSelected)
    }

    // 1. Alpha de relleno y colores (paridad 1:1 con EditableShape)
    readonly property string exprFillAlpha: root.getExpr("fillAlpha")
    readonly property real baseFillAlpha: isShapeSelected ? stateRef.fillAlpha : (shapeData && shapeData.fillAlpha !== undefined ? shapeData.fillAlpha : 1.0)
    LockPropertyDriver {
        id: driverFillAlpha
        propName: "fillAlpha"
        baseValue: root.baseFillAlpha
        expression: root.exprFillAlpha
        scopeId: root.scopeId
        objId: root.objId
    }
    readonly property real effFillAlpha: {
        var fa = exprFillAlpha !== "" ? driverFillAlpha.value : baseFillAlpha
        return fa > 1.0 ? Math.max(0.0, Math.min(1.0, fa / 100.0)) : Math.max(0.0, Math.min(1.0, fa))
    }

    readonly property color baseFillColor: {
        var isCustom = isShapeSelected ? stateRef.isCustomColor : (shapeData ? shapeData.isCustomColor : false)
        var hex = isShapeSelected ? stateRef.customHex : (shapeData ? shapeData.customHex : "")
        var hue = isShapeSelected ? stateRef.customHue : (shapeData ? shapeData.customHue : undefined)
        var sat = isShapeSelected ? stateRef.customSat : (shapeData ? shapeData.customSat : undefined)
        var val = isShapeSelected ? stateRef.customVal : (shapeData ? shapeData.customVal : undefined)
        var choice = isShapeSelected ? stateRef.textColorChoice : (shapeData ? shapeData.textColorChoice : "")
        var alpha = root.effFillAlpha

        if (isCustom) {
            if (hue !== undefined && sat !== undefined && val !== undefined && !isNaN(hue) && !isNaN(sat) && !isNaN(val)) {
                return Qt.hsva(hue, sat, val, alpha)
            }
            var hexCol = ColorUtils.resolveCustomColor(hex, undefined, undefined, undefined)
            return Qt.rgba(hexCol.r, hexCol.g, hexCol.b, hexCol.a * alpha)
        }
        var baseCol = (choice && choice !== "") ? ColorUtils.resolveColor(choice) : fallbackColor
        return alpha < 0.999 ? Qt.rgba(baseCol.r, baseCol.g, baseCol.b, baseCol.a * alpha) : baseCol
    }

    readonly property bool strokeEnabled: isShapeSelected ? stateRef.strokeEnabled : (shapeData ? (shapeData.strokeEnabled ?? false) : false)
    readonly property string exprStrokeWidth: root.getExpr("strokeWidth")
    readonly property real baseStrokeWidth: isShapeSelected ? stateRef.strokeWidth : (shapeData ? (shapeData.strokeWidth ?? 1.5) : 0)
    LockPropertyDriver {
        id: driverStrokeWidth
        propName: "strokeWidth"
        baseValue: root.baseStrokeWidth
        expression: root.exprStrokeWidth
        scopeId: root.scopeId
        objId: root.objId
    }
    readonly property real effStrokeWidth: Math.max(0.0, exprStrokeWidth !== "" ? driverStrokeWidth.value : baseStrokeWidth)

    readonly property color baseStrokeColor: {
        var isCustom = isShapeSelected ? stateRef.isCustomStrokeColor : (shapeData ? shapeData.isCustomStrokeColor : false)
        if (isCustom) {
            var hex = isShapeSelected ? stateRef.customStrokeHex : (shapeData ? shapeData.customStrokeHex : "")
            var hue = isShapeSelected ? stateRef.customStrokeHue : (shapeData ? shapeData.customStrokeHue : undefined)
            var sat = isShapeSelected ? stateRef.customStrokeSat : (shapeData ? shapeData.customStrokeSat : undefined)
            var val = isShapeSelected ? stateRef.customStrokeVal : (shapeData ? shapeData.customStrokeVal : undefined)
            if (hue !== undefined && sat !== undefined && val !== undefined && !isNaN(hue) && !isNaN(sat) && !isNaN(val)) {
                return Qt.hsva(hue, sat, val, 1.0)
            }
            return ColorUtils.resolveCustomColor(hex, undefined, undefined, undefined)
        }
        var choice = isShapeSelected ? stateRef.strokeColorChoice : (shapeData ? shapeData.strokeColorChoice : "accent")
        return ColorUtils.resolveColor(choice ?? "accent")
    }

    readonly property string exprFillColor: root.getExpr("fillColor")
    readonly property string exprStrokeColor: root.getExpr("strokeColor")

    LockColorPropertyDriver {
        id: driverFillColor
        propName: "fillColor"
        baseColor: root.baseFillColor
        expression: root.exprFillColor
        scopeId: root.scopeId
        objId: root.objId
    }

    LockColorPropertyDriver {
        id: driverStrokeColor
        propName: "strokeColor"
        baseColor: root.baseStrokeColor
        expression: root.exprStrokeColor
        scopeId: root.scopeId
        objId: root.objId
    }

    readonly property color effFillColor: exprFillColor !== "" ? driverFillColor.value : baseFillColor
    readonly property color effStrokeColor: exprStrokeColor !== "" ? driverStrokeColor.value : baseStrokeColor

    readonly property var effectiveFillGradient: isShapeSelected ? stateRef.gradient : (shapeData ? (shapeData.gradient || null) : null)
    readonly property bool hasFillGradient: Boolean(root.effectiveFillGradient && root.effectiveFillGradient.enabled)
    readonly property var effectiveStrokeGradient: isShapeSelected ? stateRef.strokeGradient : (shapeData ? (shapeData.strokeGradient || null) : null)
    readonly property bool hasStrokeGradient: Boolean(root.strokeEnabled && root.effectiveStrokeGradient && root.effectiveStrokeGradient.enabled)

    readonly property color fillColor: effFillColor
    readonly property color strokeColor: effStrokeColor

    // 2. Propiedades geométricas y drivers con scopeId/objId
    readonly property string shapeType: isShapeSelected ? stateRef.shapeType : (shapeData ? (shapeData.shapeType ?? "rectangle") : "rectangle")
    readonly property bool radiusIndependent: !!(isShapeSelected ? stateRef.radiusIndependent : (shapeData && shapeData.radiusIndependent))

    readonly property string exprRotation: root.getExpr("rotation")
    readonly property string exprOpacity: root.getExpr("elementOpacity")
    readonly property string exprUniformScale: root.getExpr("uniformScale")
    readonly property string exprScaleX: root.getExpr("scaleX")
    readonly property string exprScaleY: root.getExpr("scaleY")
    readonly property string exprRadiusUniform: root.getExpr("radiusUniform")
    readonly property string exprCircleSweep: root.getExpr("circleSweep")
    readonly property string exprCircleStart: root.getExpr("circleStart")
    readonly property string exprCircleRatio: root.getExpr("circleRatio")
    readonly property string exprPolygonSides: root.getExpr("polygonSides")
    readonly property string exprPolygonRadius: root.getExpr("polygonRadius")
    readonly property string exprStarPoints: root.getExpr("starPoints")
    readonly property string exprStarRatio: root.getExpr("starRatio")
    readonly property string exprStarRadius: root.getExpr("starRadius")
    readonly property string exprRadiusTopLeft: root.getExpr("radiusTopLeft")
    readonly property string exprRadiusTopRight: root.getExpr("radiusTopRight")
    readonly property string exprRadiusBottomRight: root.getExpr("radiusBottomRight")
    readonly property string exprRadiusBottomLeft: root.getExpr("radiusBottomLeft")
    readonly property string exprPerspX: root.getExpr("perspectiveX")
    readonly property string exprPerspY: root.getExpr("perspectiveY")

    readonly property real baseRotation: isShapeSelected ? stateRef.rotation : (shapeData ? (shapeData.rotation ?? 0.0) : 0.0)
    readonly property real baseOpacity: isShapeSelected ? stateRef.elementOpacity : (shapeData ? (shapeData.elementOpacity ?? 1.0) : 1.0)
    readonly property real baseUniformScale: isShapeSelected ? stateRef.uniformScale : (shapeData ? (shapeData.uniformScale ?? 1.0) : 1.0)
    readonly property real baseScaleX: isShapeSelected ? stateRef.scaleX : (shapeData ? (shapeData.scaleX ?? 1.0) : 1.0)
    readonly property real baseScaleY: isShapeSelected ? stateRef.scaleY : (shapeData ? (shapeData.scaleY ?? 1.0) : 1.0)
    readonly property real baseRadiusUniform: (isShapeSelected ? stateRef.radiusUniform : (shapeData ? (shapeData.radiusUniform ?? 4.0) : 4.0)) ?? 4.0
    readonly property real baseCircleSweep: (isShapeSelected ? stateRef.circleSweep : (shapeData ? (shapeData.circleSweep ?? 360.0) : 360.0)) ?? 360.0
    readonly property real baseCircleStart: isShapeSelected ? stateRef.circleStart : (shapeData ? (shapeData.circleStart ?? 0.0) : 0.0)
    readonly property real baseCircleRatio: isShapeSelected ? stateRef.circleRatio : (shapeData ? (shapeData.circleRatio ?? 0.0) : 0.0)
    readonly property int basePolygonSides: (root.shapeType === "triangle") ? 3 : (isShapeSelected ? stateRef.polygonSides : (shapeData ? (shapeData.polygonSides ?? 3) : 3))
    readonly property real basePolygonRadius: isShapeSelected ? stateRef.polygonRadius : (shapeData ? (shapeData.polygonRadius ?? 0.0) : 0.0)
    readonly property int baseStarPoints: isShapeSelected ? stateRef.starPoints : (shapeData ? (shapeData.starPoints ?? 5) : 5)
    readonly property real baseStarRatio: isShapeSelected ? stateRef.starRatio : (shapeData ? (shapeData.starRatio ?? 0.382) : 0.382)
    readonly property real baseStarRadius: isShapeSelected ? stateRef.starRadius : (shapeData ? (shapeData.starRadius ?? 0.0) : 0.0)

    readonly property real baseRadiusTopLeft: isShapeSelected ? stateRef.radiusTopLeft : (shapeData ? (shapeData.radiusTopLeft ?? baseRadiusUniform) : baseRadiusUniform)
    readonly property real baseRadiusTopRight: isShapeSelected ? stateRef.radiusTopRight : (shapeData ? (shapeData.radiusTopRight ?? baseRadiusUniform) : baseRadiusUniform)
    readonly property real baseRadiusBottomRight: isShapeSelected ? stateRef.radiusBottomRight : (shapeData ? (shapeData.radiusBottomRight ?? baseRadiusUniform) : baseRadiusUniform)
    readonly property real baseRadiusBottomLeft: isShapeSelected ? stateRef.radiusBottomLeft : (shapeData ? (shapeData.radiusBottomLeft ?? baseRadiusUniform) : baseRadiusUniform)

    LockPropertyDriver { id: driverRotation; propName: "rotation"; baseValue: root.baseRotation; expression: root.exprRotation; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverOpacity; propName: "elementOpacity"; baseValue: root.baseOpacity; expression: root.exprOpacity; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverUniformScale; propName: "uniformScale"; baseValue: root.baseUniformScale; expression: root.exprUniformScale; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverScaleX; propName: "scaleX"; baseValue: root.baseScaleX; expression: root.exprScaleX; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverScaleY; propName: "scaleY"; baseValue: root.baseScaleY; expression: root.exprScaleY; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverRadiusUniform; propName: "radiusUniform"; baseValue: root.baseRadiusUniform; expression: root.exprRadiusUniform; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverCircleSweep; propName: "circleSweep"; baseValue: root.baseCircleSweep; expression: root.exprCircleSweep; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverCircleStart; propName: "circleStart"; baseValue: root.baseCircleStart; expression: root.exprCircleStart; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverCircleRatio; propName: "circleRatio"; baseValue: root.baseCircleRatio; expression: root.exprCircleRatio; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverPolygonSides; propName: "polygonSides"; baseValue: root.basePolygonSides; expression: root.exprPolygonSides; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverPolygonRadius; propName: "polygonRadius"; baseValue: root.basePolygonRadius; expression: root.exprPolygonRadius; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverStarPoints; propName: "starPoints"; baseValue: root.baseStarPoints; expression: root.exprStarPoints; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverStarRatio; propName: "starRatio"; baseValue: root.baseStarRatio; expression: root.exprStarRatio; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverStarRadius; propName: "starRadius"; baseValue: root.baseStarRadius; expression: root.exprStarRadius; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverRadiusTopLeft; propName: "radiusTopLeft"; baseValue: root.baseRadiusTopLeft; expression: root.exprRadiusTopLeft; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverRadiusTopRight; propName: "radiusTopRight"; baseValue: root.baseRadiusTopRight; expression: root.exprRadiusTopRight; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverRadiusBottomRight; propName: "radiusBottomRight"; baseValue: root.baseRadiusBottomRight; expression: root.exprRadiusBottomRight; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverRadiusBottomLeft; propName: "radiusBottomLeft"; baseValue: root.baseRadiusBottomLeft; expression: root.exprRadiusBottomLeft; scopeId: root.scopeId; objId: root.objId }

    readonly property real effRotation: exprRotation !== "" ? driverRotation.value : baseRotation
    readonly property real effOpacity: exprOpacity !== "" ? driverOpacity.value : baseOpacity
    readonly property real effUniformScale: Math.max(0.01, exprUniformScale !== "" ? driverUniformScale.value : baseUniformScale)
    readonly property real effScaleX: Math.max(0.01, exprScaleX !== "" ? driverScaleX.value : baseScaleX)
    readonly property real effScaleY: Math.max(0.01, exprScaleY !== "" ? driverScaleY.value : baseScaleY)
    readonly property real effRadiusUniform: Math.max(0.0, exprRadiusUniform !== "" ? driverRadiusUniform.value : baseRadiusUniform)
    readonly property real effCircleSweep: exprCircleSweep !== "" ? driverCircleSweep.value : baseCircleSweep
    readonly property real effCircleStart: exprCircleStart !== "" ? driverCircleStart.value : baseCircleStart
    readonly property real effCircleRatio: {
        var cr = exprCircleRatio !== "" ? driverCircleRatio.value : baseCircleRatio
        return cr > 1.0 ? Math.max(0.0, Math.min(0.99, cr / 100.0)) : Math.max(0.0, Math.min(0.99, cr))
    }
    readonly property int effPolygonSides: Math.max(3, Math.round(exprPolygonSides !== "" ? driverPolygonSides.value : basePolygonSides))
    readonly property real effPolygonRadius: Math.max(0.0, exprPolygonRadius !== "" ? driverPolygonRadius.value : basePolygonRadius)
    readonly property int effStarPoints: Math.max(3, Math.round(exprStarPoints !== "" ? driverStarPoints.value : baseStarPoints))
    readonly property real effStarRatio: {
        var sr = exprStarRatio !== "" ? driverStarRatio.value : baseStarRatio
        return sr > 1.0 ? Math.max(0.05, Math.min(0.95, sr / 100.0)) : Math.max(0.05, Math.min(0.95, sr))
    }
    readonly property real effStarRadius: Math.max(0.0, exprStarRadius !== "" ? driverStarRadius.value : baseStarRadius)
    readonly property real effRadiusTopLeft: Math.max(0.0, exprRadiusTopLeft !== "" ? driverRadiusTopLeft.value : baseRadiusTopLeft)
    readonly property real effRadiusTopRight: Math.max(0.0, exprRadiusTopRight !== "" ? driverRadiusTopRight.value : baseRadiusTopRight)
    readonly property real effRadiusBottomRight: Math.max(0.0, exprRadiusBottomRight !== "" ? driverRadiusBottomRight.value : baseRadiusBottomRight)
    readonly property real effRadiusBottomLeft: Math.max(0.0, exprRadiusBottomLeft !== "" ? driverRadiusBottomLeft.value : baseRadiusBottomLeft)

    // 3. Dimensiones reales y Bounding Box exacto (sin encoger formas radiales por exprRotation)
    readonly property real sBaseW: isShapeSelected ? stateRef.baseWidth : (shapeData ? (shapeData.baseWidth || 32) : 32)
    readonly property real sBaseH: isShapeSelected ? stateRef.baseHeight : (shapeData ? (shapeData.baseHeight || 32) : 32)
    readonly property real baseW: Math.max(1.0, sBaseW * effScaleX * effUniformScale)
    readonly property real baseH: Math.max(1.0, sBaseH * effScaleY * effUniformScale)

    readonly property bool isRadialShape: shapeType === "circle" || shapeType === "star" || shapeType === "triangle" || shapeType === "polygon"
    readonly property real rotRad: effRotation * (Math.PI / 180.0)
    readonly property real cosA: Math.abs(Math.cos(rotRad))
    readonly property real sinA: Math.abs(Math.sin(rotRad))

    // Para formas radiales inscritas en elipse (circle/star/polygon/triangle), su envolvente rotada
    // es sqrt((W*cos)^2 + (H*sin)^2), evitando la reducción artificial a W*sqrt(2) por tener exprRotation.
    readonly property real rotBBoxW: isRadialShape
        ? Math.max(1.0, Math.hypot(baseW * cosA, baseH * sinA))
        : Math.max(1.0, baseW * cosA + baseH * sinA)
    readonly property real rotBBoxH: isRadialShape
        ? Math.max(1.0, Math.hypot(baseW * sinA, baseH * cosA))
        : Math.max(1.0, baseW * sinA + baseH * cosA)

    readonly property real fitScale: Math.min(glyphWidth / rotBBoxW, glyphHeight / rotBBoxH)

    // Espacio vectorial proporcional al tamaño real del glifo (máx. 256px para preservar VRAM y CPU)
    readonly property real maxVectorDim: Math.min(256.0, Math.max(48.0, Math.ceil(Math.max(glyphWidth, glyphHeight) * 3.0)))
    readonly property real vectorScale: Math.min(1.0, maxVectorDim / Math.max(1.0, Math.max(baseW, baseH)))
    readonly property real vectorW: Math.max(2.0, baseW * vectorScale)
    readonly property real vectorH: Math.max(2.0, baseH * vectorScale)
    readonly property real displayScale: fitScale / vectorScale
    readonly property real vectorStrokeWidth: strokeEnabled ? Math.max(0.8 / Math.max(0.01, displayScale), effStrokeWidth * vectorScale) : 0

    // Desplazamiento fino de Centrado en el Glifo
    readonly property string exprGlyphOffsetY: root.getExpr("glyphOffsetY")
    readonly property string exprGlyphOffsetX: root.getExpr("glyphOffsetX")
    readonly property real baseOffsetY: isShapeSelected ? stateRef.glyphOffsetY : (shapeData ? (shapeData.glyphOffsetY ?? 0.0) : 0.0)
    readonly property real baseOffsetX: isShapeSelected ? stateRef.glyphOffsetX : (shapeData ? (shapeData.glyphOffsetX ?? 0.0) : 0.0)

    LockPropertyDriver { id: driverGlyphOffsetY; propName: "glyphOffsetY"; baseValue: root.baseOffsetY; expression: root.exprGlyphOffsetY; scopeId: root.scopeId; objId: root.objId }
    LockPropertyDriver { id: driverGlyphOffsetX; propName: "glyphOffsetX"; baseValue: root.baseOffsetX; expression: root.exprGlyphOffsetX; scopeId: root.scopeId; objId: root.objId }

    readonly property real rawOffsetY: exprGlyphOffsetY !== "" ? driverGlyphOffsetY.value : baseOffsetY
    readonly property real rawOffsetX: exprGlyphOffsetX !== "" ? driverGlyphOffsetX.value : baseOffsetX
    readonly property real effOffsetY: Number((rawOffsetY * (glyphHeight / 16.0)).toFixed(2))
    readonly property real effOffsetX: Number((rawOffsetX * (glyphWidth / 16.0)).toFixed(2))

    // Perspectiva y Sombra opcionales (paridad con EditableShape)
    readonly property real effPivotX: isShapeSelected ? (stateRef.pivotX ?? 0.5) : (shapeData ? (shapeData.pivotX ?? 0.5) : 0.5)
    readonly property real effPivotY: isShapeSelected ? (stateRef.pivotY ?? 0.5) : (shapeData ? (shapeData.pivotY ?? 0.5) : 0.5)
    readonly property real effPerspX: isShapeSelected ? (stateRef.perspectiveX ?? 0.0) : (shapeData ? (shapeData.perspectiveX ?? 0.0) : 0.0)
    readonly property real effPerspY: isShapeSelected ? (stateRef.perspectiveY ?? 0.0) : (shapeData ? (shapeData.perspectiveY ?? 0.0) : 0.0)
    readonly property real effPerspDist: isShapeSelected ? (stateRef.perspectiveDistance ?? 800.0) : (shapeData ? (shapeData.perspectiveDistance ?? 800.0) : 800.0)

    readonly property bool objShadowEnabled: !!(isShapeSelected ? stateRef.shadowEnabled : (shapeData && shapeData.shadowEnabled))
    readonly property real objShadowOffsetX: (isShapeSelected ? (stateRef.shadowOffsetX ?? 4.0) : (shapeData ? (shapeData.shadowOffsetX ?? 4.0) : 4.0)) * fitScale
    readonly property real objShadowOffsetY: (isShapeSelected ? (stateRef.shadowOffsetY ?? 6.0) : (shapeData ? (shapeData.shadowOffsetY ?? 6.0) : 6.0)) * fitScale
    readonly property real objShadowBlur: {
        var sb = isShapeSelected ? (stateRef.shadowBlur ?? 0.5) : (shapeData ? (shapeData.shadowBlur ?? 0.5) : 0.5)
        return sb > 1.0 ? Math.max(0.0, Math.min(1.0, sb / 100.0)) : Math.max(0.0, Math.min(1.0, sb))
    }
    readonly property color objShadowColor: {
        var a = isShapeSelected ? (stateRef.customShadowAlpha ?? 0.85) : (shapeData ? (shapeData.customShadowAlpha ?? 0.85) : 0.85)
        var isCust = isShapeSelected ? stateRef.isCustomShadowColor : (shapeData && shapeData.isCustomShadowColor)
        if (isCust) {
            var h = isShapeSelected ? (stateRef.customShadowHue ?? 0) : (shapeData ? (shapeData.customShadowHue ?? 0) : 0)
            var s = isShapeSelected ? (stateRef.customShadowSat ?? 0) : (shapeData ? (shapeData.customShadowSat ?? 0) : 0)
            var v = isShapeSelected ? (stateRef.customShadowVal ?? 0) : (shapeData ? (shapeData.customShadowVal ?? 0) : 0)
            return Qt.hsva(h, s, v, a)
        }
        var ch = isShapeSelected ? (stateRef.shadowColorChoice ?? "black") : (shapeData ? (shapeData.shadowColorChoice ?? "black") : "black")
        return ColorUtils.resolveColorWithAlpha(ch, a)
    }

    // 4. Resolución de Máscaras Activas para este Glifo
    readonly property var activeMasks: {
        if (!stateRef || !stateRef.objects || !shapeData) return []
        if (typeof stateRef.hasNonWallpaperMasks === "boolean" && !stateRef.hasNonWallpaperMasks) return []
        var objs = stateRef.objects
        var hasAnyMasks = false
        for (var k = 0; k < objs.length; k++) {
            var mo = objs[k]
            if (mo && mo.type !== "wallpaper_mask" && (mo.isMask === true || (stateRef.selectedObjectId === mo.id && stateRef.isMask))) {
                hasAnyMasks = true
                break
            }
        }
        if (!hasAnyMasks) return []

        var myId = shapeData.id
        var myGid = shapeData.groupId
        var list = []
        for (var i = 0; i < objs.length; i++) {
            var o = objs[i]
            if (!o || o.type === "wallpaper_mask") continue
            var isSel = stateRef.selectedObjectId === o.id
            var isMask = isSel ? Boolean(stateRef.isMask) : (o.isMask === true)
            var vis = isSel ? Boolean(stateRef.visible) : (o.visible !== false)
            if (isMask && vis) {
                var targets = isSel ? (stateRef.maskTargetIds || (stateRef.maskTargetId ? [stateRef.maskTargetId] : []))
                                    : (o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : []))
                if (targets && (targets.indexOf(myId) !== -1 || (myGid && targets.indexOf(myGid) !== -1))) {
                    list.push(o)
                }
            }
        }
        return list
    }

    readonly property bool isMaskActive: activeMasks.length > 0

    readonly property bool hasClippingMask: {
        for (var m = 0; m < activeMasks.length; m++) {
            var o = activeMasks[m]
            var isSel = stateRef && stateRef.selectedObjectId === o.id
            var mode = isSel ? stateRef.maskMode : (o.maskMode ?? "cutout")
            if (mode === "clipping") return true
        }
        return false
    }

    function getRelPos(maskObj) {
        if (!maskObj || !shapeData) return { x: 0, y: 0 }
        var isMSel = stateRef && stateRef.selectedObjectId === maskObj.id
        var isSSel = root.isShapeSelected

        var mGid = maskObj.groupId
        var sGid = shapeData.groupId
        if (sGid && mGid && sGid === mGid) {
            var mOffX = isMSel ? (stateRef.groupOffsetX ?? 0) : (maskObj.groupOffsetX ?? 0)
            var mOffY = isMSel ? (stateRef.groupOffsetY ?? 0) : (maskObj.groupOffsetY ?? 0)
            var sOffX = isSSel ? (stateRef.groupOffsetX ?? 0) : (shapeData.groupOffsetX ?? 0)
            var sOffY = isSSel ? (stateRef.groupOffsetY ?? 0) : (shapeData.groupOffsetY ?? 0)
            return { x: mOffX - sOffX, y: mOffY - sOffY }
        }
        var sW = stateRef ? (stateRef.screenWidth || 1920) : 1920
        var sH = stateRef ? (stateRef.screenHeight || 1080) : 1080
        var mx = isMSel ? stateRef.posX : ((maskObj.posX !== undefined) ? maskObj.posX : ((maskObj.posX_ratio ?? 0.5) * sW))
        var my = isMSel ? stateRef.posY : ((maskObj.posY !== undefined) ? maskObj.posY : ((maskObj.posY_ratio ?? 0.5) * sH))
        var sx = isSSel ? stateRef.posX : ((shapeData.posX !== undefined) ? shapeData.posX : ((shapeData.posX_ratio ?? 0.5) * sW))
        var sy = isSSel ? stateRef.posY : ((shapeData.posY !== undefined) ? shapeData.posY : ((shapeData.posY_ratio ?? 0.5) * sH))
        return { x: mx - sx, y: my - sy }
    }

    // Stencil de Máscaras Micro en el mismo espacio vectorial
    Component {
        id: microMaskStencilDelegate
        Item {
            id: stencilItem
            required property var modelData

            readonly property bool isMaskSelected: stateRef && stateRef.selectedObjectId === modelData.id
            readonly property var relPos: root.getRelPos(modelData)

            function getMaskExpr(prop) {
                return LockExprAccess.getExpr(prop, modelData, stateRef, isMaskSelected)
            }

            LockPropertyDriver { id: driverMaskRotation; propName: "rotation"; baseValue: stencilItem.isMaskSelected ? stateRef.rotation : (modelData.rotation ?? 0.0); expression: stencilItem.getMaskExpr("rotation"); scopeId: root.scopeId; objId: modelData.id || "" }
            LockPropertyDriver { id: driverMaskUniformScale; propName: "uniformScale"; baseValue: stencilItem.isMaskSelected ? stateRef.uniformScale : (modelData.uniformScale ?? 1.0); expression: stencilItem.getMaskExpr("uniformScale"); scopeId: root.scopeId; objId: modelData.id || "" }
            LockPropertyDriver { id: driverMaskScaleX; propName: "scaleX"; baseValue: stencilItem.isMaskSelected ? stateRef.scaleX : (modelData.scaleX ?? 1.0); expression: stencilItem.getMaskExpr("scaleX"); scopeId: root.scopeId; objId: modelData.id || "" }
            LockPropertyDriver { id: driverMaskScaleY; propName: "scaleY"; baseValue: stencilItem.isMaskSelected ? stateRef.scaleY : (modelData.scaleY ?? 1.0); expression: stencilItem.getMaskExpr("scaleY"); scopeId: root.scopeId; objId: modelData.id || "" }
            LockPropertyDriver { id: driverMaskRadiusUniform; propName: "radiusUniform"; baseValue: (stencilItem.isMaskSelected ? stateRef.radiusUniform : (modelData.radiusUniform ?? 4.0)) ?? 4.0; expression: stencilItem.getMaskExpr("radiusUniform"); scopeId: root.scopeId; objId: modelData.id || "" }
            LockPropertyDriver { id: driverMaskCircleSweep; propName: "circleSweep"; baseValue: (stencilItem.isMaskSelected ? stateRef.circleSweep : (modelData.circleSweep ?? 360.0)) ?? 360.0; expression: stencilItem.getMaskExpr("circleSweep"); scopeId: root.scopeId; objId: modelData.id || "" }

            readonly property real mBaseW: Math.max(1.0, (stencilItem.isMaskSelected ? stateRef.baseWidth : (modelData.baseWidth || 32)) * driverMaskScaleX.value * driverMaskUniformScale.value)
            readonly property real mBaseH: Math.max(1.0, (stencilItem.isMaskSelected ? stateRef.baseHeight : (modelData.baseHeight || 32)) * driverMaskScaleY.value * driverMaskUniformScale.value)

            width: mBaseW * root.vectorScale
            height: mBaseH * root.vectorScale
            x: (root.vectorW - width) / 2 + relPos.x * root.vectorScale
            y: (root.vectorH - height) / 2 + relPos.y * root.vectorScale
            rotation: driverMaskRotation.value - root.effRotation
            transformOrigin: Item.Center

            readonly property string sType: stencilItem.isMaskSelected ? stateRef.shapeType : (modelData.shapeType ?? "rectangle")
            readonly property bool radIndep: stencilItem.isMaskSelected ? stateRef.radiusIndependent : (modelData.radiusIndependent ?? false)
            readonly property real radUni: ((stencilItem.getMaskExpr("radiusUniform") !== "" ? driverMaskRadiusUniform.value : (stencilItem.isMaskSelected ? stateRef.radiusUniform : (modelData.radiusUniform ?? 4.0))) ?? 4.0) * root.vectorScale
            readonly property var maskFillGrad: stencilItem.isMaskSelected ? stateRef.gradient : (modelData ? (modelData.gradient || null) : null)
            readonly property bool hasMaskGrad: Boolean(maskFillGrad && maskFillGrad.enabled)

            Component {
                id: stencilMaskGradComp
                LockGradientEffect { gradientData: stencilItem.maskFillGrad }
            }

            layer.enabled: stencilItem.hasMaskGrad
            layer.smooth: true
            layer.effect: stencilItem.hasMaskGrad ? stencilMaskGradComp : null

            Rectangle {
                anchors.fill: parent
                visible: stencilItem.sType === "rectangle" && !stencilItem.radIndep
                color: "#ffffff"
                radius: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, stencilItem.radUni)))
                antialiasing: true
                smooth: true
            }

            Shape {
                id: sIndepRect
                anchors.fill: parent
                visible: stencilItem.sType === "rectangle" && stencilItem.radIndep
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true
                smooth: true

                readonly property real rTL: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (stencilItem.isMaskSelected ? stateRef.radiusTopLeft : (modelData.radiusTopLeft ?? 0.0)) * root.vectorScale)))
                readonly property real rTR: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (stencilItem.isMaskSelected ? stateRef.radiusTopRight : (modelData.radiusTopRight ?? 0.0)) * root.vectorScale)))
                readonly property real rBR: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (stencilItem.isMaskSelected ? stateRef.radiusBottomRight : (modelData.radiusBottomRight ?? 0.0)) * root.vectorScale)))
                readonly property real rBL: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (stencilItem.isMaskSelected ? stateRef.radiusBottomLeft : (modelData.radiusBottomLeft ?? 0.0)) * root.vectorScale)))

                ShapePath {
                    fillColor: "#ffffff"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap
                    PathSvg {
                        path: ShapeGeometryUtils.getRoundedRectSvg(
                            sIndepRect.width, sIndepRect.height,
                            sIndepRect.rTL, sIndepRect.rTR, sIndepRect.rBR, sIndepRect.rBL, 0)
                    }
                }
            }

            Shape {
                id: sVectorShape
                anchors.fill: parent
                visible: stencilItem.sType !== "rectangle"
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true
                smooth: true

                ShapePath {
                    fillColor: "#ffffff"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap
                    PathSvg {
                        path: {
                            var cStart = stencilItem.isMaskSelected ? stateRef.circleStart : (modelData.circleStart ?? 0.0)
                            var cSweep = stencilItem.getMaskExpr("circleSweep") !== "" ? driverMaskCircleSweep.value : (stencilItem.isMaskSelected ? stateRef.circleSweep : (modelData.circleSweep ?? 360.0))
                            var cRatio = stencilItem.isMaskSelected ? stateRef.circleRatio : (modelData.circleRatio ?? 0.0)
                            var sPoints = stencilItem.isMaskSelected ? stateRef.starPoints : (modelData.starPoints ?? 5)
                            var sRatio = stencilItem.isMaskSelected ? stateRef.starRatio : (modelData.starRatio ?? 0.382)
                            var sRad = ((stencilItem.isMaskSelected ? stateRef.starRadius : (modelData.starRadius ?? 0.0)) ?? 0.0) * root.vectorScale
                            var pSides = stencilItem.isMaskSelected ? stateRef.polygonSides : (modelData.polygonSides ?? 3)
                            var pRad = ((stencilItem.isMaskSelected ? stateRef.polygonRadius : (modelData.polygonRadius ?? 0.0)) ?? 0.0) * root.vectorScale
                            return ShapeGeometryUtils.getVectorShapeSvg(
                                stencilItem.sType, sVectorShape.width, sVectorShape.height,
                                cStart, cSweep, cRatio,
                                sPoints, sRatio, sRad,
                                pSides, pRad, 0)
                        }
                    }
                }
            }
        }
    }

    // 5. Contenedor escalado en Espacio Vectorial 1:1 con EditableShape
    Item {
        id: glyphViewport
        anchors.fill: parent
        opacity: root.effOpacity

        layer.enabled: root.objShadowEnabled && !GamemodeService.gamemodeActive && root.visible
        layer.smooth: true
        layer.effect: (root.objShadowEnabled && !GamemodeService.gamemodeActive) ? shadowEffectComp : null

        Component {
            id: shadowEffectComp
            MultiEffect {
                shadowEnabled: !GamemodeService.gamemodeActive
                shadowHorizontalOffset: root.objShadowOffsetX
                shadowVerticalOffset: root.objShadowOffsetY
                shadowBlur: root.objShadowBlur
                shadowColor: root.objShadowColor
            }
        }

        // Contenedor con tamaño vectorial real (ej. 120x120) escalado suavemente a glyphWidth x glyphHeight
        Item {
            id: shapeContainer
            width: root.vectorW
            height: root.vectorH
            x: (root.width - width) / 2 + root.effOffsetX
            y: (root.height - height) / 2 + root.effOffsetY
            rotation: root.effRotation
            transformOrigin: Item.Center

            transform: [
                PerspectiveTransform {
                    originX: shapeContainer.width * root.effPivotX
                    originY: shapeContainer.height * root.effPivotY
                    perspX: root.effPerspX
                    perspY: root.effPerspY
                    focalDistance: root.effPerspDist
                },
                Scale {
                    origin.x: shapeContainer.width * 0.5
                    origin.y: shapeContainer.height * 0.5
                    xScale: root.displayScale
                    yScale: root.displayScale
                }
            ]

            // Contenedor Stencil para las máscaras (en el mismo espacio vectorial)
            Item {
                id: microStencilContainer
                anchors.fill: parent
                visible: false
                layer.enabled: root.isMaskActive && root.visible
                layer.smooth: true

                Repeater {
                    model: root.isMaskActive ? root.activeMasks : 0
                    delegate: microMaskStencilDelegate
                }
            }

            Component {
                id: microMaskEffectComp
                LockAlphaMaskEffect {
                    maskSource: microStencilContainer
                    inverted: root.hasClippingMask ? 0.0 : 1.0
                }
            }

            Item {
                id: microShapeWrapper
                anchors.fill: parent
                layer.enabled: root.isMaskActive && root.visible
                layer.smooth: true
                layer.effect: (root.isMaskActive && root.visible) ? microMaskEffectComp : null

                // A. Rectángulo Estándar (Radio Unificado)
                Rectangle {
                    id: standardRect
                    anchors.fill: parent
                    visible: root.shapeType === "rectangle" && !root.radiusIndependent
                    radius: {
                        var scaledR = root.effRadiusUniform * root.vectorScale
                        return Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, scaledR)))
                    }
                    color: root.hasFillGradient ? "#ffffff" : root.fillColor
                    antialiasing: true
                    smooth: true
                    border.width: (!root.hasStrokeGradient && !root.hasFillGradient && root.strokeEnabled) ? root.vectorStrokeWidth : 0
                    border.color: (!root.hasStrokeGradient && !root.hasFillGradient && root.strokeEnabled) ? root.strokeColor : "transparent"
                    layer.enabled: root.hasFillGradient && visible && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasFillGradient && visible && root.visible) ? fillGradEffectComp : null
                }
                Rectangle {
                    anchors.fill: parent
                    visible: root.shapeType === "rectangle" && !root.radiusIndependent && root.strokeEnabled && (root.hasStrokeGradient || root.hasFillGradient)
                    radius: standardRect.radius
                    color: "transparent"
                    antialiasing: true
                    smooth: true
                    border.width: root.vectorStrokeWidth
                    border.color: root.hasStrokeGradient ? "#ffffff" : root.strokeColor
                    layer.enabled: root.hasStrokeGradient && visible && root.visible
                    layer.smooth: true
                    layer.effect: (root.hasStrokeGradient && visible && root.visible) ? strokeGradEffectComp : null
                }

                // B. Rectángulo con Esquinas Independientes (bajo demanda)
                Loader {
                    id: independentRectLoader
                    anchors.fill: parent
                    active: root.shapeType === "rectangle" && root.radiusIndependent
                    visible: active
                    sourceComponent: Component {
                        Item {
                            id: indepHost
                            anchors.fill: parent
                            readonly property real hsw: (root.strokeEnabled && root.vectorStrokeWidth > 0) ? (root.vectorStrokeWidth * 0.5 + 0.5) : (root.hasFillGradient ? 0.5 : 0.0)
                            readonly property real maxR: Math.max(0.0, Math.min(width, height) * 0.5 - hsw)
                            readonly property real rTL: Math.min(maxR, Math.max(0.0, root.effRadiusTopLeft * root.vectorScale - hsw))
                            readonly property real rTR: Math.min(maxR, Math.max(0.0, root.effRadiusTopRight * root.vectorScale - hsw))
                            readonly property real rBR: Math.min(maxR, Math.max(0.0, root.effRadiusBottomRight * root.vectorScale - hsw))
                            readonly property real rBL: Math.min(maxR, Math.max(0.0, root.effRadiusBottomLeft * root.vectorScale - hsw))
                            readonly property string computedRectPath: ShapeGeometryUtils.getRoundedRectSvg(
                                width, height, rTL, rTR, rBR, rBL, hsw * 2)

                            Shape {
                                id: independentRectShape
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true
                                smooth: true
                                layer.enabled: root.hasFillGradient && root.visible
                                layer.smooth: true
                                layer.effect: (root.hasFillGradient && root.visible) ? fillGradEffectComp : null

                                ShapePath {
                                    fillColor: root.hasFillGradient ? "#ffffff" : root.fillColor
                                    strokeColor: (!root.hasStrokeGradient && !root.hasFillGradient && root.strokeEnabled) ? root.strokeColor : "transparent"
                                    strokeWidth: (!root.hasStrokeGradient && !root.hasFillGradient && root.strokeEnabled) ? root.vectorStrokeWidth : 0
                                    joinStyle: ShapePath.RoundJoin
                                    capStyle: ShapePath.RoundCap
                                    PathSvg { path: indepHost.computedRectPath }
                                }
                            }
                            Loader {
                                anchors.fill: parent
                                active: root.strokeEnabled && (root.hasStrokeGradient || root.hasFillGradient)
                                sourceComponent: Component {
                                    Shape {
                                        anchors.fill: parent
                                        preferredRendererType: Shape.CurveRenderer
                                        antialiasing: true
                                        smooth: true
                                        layer.enabled: root.hasStrokeGradient && root.visible
                                        layer.smooth: true
                                        layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: root.hasStrokeGradient ? "#ffffff" : root.strokeColor
                                            strokeWidth: root.vectorStrokeWidth
                                            joinStyle: ShapePath.RoundJoin
                                            capStyle: ShapePath.RoundCap
                                            PathSvg { path: indepHost.computedRectPath }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // C. Formas Vectoriales Analíticas (Círculo/Arco, Estrella, Polígono/Triángulo — bajo demanda)
                Loader {
                    id: vectorShapeLoader
                    anchors.fill: parent
                    active: root.shapeType !== "rectangle"
                    visible: active
                    sourceComponent: Component {
                        Item {
                            id: vectorHost
                            anchors.fill: parent
                            readonly property real sw: (root.strokeEnabled && root.vectorStrokeWidth > 0) ? (root.vectorStrokeWidth + 1.0) : (root.hasFillGradient ? 1.0 : 0.0)
                            readonly property string computedSvgPath: ShapeGeometryUtils.getVectorShapeSvg(
                                root.shapeType, width, height,
                                root.effCircleStart, root.effCircleSweep, root.effCircleRatio,
                                root.effStarPoints, root.effStarRatio, root.effStarRadius * root.vectorScale,
                                root.effPolygonSides, root.effPolygonRadius * root.vectorScale,
                                sw)

                            Shape {
                                id: vectorShape
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true
                                smooth: true
                                layer.enabled: root.hasFillGradient && root.visible
                                layer.smooth: true
                                layer.effect: (root.hasFillGradient && root.visible) ? fillGradEffectComp : null

                                ShapePath {
                                    fillColor: root.hasFillGradient ? "#ffffff" : root.fillColor
                                    strokeColor: (!root.hasStrokeGradient && !root.hasFillGradient && root.strokeEnabled) ? root.strokeColor : "transparent"
                                    strokeWidth: (!root.hasStrokeGradient && !root.hasFillGradient && root.strokeEnabled) ? root.vectorStrokeWidth : 0
                                    joinStyle: ShapePath.RoundJoin
                                    capStyle: ShapePath.RoundCap
                                    PathSvg { path: vectorHost.computedSvgPath }
                                }
                            }
                            Loader {
                                anchors.fill: parent
                                active: root.strokeEnabled && (root.hasStrokeGradient || root.hasFillGradient)
                                sourceComponent: Component {
                                    Shape {
                                        anchors.fill: parent
                                        preferredRendererType: Shape.CurveRenderer
                                        antialiasing: true
                                        smooth: true
                                        layer.enabled: root.hasStrokeGradient && root.visible
                                        layer.smooth: true
                                        layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: root.hasStrokeGradient ? "#ffffff" : root.strokeColor
                                            strokeWidth: root.vectorStrokeWidth
                                            joinStyle: ShapePath.RoundJoin
                                            capStyle: ShapePath.RoundCap
                                            PathSvg { path: vectorHost.computedSvgPath }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: fillGradEffectComp
        LockGradientEffect { gradientData: root.effectiveFillGradient }
    }

    Component {
        id: strokeGradEffectComp
        LockGradientEffect { gradientData: root.effectiveStrokeGradient }
    }
}
