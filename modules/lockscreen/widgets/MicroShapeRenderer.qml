// ─────────────────────────────────────────────────────────────────────────────
// MicroShapeRenderer — Renderizador vectorial de alta fidelidad geométrica para
// glifos en el campo de contraseña.
//
// Responsabilidades:
// 1. Preservar las proporciones exactas (aspect ratio) de la figura original.
// 2. Calcular el bounding box rotado exacto para evitar clipping en ángulos arbitrarios.
// 3. Escalar proporcionalmente los radios de esquinas (estrellas, polígonos, rectángulos).
// 4. Renderizado vectorial directo por GPU (Shape.CurveRenderer) con antialiasing nítido.
// 5. Aplicar desplazamientos finos de alineación vertical y horizontal (glyphOffsetY/X).
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: root

    /** Datos del objeto forma provenientes de EditorState.objects */
    property var shapeData: null

    /** Ancho disponible del slot del glifo (en píxeles) */
    property real glyphWidth: 16

    /** Alto disponible del slot del glifo (en píxeles) */
    property real glyphHeight: 16

    /** Color de reserva si la forma no define un color semántico o personalizado */
    property color fallbackColor: "#ffffff"

    implicitWidth: glyphWidth
    implicitHeight: glyphHeight

    readonly property color fillColor: {
        if (!shapeData) return fallbackColor
        var baseCol = fallbackColor
        if (shapeData.isCustomColor) {
            baseCol = ColorUtils.resolveCustomColor(shapeData.customHex, shapeData.customHue, shapeData.customSat, shapeData.customVal)
        } else if (shapeData.textColorChoice && shapeData.textColorChoice !== "") {
            baseCol = ColorUtils.resolveColor(shapeData.textColorChoice)
        }
        var alpha = shapeData.fillAlpha !== undefined ? shapeData.fillAlpha : 1.0
        if (alpha < 0.999) {
            return Qt.rgba(baseCol.r, baseCol.g, baseCol.b, baseCol.a * alpha)
        }
        return baseCol
    }

    readonly property bool strokeEnabled: shapeData ? (shapeData.strokeEnabled ?? false) : false
    readonly property real origStrokeWidth: shapeData ? (shapeData.strokeWidth ?? 1.5) : 0
    readonly property color strokeColor: {
        if (!shapeData) return "transparent"
        if (shapeData.isCustomStrokeColor) {
            return ColorUtils.resolveCustomColor(shapeData.customStrokeHex, shapeData.customStrokeHue, shapeData.customStrokeSat, shapeData.customStrokeVal)
        }
        return ColorUtils.resolveColor(shapeData.strokeColorChoice ?? "accent")
    }

    readonly property string shapeType: shapeData ? (shapeData.shapeType ?? "rectangle") : "rectangle"

    function getExpr(prop) {
        if (!shapeData) return ""
        if (shapeData.expressions && shapeData.expressions[prop] !== undefined) {
            return shapeData.expressions[prop]
        }
        return ""
    }

    LockPropertyDriver {
        id: driverRotation
        propName: "rotation"
        baseValue: shapeData ? (shapeData.rotation ?? 0.0) : 0.0
        expression: root.getExpr("rotation")
    }

    LockPropertyDriver {
        id: driverOpacity
        propName: "elementOpacity"
        baseValue: shapeData ? (shapeData.elementOpacity ?? 1.0) : 1.0
        expression: root.getExpr("elementOpacity")
    }

    LockPropertyDriver {
        id: driverUniformScale
        propName: "uniformScale"
        baseValue: shapeData ? (shapeData.uniformScale ?? 1.0) : 1.0
        expression: root.getExpr("uniformScale")
    }

    readonly property real effRotation: driverRotation.value
    readonly property real effOpacity: driverOpacity.value
    readonly property real effUniformScale: driverUniformScale.value

    // ── Dimensiones Base Reales del Objeto (con escalas individuales aplicadas) ──
    readonly property real baseW: Math.max(1.0, (shapeData ? (shapeData.baseWidth || 32) : 32) * (shapeData ? (shapeData.scaleX || 1.0) : 1.0) * effUniformScale)
    readonly property real baseH: Math.max(1.0, (shapeData ? (shapeData.baseHeight || 32) : 32) * (shapeData ? (shapeData.scaleY || 1.0) : 1.0) * effUniformScale)

    // ── Bounding Box considerando la rotación para que encaje 1:1 en glyphWidth x glyphHeight ──
    // Cuando hay animación/expresión en la rotación (como spin), fijar el bounding box al diámetro
    // circunscrito Math.hypot para evitar que la forma 'pulse' o fluctúe de escala al girar 360°.
    readonly property bool isRotationDynamic: driverRotation.expression !== ""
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
    readonly property real rawOffsetY: shapeData ? (shapeData.glyphOffsetY ?? 0.0) : 0.0
    readonly property real rawOffsetX: shapeData ? (shapeData.glyphOffsetX ?? 0.0) : 0.0
    readonly property real effOffsetY: Number((rawOffsetY * (glyphHeight / 16.0)).toFixed(2))
    readonly property real effOffsetX: Number((rawOffsetX * (glyphWidth / 16.0)).toFixed(2))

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
            visible: root.shapeType === "rectangle" && !(root.shapeData && root.shapeData.radiusIndependent)
            radius: {
                if (!root.shapeData) return 4.0 * root.fitScale
                var origR = root.shapeData.radiusUniform ?? 4.0
                var scaledR = origR * root.fitScale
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
            visible: root.shapeType === "rectangle" && !!(root.shapeData && root.shapeData.radiusIndependent)
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true
            smooth: true

            readonly property real rTL: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (root.shapeData ? (root.shapeData.radiusTopLeft ?? 0.0) : 0.0) * root.fitScale)))
            readonly property real rTR: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (root.shapeData ? (root.shapeData.radiusTopRight ?? 0.0) : 0.0) * root.fitScale)))
            readonly property real rBR: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (root.shapeData ? (root.shapeData.radiusBottomRight ?? 0.0) : 0.0) * root.fitScale)))
            readonly property real rBL: Math.min(width / 2.0, Math.min(height / 2.0, Math.max(0.0, (root.shapeData ? (root.shapeData.radiusBottomLeft ?? 0.0) : 0.0) * root.fitScale)))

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
                            return ShapeGeometryUtils.getCircleArcSvg(
                                vectorShape.width, vectorShape.height,
                                root.shapeData ? (root.shapeData.circleStart ?? 0.0) : 0.0,
                                root.shapeData ? (root.shapeData.circleSweep ?? 360.0) : 360.0,
                                root.shapeData ? (root.shapeData.circleRatio ?? 0.0) : 0.0,
                                vectorShape.sw)
                        } else if (root.shapeType === "star") {
                            var starR = (root.shapeData ? (root.shapeData.starRadius ?? 0.0) : 0.0) * root.fitScale
                            return ShapeGeometryUtils.getStarSvg(
                                vectorShape.width, vectorShape.height,
                                root.shapeData ? (root.shapeData.starPoints ?? 5) : 5,
                                root.shapeData ? (root.shapeData.starRatio ?? 0.382) : 0.382,
                                starR,
                                vectorShape.sw)
                        } else {
                            // "triangle" o "polygon"
                            var sides = (root.shapeType === "triangle") ? 3 : (root.shapeData ? (root.shapeData.polygonSides ?? 3) : 3)
                            var polyR = (root.shapeData ? (root.shapeData.polygonRadius ?? 0.0) : 0.0) * root.fitScale
                            return ShapeGeometryUtils.getPolygonSvg(
                                vectorShape.width, vectorShape.height,
                                sides,
                                polyR,
                                vectorShape.sw)
                        }
                    }
                }
            }
        }
    }
}
