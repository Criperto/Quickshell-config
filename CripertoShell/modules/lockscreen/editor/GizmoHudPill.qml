import QtQuick
import CripertoShell 1.0

Item {
    id: hudAssembly

    required property var stateRef
    required property real curW
    required property real curH
    required property real gizmoScale

    visible: stateRef && stateRef.isInteracting
    anchors.horizontalCenter: parent.horizontalCenter
    y: 0
    scale: gizmoScale
    transformOrigin: Item.Top
    z: 100

    readonly property var _shapeHudInfo: {
        var t = stateRef ? stateRef.activeInteractionType : ""
        if (t === "gradient") {
            var isStroke = stateRef.activeGradientTarget === "stroke"
            var g = isStroke ? stateRef.strokeGradient : stateRef.gradient
            var gt = (g && g.type) ? g.type : "linear"
            var tLabel = gt === "radial" ? "Radial" : (gt === "angular" ? "Angular" : (gt === "diamond" ? "Diamante" : "Lineal"))
            return { active: true, text: "Degradado (" + (isStroke ? "Borde" : "Relleno") + "): " + tLabel, color: Theme.accent }
        }
        if (t === "pivot") return { active: true, text: "Pivote: X " + Math.round((stateRef.pivotX ?? 0.5) * 100) + "%  Y " + Math.round((stateRef.pivotY ?? 0.5) * 100) + "%", color: Theme.accent }
        if (t === "radius") {
            var rTxt = stateRef.radiusIndependent
                ? ("TL: " + Math.round(stateRef.radiusTopLeft) + " TR: " + Math.round(stateRef.radiusTopRight) + " BR: " + Math.round(stateRef.radiusBottomRight) + " BL: " + Math.round(stateRef.radiusBottomLeft))
                : (Math.round(stateRef.radiusUniform) + " px")
            return { active: true, text: "Radio: " + rTxt, color: Theme.warning }
        }
        if (t === "circle_sweep") return { active: true, text: "Barrido: " + Math.round(stateRef.circleSweep) + "°", color: Theme.color1 || Theme.accent }
        if (t === "circle_start") return { active: true, text: "Ángulo Inicial: " + Math.round(stateRef.circleStart) + "°", color: Theme.accent }
        if (t === "circle_ratio") return { active: true, text: "Radio Interior: " + Math.round(stateRef.circleRatio * 100) + "%", color: Theme.color2 || Theme.accent }
        if (t === "poly_radius") return { active: true, text: "Radio de Esquinas: " + Math.round(stateRef.polygonRadius) + " px", color: Theme.warning }
        if (t === "poly_sides") return { active: true, text: "Cantidad de Lados: " + stateRef.polygonSides, color: Theme.color3 || Theme.accent }
        if (t === "star_ratio") return { active: true, text: "Proporción Interior: " + Math.round(stateRef.starRatio * 100) + "%", color: Theme.color2 || Theme.accent }
        if (t === "star_radius") return { active: true, text: "Radio de Curvatura: " + Math.round(stateRef.starRadius) + " px", color: Theme.warning }
        if (t === "star_points") return { active: true, text: "Cantidad de Puntas: " + stateRef.starPoints, color: Theme.color3 || Theme.accent }
        return { active: false, text: "", color: Theme.accent }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: -75
        width: hudRow.implicitWidth + 16
        height: 24
        radius: 12
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 0.90)
        border.color: Theme.accent
        border.width: 1

        Row {
            id: hudRow
            anchors.centerIn: parent
            spacing: 8

            readonly property bool isShapeParam: hudAssembly._shapeHudInfo.active

            Text {
                visible: hudRow.isShapeParam
                text: hudAssembly._shapeHudInfo.text
                color: hudAssembly._shapeHudInfo.color
                font { pixelSize: 10; bold: true; family: Theme.fontFamily }
            }

            Text {
                visible: !hudRow.isShapeParam
                text: "X: " + Math.round(hudAssembly.stateRef.posX) + "  Y: " + Math.round(hudAssembly.stateRef.posY)
                color: Theme.text
                font { pixelSize: 10; bold: true; family: Theme.fontFamily }
            }
            Text { visible: !hudRow.isShapeParam; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
            Text {
                visible: !hudRow.isShapeParam
                text: "W: " + Math.round(hudAssembly.curW) + " (" + (hudAssembly.stateRef.scaleX * hudAssembly.stateRef.uniformScale).toFixed(2) + "x)"
                color: Theme.accent
                font { pixelSize: 10; bold: true; family: Theme.fontFamily }
            }
            Text { visible: !hudRow.isShapeParam; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
            Text {
                visible: !hudRow.isShapeParam
                text: "H: " + Math.round(hudAssembly.curH) + " (" + (hudAssembly.stateRef.scaleY * hudAssembly.stateRef.uniformScale).toFixed(2) + "x)"
                color: Theme.accent
                font { pixelSize: 10; bold: true; family: Theme.fontFamily }
            }
            Text { visible: !hudRow.isShapeParam; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
            Text {
                visible: !hudRow.isShapeParam
                text: "Rot: " + Math.round(hudAssembly.stateRef.rotation) + "°"
                color: Theme.color2 || Theme.accent
                font { pixelSize: 10; bold: true; family: Theme.fontFamily }
            }
        }
    }
}
