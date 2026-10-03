// ─────────────────────────────────────────────────────────────────────────────
// MicroShapeRenderer — Renderizador vectorial de alta fidelidad geométrica para
// glifos en el campo de contraseña con soporte para máscaras de recorte y cutout.
//
// Responsabilidades:
// 1. Preservar las proporciones exactas (aspect ratio) de la figura original.
// 2. Calcular el bounding box rotado exacto para evitar clipping en ángulos arbitrarios.
// 3. Escalar proporcionalmente los radios de esquinas (estrellas, polígonos, rectángulos).
// 4. Renderizado vectorial directo por GPU (Shape.CurveRenderer) con antialiasing nítido.
// 5. Aplicar desplazamientos finos de alineación vertical y horizontal (glyphOffsetY/X).
// 6. Aplicar máscaras de recorte (clipping) o vaciado (cutout) mediante MultiEffect GPU.
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import ".."

Item {
    id: root

    /** Datos del objeto forma provenientes de EditorState.objects */
    property var shapeData: null

    /** Referencia al EditorState / LockscreenState para consultar máscaras e interactividad en vivo */
    property var stateRef: null

    /** Ancho disponible del slot del glifo (en píxeles) */
    property real glyphWidth: 16

    /** Alto disponible del slot del glifo (en píxeles) */
    property real glyphHeight: 16

    /** Color de reserva si la forma no define un color semántico o personalizado */
    property color fallbackColor: "#ffffff"

    implicitWidth: glyphWidth
    implicitHeight: glyphHeight

    readonly property bool isShapeSelected: Boolean(stateRef && stateRef.selectedObjectId && shapeData && stateRef.selectedObjectId === shapeData.id)

    function getExpr(prop) {
        if (isShapeSelected && stateRef && stateRef.expressions && stateRef.expressions[prop] !== undefined) {
            return stateRef.expressions[prop]
        }
        if (shapeData && shapeData.expressions && shapeData.expressions[prop] !== undefined) {
            return shapeData.expressions[prop]
        }
        return ""
    }

    readonly property color baseFillColor: {
        var isCustom = isShapeSelected ? stateRef.isCustomColor : (shapeData ? shapeData.isCustomColor : false)
        var hex = isShapeSelected ? stateRef.customHex : (shapeData ? shapeData.customHex : "")
        var hue = isShapeSelected ? stateRef.customHue : (shapeData ? shapeData.customHue : 0)
        var sat = isShapeSelected ? stateRef.customSat : (shapeData ? shapeData.customSat : 0)
        var val = isShapeSelected ? stateRef.customVal : (shapeData ? shapeData.customVal : 0)
        var choice = isShapeSelected ? stateRef.textColorChoice : (shapeData ? shapeData.textColorChoice : "")
        var alpha = isShapeSelected ? stateRef.fillAlpha : (shapeData && shapeData.fillAlpha !== undefined ? shapeData.fillAlpha : 1.0)

        var baseCol = fallbackColor
        if (isCustom) {
            baseCol = ColorUtils.resolveCustomColor(hex, hue, sat, val)
        } else if (choice && choice !== "") {
            baseCol = ColorUtils.resolveColor(choice)
        }
        if (alpha < 0.999) {
            return Qt.rgba(baseCol.r, baseCol.g, baseCol.b, baseCol.a * alpha)
        }
        return baseCol
    }

    readonly property bool strokeEnabled: isShapeSelected ? stateRef.strokeEnabled : (shapeData ? (shapeData.strokeEnabled ?? false) : false)
    readonly property real origStrokeWidth: isShapeSelected ? stateRef.strokeWidth : (shapeData ? (shapeData.strokeWidth ?? 1.5) : 0)
    readonly property color baseStrokeColor: {
        var isCustom = isShapeSelected ? stateRef.isCustomStrokeColor : (shapeData ? shapeData.isCustomStrokeColor : false)
        if (isCustom) {
            var hex = isShapeSelected ? stateRef.customStrokeHex : (shapeData ? shapeData.customStrokeHex : "")
            var hue = isShapeSelected ? stateRef.customStrokeHue : (shapeData ? shapeData.customStrokeHue : 0)
            var sat = isShapeSelected ? stateRef.customStrokeSat : (shapeData ? shapeData.customStrokeSat : 0)
            var val = isShapeSelected ? stateRef.customStrokeVal : (shapeData ? shapeData.customStrokeVal : 0)
            return ColorUtils.resolveCustomColor(hex, hue, sat, val)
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
        enabled: root.exprFillColor !== ""
    }

    LockColorPropertyDriver {
        id: driverStrokeColor
        propName: "strokeColor"
        baseColor: root.baseStrokeColor
        expression: root.exprStrokeColor
        enabled: root.exprStrokeColor !== ""
    }

    readonly property color effFillColor: exprFillColor !== "" ? driverFillColor.value : baseFillColor
    readonly property color effStrokeColor: exprStrokeColor !== "" ? driverStrokeColor.value : baseStrokeColor

    readonly property color fillColor: effFillColor
    readonly property color strokeColor: effStrokeColor

    readonly property string shapeType: isShapeSelected ? stateRef.shapeType : (shapeData ? (shapeData.shapeType ?? "rectangle") : "rectangle")

    readonly property string exprRotation: root.getExpr("rotation")
    readonly property string exprOpacity: root.getExpr("elementOpacity")
    readonly property string exprUniformScale: root.getExpr("uniformScale")
    readonly property string exprRadiusUniform: root.getExpr("radiusUniform")
    readonly property string exprCircleSweep: root.getExpr("circleSweep")

    readonly property real baseRotation: isShapeSelected ? stateRef.rotation : (shapeData ? (shapeData.rotation ?? 0.0) : 0.0)
    readonly property real baseOpacity: isShapeSelected ? stateRef.elementOpacity : (shapeData ? (shapeData.elementOpacity ?? 1.0) : 1.0)
    readonly property real baseUniformScale: isShapeSelected ? stateRef.uniformScale : (shapeData ? (shapeData.uniformScale ?? 1.0) : 1.0)
    readonly property real baseRadiusUniform: (isShapeSelected ? stateRef.radiusUniform : (shapeData ? (shapeData.radiusUniform ?? 4.0) : 4.0)) ?? 4.0
    readonly property real baseCircleSweep: (isShapeSelected ? stateRef.circleSweep : (shapeData ? (shapeData.circleSweep ?? 360.0) : 360.0)) ?? 360.0

    LockPropertyDriver {
        id: driverRotation
        propName: "rotation"
        baseValue: root.baseRotation
        expression: root.exprRotation
        enabled: root.exprRotation !== ""
    }

    LockPropertyDriver {
        id: driverOpacity
        propName: "elementOpacity"
        baseValue: root.baseOpacity
        expression: root.exprOpacity
        enabled: root.exprOpacity !== ""
    }

    LockPropertyDriver {
        id: driverUniformScale
        propName: "uniformScale"
        baseValue: root.baseUniformScale
        expression: root.exprUniformScale
        enabled: root.exprUniformScale !== ""
    }

    LockPropertyDriver {
        id: driverRadiusUniform
        propName: "radiusUniform"
        baseValue: root.baseRadiusUniform
        expression: root.exprRadiusUniform
        enabled: root.exprRadiusUniform !== ""
    }

    LockPropertyDriver {
        id: driverCircleSweep
        propName: "circleSweep"
        baseValue: root.baseCircleSweep
        expression: root.exprCircleSweep
        enabled: root.exprCircleSweep !== ""
    }

    readonly property real effRotation: exprRotation !== "" ? driverRotation.value : baseRotation
    readonly property real effOpacity: exprOpacity !== "" ? driverOpacity.value : baseOpacity
    readonly property real effUniformScale: exprUniformScale !== "" ? driverUniformScale.value : baseUniformScale
    readonly property real effRadiusUniform: exprRadiusUniform !== "" ? driverRadiusUniform.value : baseRadiusUniform
    readonly property real effCircleSweep: exprCircleSweep !== "" ? driverCircleSweep.value : baseCircleSweep

    // ── Dimensiones Base Reales del Objeto (con escalas individuales aplicadas) ──
    readonly property real sScaleX: isShapeSelected ? stateRef.scaleX : (shapeData ? (shapeData.scaleX || 1.0) : 1.0)
    readonly property real sScaleY: isShapeSelected ? stateRef.scaleY : (shapeData ? (shapeData.scaleY || 1.0) : 1.0)
    readonly property real sBaseW: isShapeSelected ? stateRef.baseWidth : (shapeData ? (shapeData.baseWidth || 32) : 32)
    readonly property real sBaseH: isShapeSelected ? stateRef.baseHeight : (shapeData ? (shapeData.baseHeight || 32) : 32)

    readonly property real baseW: Math.max(1.0, sBaseW * sScaleX * effUniformScale)
    readonly property real baseH: Math.max(1.0, sBaseH * sScaleY * effUniformScale)

    // ── Bounding Box considerando la rotación para que encaje 1:1 en glyphWidth x glyphHeight ──
    // Cuando hay animación/expresión en la rotación (como spin), fijar el bounding box al diámetro
    // circunscrito Math.hypot para evitar que la forma 'pulse' o fluctúe de escala al girar 360°.
    readonly property bool isRotationDynamic: exprRotation !== ""
    readonly property real maxRotHypot: Math.hypot(baseW, baseH)
    readonly property real rotRad: effRotation * (Math.PI / 180.0)
    readonly property real cosA: Math.abs(Math.cos(rotRad))
    readonly property real sinA: Math.abs(Math.sin(rotRad))
    readonly property real rotBBoxW: isRotationDynamic ? maxRotHypot : Math.max(1.0, baseW * cosA + baseH * sinA)
    readonly property real rotBBoxH: isRotationDynamic ? maxRotHypot : Math.max(1.0, baseW * sinA + baseH * cosA)

    // Factor de escala uniforme para encajar la forma (rotada o no) dentro del slot asignado
    readonly property real fitScale: Math.min(
        glyphWidth / rotBBoxW,
        glyphHeight / rotBBoxH
    )

    // Dimensiones proporcionales reales de la forma dentro del contenedor
    readonly property real renderW: Math.max(2.0, baseW * fitScale)
    readonly property real renderH: Math.max(2.0, baseH * fitScale)

    // Grosor de trazo escalado proporcionalmente
    readonly property real scaledStrokeWidth: strokeEnabled ? Math.max(0.8, origStrokeWidth * fitScale) : 0

    // ── Desplazamiento fino de Centrado en el Glifo (escalado a altura/ancho de glifo) ──
    readonly property real rawOffsetY: isShapeSelected ? stateRef.glyphOffsetY : (shapeData ? (shapeData.glyphOffsetY ?? 0.0) : 0.0)
    readonly property real rawOffsetX: isShapeSelected ? stateRef.glyphOffsetX : (shapeData ? (shapeData.glyphOffsetX ?? 0.0) : 0.0)
    readonly property real effOffsetY: Number((rawOffsetY * (glyphHeight / 16.0)).toFixed(2))
    readonly property real effOffsetX: Number((rawOffsetX * (glyphWidth / 16.0)).toFixed(2))

    // ── Resolución de Máscaras Activas para este Glifo ──
    readonly property var activeMasks: {
        if (!stateRef || !stateRef.objects || !shapeData) return []
        var objs = stateRef.objects
        var hasAnyMasks = false
        for (var k = 0; k < objs.length; k++) {
            if (objs[k].isMask === true || (stateRef.selectedObjectId === objs[k].id && stateRef.isMask)) {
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
            var isSel = stateRef.selectedObjectId === o.id
            var isMask = isSel ? stateRef.isMask : (o.isMask === true)
            var vis = isSel ? stateRef.visible : (o.visible !== false)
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
            return {
                x: mOffX - sOffX,
                y: mOffY - sOffY
            }
        }
        var sW = stateRef ? (stateRef.screenWidth || 1920) : 1920
        var sH = stateRef ? (stateRef.screenHeight || 1080) : 1080
        var mx = isMSel ? stateRef.posX : ((maskObj.posX !== undefined) ? maskObj.posX : ((maskObj.posX_ratio ?? 0.5) * sW))
        var my = isMSel ? stateRef.posY : ((maskObj.posY !== undefined) ? maskObj.posY : ((maskObj.posY_ratio ?? 0.5) * sH))
        var sx = isSSel ? stateRef.posX : ((shapeData.posX !== undefined) ? shapeData.posX : ((shapeData.posX_ratio ?? 0.5) * sW))
        var sy = isSSel ? stateRef.posY : ((shapeData.posY !== undefined) ? shapeData.posY : ((shapeData.posY_ratio ?? 0.5) * sH))
        return {
            x: mx - sx,
            y: my - sy
        }
    }

    // ── Componente Stencil de Máscaras Micro ──
    Component {
        id: microMaskStencilDelegate
        Item {
            id: stencilItem
            required property var modelData

            readonly property bool isMaskSelected: stateRef && stateRef.selectedObjectId === modelData.id
            readonly property var relPos: root.getRelPos(modelData)
            readonly property real stencilOffsetX: relPos.x * root.fitScale
            readonly property real stencilOffsetY: relPos.y * root.fitScale

            function getMaskExpr(prop) {
                if (stencilItem.isMaskSelected && stateRef && stateRef.expressions && stateRef.expressions[prop] !== undefined) {
                    return stateRef.expressions[prop]
                }
                if (modelData && modelData.expressions && modelData.expressions[prop] !== undefined) {
                    return modelData.expressions[prop]
                }
                return ""
            }

            LockPropertyDriver {
                id: driverMaskRotation
                propName: "rotation"
                baseValue: stencilItem.isMaskSelected ? stateRef.rotation : (modelData.rotation ?? 0.0)
                expression: stencilItem.getMaskExpr("rotation")
            }

            LockPropertyDriver {
                id: driverMaskUniformScale
                propName: "uniformScale"
                baseValue: stencilItem.isMaskSelected ? stateRef.uniformScale : (modelData.uniformScale ?? 1.0)
                expression: stencilItem.getMaskExpr("uniformScale")
            }

            LockPropertyDriver {
                id: driverMaskScaleX
                propName: "scaleX"
                baseValue: stencilItem.isMaskSelected ? stateRef.scaleX : (modelData.scaleX ?? 1.0)
                expression: stencilItem.getMaskExpr("scaleX")
            }

            LockPropertyDriver {
                id: driverMaskScaleY
                propName: "scaleY"
                baseValue: stencilItem.isMaskSelected ? stateRef.scaleY : (modelData.scaleY ?? 1.0)
                expression: stencilItem.getMaskExpr("scaleY")
            }

            LockPropertyDriver {
                id: driverMaskRadiusUniform
                propName: "radiusUniform"
                baseValue: (stencilItem.isMaskSelected ? stateRef.radiusUniform : (modelData.radiusUniform ?? 4.0)) ?? 4.0
                expression: stencilItem.getMaskExpr("radiusUniform")
            }

            LockPropertyDriver {
                id: driverMaskCircleSweep
                propName: "circleSweep"
                baseValue: (stencilItem.isMaskSelected ? stateRef.circleSweep : (modelData.circleSweep ?? 360.0)) ?? 360.0
                expression: stencilItem.getMaskExpr("circleSweep")
            }

            readonly property real mBaseW: Math.max(1.0, (stencilItem.isMaskSelected ? stateRef.baseWidth : (modelData.baseWidth || 32)) * (driverMaskScaleX.value) * (driverMaskUniformScale.value))
            readonly property real mBaseH: Math.max(1.0, (stencilItem.isMaskSelected ? stateRef.baseHeight : (modelData.baseHeight || 32)) * (driverMaskScaleY.value) * (driverMaskUniformScale.value))
            readonly property real mW: Math.max(2.0, mBaseW * root.fitScale)
            readonly property real mH: Math.max(2.0, mBaseH * root.fitScale)

            width: Math.round(mW)
            height: Math.round(mH)
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: Math.round(root.effOffsetX + stencilOffsetX)
            anchors.verticalCenterOffset: Math.round(root.effOffsetY + stencilOffsetY)
            rotation: driverMaskRotation.value
            transformOrigin: Item.Center

            readonly property string sType: stencilItem.isMaskSelected ? stateRef.shapeType : (modelData.shapeType ?? "rectangle")
            readonly property bool radIndep: stencilItem.isMaskSelected ? stateRef.radiusIndependent : (modelData.radiusIndependent ?? false)
            readonly property real radUni: ((stencilItem.getMaskExpr("radiusUniform") !== "" ? driverMaskRadiusUniform.value : (stencilItem.isMaskSelected ? stateRef.radiusUniform : (modelData.radiusUniform ?? 4.0))) ?? 4.0) * root.fitScale

            // 1. Rectangle (Unified Radius)
            Rectangle {
                anchors.fill: parent
                visible: stencilItem.sType === "rectangle" && !stencilItem.radIndep
                color: "#ffffff"
                radius: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, stencilItem.radUni)))
                antialiasing: true
                smooth: true
            }

            // 2. Rectangle (Independent Radius)
            Shape {
                id: sIndepRect
                anchors.fill: parent
                visible: stencilItem.sType === "rectangle" && stencilItem.radIndep
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true
                smooth: true

                readonly property real rTL: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (stencilItem.isMaskSelected ? stateRef.radiusTopLeft : (modelData.radiusTopLeft ?? 0.0)) * root.fitScale)))
                readonly property real rTR: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (stencilItem.isMaskSelected ? stateRef.radiusTopRight : (modelData.radiusTopRight ?? 0.0)) * root.fitScale)))
                readonly property real rBR: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (stencilItem.isMaskSelected ? stateRef.radiusBottomRight : (modelData.radiusBottomRight ?? 0.0)) * root.fitScale)))
                readonly property real rBL: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (stencilItem.isMaskSelected ? stateRef.radiusBottomLeft : (modelData.radiusBottomLeft ?? 0.0)) * root.fitScale)))

                ShapePath {
                    fillColor: "#ffffff"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap

                    startX: sIndepRect.rTL; startY: 0
                    PathLine { x: sIndepRect.width - sIndepRect.rTR; y: 0 }
                    PathArc { x: sIndepRect.width; y: sIndepRect.rTR; radiusX: sIndepRect.rTR; radiusY: sIndepRect.rTR }
                    PathLine { x: sIndepRect.width; y: sIndepRect.height - sIndepRect.rBR }
                    PathArc { x: sIndepRect.width - sIndepRect.rBR; y: sIndepRect.height; radiusX: sIndepRect.rBR; radiusY: sIndepRect.rBR }
                    PathLine { x: sIndepRect.rBL; y: sIndepRect.height }
                    PathArc { x: 0; y: sIndepRect.height - sIndepRect.rBL; radiusX: sIndepRect.rBL; radiusY: sIndepRect.rBL }
                    PathLine { x: 0; y: sIndepRect.rTL }
                    PathArc { x: sIndepRect.rTL; y: 0; radiusX: sIndepRect.rTL; radiusY: sIndepRect.rTL }
                }
            }

            // 3. Vector Shapes (Circle, Star, Polygon/Triangle)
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
                            if (stencilItem.sType === "circle") {
                                var cStart = stencilItem.isMaskSelected ? stateRef.circleStart : (modelData.circleStart ?? 0.0)
                                var cSweep = stencilItem.getMaskExpr("circleSweep") !== "" ? driverMaskCircleSweep.value : (stencilItem.isMaskSelected ? stateRef.circleSweep : (modelData.circleSweep ?? 360.0))
                                var cRatio = stencilItem.isMaskSelected ? stateRef.circleRatio : (modelData.circleRatio ?? 0.0)
                                return ShapeGeometryUtils.getCircleArcSvg(
                                    sVectorShape.width, sVectorShape.height,
                                    cStart, cSweep, cRatio, 0)
                            } else if (stencilItem.sType === "star") {
                                var sPoints = stencilItem.isMaskSelected ? stateRef.starPoints : (modelData.starPoints ?? 5)
                                var sRatio = stencilItem.isMaskSelected ? stateRef.starRatio : (modelData.starRatio ?? 0.382)
                                var sRad = stencilItem.isMaskSelected ? stateRef.starRadius : (modelData.starRadius ?? 0.0)
                                var sR = (sRad ?? 0.0) * root.fitScale
                                return ShapeGeometryUtils.getStarSvg(
                                    sVectorShape.width, sVectorShape.height,
                                    sPoints, sRatio, sR, 0)
                            } else {
                                var sides = (stencilItem.sType === "triangle") ? 3 : (stencilItem.isMaskSelected ? stateRef.polygonSides : (modelData.polygonSides ?? 3))
                                var pRad = stencilItem.isMaskSelected ? stateRef.polygonRadius : (modelData.polygonRadius ?? 0.0)
                                var pR = (pRad ?? 0.0) * root.fitScale
                                return ShapeGeometryUtils.getPolygonSvg(
                                    sVectorShape.width, sVectorShape.height,
                                    sides, pR, 0)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Contenedor Stencil para las máscaras ──
    Item {
        id: microStencilContainer
        anchors.fill: parent
        visible: false
        layer.enabled: root.isMaskActive
        layer.smooth: true

        Repeater {
            model: root.isMaskActive ? root.activeMasks : 0
            delegate: microMaskStencilDelegate
        }
    }

    Component {
        id: microMaskEffectComp
        MultiEffect {
            maskSource: microStencilContainer
            maskEnabled: true
            maskInverted: !root.hasClippingMask
        }
    }

    // ── Envoltorio de la Forma con MultiEffect cuando hay máscara activa ──
    Item {
        id: microShapeWrapper
        anchors.fill: parent
        layer.enabled: root.isMaskActive
        layer.smooth: true
        layer.effect: root.isMaskActive ? microMaskEffectComp : null

        // ── Contenedor de Forma Centrado y Rotado ──
        Item {
            id: shapeContainer
            width: Math.round(root.renderW)
            height: Math.round(root.renderH)
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: root.effOffsetX
            anchors.verticalCenterOffset: root.effOffsetY
            rotation: root.effRotation
            opacity: root.effOpacity
            transformOrigin: Item.Center

            // 1. Rectángulo Estándar con Radio Uniforme
            Rectangle {
                id: standardRect
                anchors.fill: parent
                visible: root.shapeType === "rectangle" && !(root.isShapeSelected ? stateRef.radiusIndependent : (root.shapeData && root.shapeData.radiusIndependent))
                radius: {
                    var origR = root.effRadiusUniform
                    var scaledR = (origR ?? 4.0) * root.fitScale
                    return Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, scaledR)))
                }
                color: root.fillColor
                antialiasing: true
                smooth: true
                border.width: root.strokeEnabled ? Math.max(1, Math.round(root.scaledStrokeWidth)) : 0
                border.color: root.strokeEnabled ? root.strokeColor : "transparent"
            }

            // 2. Rectángulo con Esquinas Independientes
            Shape {
                id: independentRectShape
                anchors.fill: parent
                visible: root.shapeType === "rectangle" && !!(root.isShapeSelected ? stateRef.radiusIndependent : (root.shapeData && root.shapeData.radiusIndependent))
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true
                smooth: true

                readonly property real rTL: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (root.isShapeSelected ? stateRef.radiusTopLeft : (root.shapeData ? (root.shapeData.radiusTopLeft ?? 0.0) : 0.0)) * root.fitScale)))
                readonly property real rTR: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (root.isShapeSelected ? stateRef.radiusTopRight : (root.shapeData ? (root.shapeData.radiusTopRight ?? 0.0) : 0.0)) * root.fitScale)))
                readonly property real rBR: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (root.isShapeSelected ? stateRef.radiusBottomRight : (root.shapeData ? (root.shapeData.radiusBottomRight ?? 0.0) : 0.0)) * root.fitScale)))
                readonly property real rBL: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (root.isShapeSelected ? stateRef.radiusBottomLeft : (root.shapeData ? (root.shapeData.radiusBottomLeft ?? 0.0) : 0.0)) * root.fitScale)))

                ShapePath {
                    fillColor: root.fillColor
                    strokeColor: root.strokeEnabled ? root.strokeColor : "transparent"
                    strokeWidth: root.strokeEnabled ? root.scaledStrokeWidth : 0
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap

                    startX: independentRectShape.rTL; startY: 0
                    PathLine { x: independentRectShape.width - independentRectShape.rTR; y: 0 }
                    PathArc {
                        x: independentRectShape.width; y: independentRectShape.rTR
                        radiusX: independentRectShape.rTR; radiusY: independentRectShape.rTR
                    }
                    PathLine { x: independentRectShape.width; y: independentRectShape.height - independentRectShape.rBR }
                    PathArc {
                        x: independentRectShape.width - independentRectShape.rBR; y: independentRectShape.height
                        radiusX: independentRectShape.rBR; radiusY: independentRectShape.rBR
                    }
                    PathLine { x: independentRectShape.rBL; y: independentRectShape.height }
                    PathArc {
                        x: 0; y: independentRectShape.height - independentRectShape.rBL
                        radiusX: independentRectShape.rBL; radiusY: independentRectShape.rBL
                    }
                    PathLine { x: 0; y: independentRectShape.rTL }
                    PathArc {
                        x: independentRectShape.rTL; y: 0
                        radiusX: independentRectShape.rTL; radiusY: independentRectShape.rTL
                    }
                }
            }

            // 3. Formas Vectoriales Analíticas (Círculo/Arco, Estrella, Polígono/Triángulo)
            Shape {
                id: vectorShape
                anchors.fill: parent
                visible: root.shapeType !== "rectangle"
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true
                smooth: true

                readonly property real sw: root.strokeEnabled ? root.scaledStrokeWidth : 0

                ShapePath {
                    fillColor: root.fillColor
                    strokeColor: root.strokeEnabled ? root.strokeColor : "transparent"
                    strokeWidth: vectorShape.sw
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap

                    PathSvg {
                        path: {
                            if (root.shapeType === "circle") {
                                var cStart = root.isShapeSelected ? stateRef.circleStart : (root.shapeData ? (root.shapeData.circleStart ?? 0.0) : 0.0)
                                var cSweep = root.effCircleSweep
                                var cRatio = root.isShapeSelected ? stateRef.circleRatio : (root.shapeData ? (root.shapeData.circleRatio ?? 0.0) : 0.0)
                                return ShapeGeometryUtils.getCircleArcSvg(
                                    vectorShape.width, vectorShape.height,
                                    cStart, cSweep, cRatio,
                                    vectorShape.sw)
                            } else if (root.shapeType === "star") {
                                var sPoints = root.isShapeSelected ? stateRef.starPoints : (root.shapeData ? (root.shapeData.starPoints ?? 5) : 5)
                                var sRatio = root.isShapeSelected ? stateRef.starRatio : (root.shapeData ? (root.shapeData.starRatio ?? 0.382) : 0.382)
                                var sRad = root.isShapeSelected ? stateRef.starRadius : (root.shapeData ? (root.shapeData.starRadius ?? 0.0) : 0.0)
                                var starR = (sRad ?? 0.0) * root.fitScale
                                return ShapeGeometryUtils.getStarSvg(
                                    vectorShape.width, vectorShape.height,
                                    sPoints, sRatio, starR,
                                    vectorShape.sw)
                            } else {
                                var sides = (root.shapeType === "triangle") ? 3 : (root.isShapeSelected ? stateRef.polygonSides : (root.shapeData ? (root.shapeData.polygonSides ?? 3) : 3))
                                var pRad = root.isShapeSelected ? stateRef.polygonRadius : (root.shapeData ? (root.shapeData.polygonRadius ?? 0.0) : 0.0)
                                var polyR = (pRad ?? 0.0) * root.fitScale
                                return ShapeGeometryUtils.getPolygonSvg(
                                    vectorShape.width, vectorShape.height,
                                    sides, polyR,
                                    vectorShape.sw)
                            }
                        }
                    }
                }
            }
        }
    }
}
