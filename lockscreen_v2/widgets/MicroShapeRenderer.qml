import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: root

    property var shapeData: null
    property real glyphWidth: 16
    property real glyphHeight: 16
    property color fallbackColor: "#ffffff"

    implicitWidth: glyphWidth
    implicitHeight: glyphHeight

    readonly property color fillColor: {
        if (!shapeData) return fallbackColor
        if (shapeData.isCustomColor) {
            return ColorUtils.resolveCustomColor(shapeData.customHex, shapeData.customHue, shapeData.customSat, shapeData.customVal)
        }
        if (shapeData.textColorChoice && shapeData.textColorChoice !== "") {
            return ColorUtils.resolveColor(shapeData.textColorChoice)
        }
        return fallbackColor
    }

    readonly property bool strokeEnabled: shapeData ? (shapeData.strokeEnabled ?? false) : false
    readonly property real strokeWidth: shapeData ? (shapeData.strokeWidth ?? 1.5) : 0
    readonly property color strokeColor: {
        if (!shapeData) return "transparent"
        if (shapeData.isCustomStrokeColor) {
            return ColorUtils.resolveCustomColor(shapeData.customStrokeHex, shapeData.customStrokeHue, shapeData.customStrokeSat, shapeData.customStrokeVal)
        }
        return ColorUtils.resolveColor(shapeData.strokeColorChoice ?? "accent")
    }

    readonly property string shapeType: shapeData ? (shapeData.shapeType ?? "rectangle") : "rectangle"
    readonly property real effRotation: shapeData ? (shapeData.rotation ?? 0.0) : 0.0
    readonly property real effOpacity: shapeData ? (shapeData.elementOpacity ?? 1.0) : 1.0

    rotation: effRotation
    opacity: effOpacity

    // 1. Rectángulo estándar o redondeado
    Rectangle {
        anchors.fill: parent
        visible: root.shapeType === "rectangle"
        radius: {
            var r = root.shapeData ? (root.shapeData.radiusUniform ?? 4.0) : 4.0
            var baseDim = Math.min(root.shapeData ? (root.shapeData.baseWidth || 32) : 32, root.shapeData ? (root.shapeData.baseHeight || 32) : 32)
            var scaleFactor = baseDim > 0 ? (root.glyphWidth / baseDim) : 1.0
            return Math.min(width / 2, Math.max(0, r * scaleFactor))
        }
        color: root.fillColor
        border.width: root.strokeEnabled ? Math.max(1, Math.round(root.strokeWidth * (root.glyphWidth / 32))) : 0
        border.color: root.strokeEnabled ? root.strokeColor : "transparent"
    }

    // 2. Formas vectoriales analíticas (Círculo, Estrella, Polígono, Triángulo)
    Shape {
        anchors.fill: parent
        visible: root.shapeType !== "rectangle"
        layer.enabled: true
        layer.smooth: true

        ShapePath {
            fillColor: root.fillColor
            strokeColor: root.strokeEnabled ? root.strokeColor : "transparent"
            strokeWidth: root.strokeEnabled ? Math.max(1, Math.round(root.strokeWidth * (root.glyphWidth / 32))) : 0
            PathSvg {
                path: {
                    if (root.shapeType === "circle") {
                        return ShapeGeometryUtils.getCircleArcSvg(root.glyphWidth, root.glyphHeight,
                            root.shapeData ? (root.shapeData.circleStart ?? 0.0) : 0.0,
                            root.shapeData ? (root.shapeData.circleSweep ?? 360.0) : 360.0,
                            root.shapeData ? (root.shapeData.circleRatio ?? 0.0) : 0.0,
                            root.strokeEnabled ? root.strokeWidth : 0)
                    } else if (root.shapeType === "star") {
                        return ShapeGeometryUtils.getStarSvg(root.glyphWidth, root.glyphHeight,
                            root.shapeData ? (root.shapeData.starPoints ?? 5) : 5,
                            root.shapeData ? (root.shapeData.starRatio ?? 0.382) : 0.382,
                            root.shapeData ? (root.shapeData.starRadius ?? 0.0) : 0.0,
                            root.strokeEnabled ? root.strokeWidth : 0)
                    } else {
                        return ShapeGeometryUtils.getPolygonSvg(root.glyphWidth, root.glyphHeight,
                            root.shapeData ? (root.shapeData.polygonSides ?? 3) : 3,
                            root.shapeData ? (root.shapeData.polygonRadius ?? 0.0) : 0.0,
                            root.strokeEnabled ? root.strokeWidth : 0)
                    }
                }
            }
        }
    }
}
