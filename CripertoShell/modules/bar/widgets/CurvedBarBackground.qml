// CurvedBarBackground.qml — Fondo curvo cóncavo para el modo bar-curved

import QtQuick
import CripertoShell 1.0

Canvas {
    id: curvedBgCanvas

    required property color bgColor
    required property int curveR
    property int barHeight: BarStyleConfig.barHeight
    property string barPosition: BarStyleConfig.barPosition

    onBgColorChanged: requestPaint()
    onCurveRChanged:  requestPaint()
    onBarHeightChanged: requestPaint()
    onBarPositionChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    onWidthChanged:   requestPaint()
    onHeightChanged:  requestPaint()

    Connections {
        target: BarStyleConfig
        function onBarHeightChanged() { curvedBgCanvas.requestPaint() }
        function onBarPositionChanged() { curvedBgCanvas.requestPaint() }
    }

    onPaint: {
        var ctx = getContext("2d")
        var bH  = curvedBgCanvas.barHeight
        var r   = curvedBgCanvas.curveR
        var pos = curvedBgCanvas.barPosition

        ctx.clearRect(0, 0, width, height)
        ctx.fillStyle = Qt.rgba(bgColor.r, bgColor.g, bgColor.b, bgColor.a)

        if (r <= 0) {
            if (pos === "bottom") {
                ctx.fillRect(0, height - bH, width, bH)
            } else if (pos === "left") {
                ctx.fillRect(0, 0, bH, height)
            } else if (pos === "right") {
                ctx.fillRect(width - bH, 0, bH, height)
            } else {
                ctx.fillRect(0, 0, width, bH)
            }
            return
        }

        if (pos === "bottom") {
            // Barra en BOTTOM: barra principal + orejas de cuarto de círculo en esquinas superiores.
            var bY = height - bH
            ctx.fillRect(0, bY, width, bH)

            // Oreja izquierda: arco cóncavo CCW 180°→90° (esquina superior-izquierda)
            ctx.beginPath()
            ctx.moveTo(0, bY)
            ctx.lineTo(0, bY - r)
            ctx.arc(r, bY - r, r, Math.PI, Math.PI * 0.5, true)
            ctx.lineTo(r, bY)
            ctx.closePath()
            ctx.fill()

            // Oreja derecha: arco cóncavo CCW 90°→0° (esquina superior-derecha)
            ctx.beginPath()
            ctx.moveTo(width, bY)
            ctx.lineTo(width - r, bY)
            ctx.arc(width - r, bY - r, r, Math.PI * 0.5, 0, true)
            ctx.lineTo(width, bY - r)
            ctx.closePath()
            ctx.fill()
        } else if (pos === "left") {
            // Barra en LEFT: rectángulo izquierdo + arcos cóncavos en esquinas superior-derecha e inferior-derecha.
            ctx.fillRect(0, 0, bH, height)

            // Esquina superior-derecha
            ctx.beginPath()
            ctx.moveTo(bH, 0)
            ctx.lineTo(bH + r, 0)
            ctx.arc(bH + r, r, r, Math.PI * 1.5, Math.PI, true)
            ctx.lineTo(bH, 0)
            ctx.closePath()
            ctx.fill()

            // Esquina inferior-derecha
            ctx.beginPath()
            ctx.moveTo(bH, height)
            ctx.lineTo(bH, height - r)
            ctx.arc(bH + r, height - r, r, Math.PI, Math.PI * 0.5, true)
            ctx.lineTo(bH, height)
            ctx.closePath()
            ctx.fill()
        } else if (pos === "right") {
            // Barra en RIGHT: rectángulo derecho + arcos cóncavos en esquinas superior-izquierda e inferior-izquierda.
            var bX = width - bH
            ctx.fillRect(bX, 0, bH, height)

            // Esquina superior-izquierda
            ctx.beginPath()
            ctx.moveTo(bX, 0)
            ctx.lineTo(bX, r)
            ctx.arc(bX - r, r, r, 0, Math.PI * 1.5, true)
            ctx.lineTo(bX, 0)
            ctx.closePath()
            ctx.fill()

            // Esquina inferior-izquierda
            ctx.beginPath()
            ctx.moveTo(bX, height)
            ctx.lineTo(bX - r, height)
            ctx.arc(bX - r, height - r, r, Math.PI * 0.5, 0, true)
            ctx.lineTo(bX, height)
            ctx.closePath()
            ctx.fill()
        } else {
            // Barra en TOP: barra principal + pies de cuarto de círculo en esquinas inferiores.
            ctx.fillRect(0, 0, width, bH)

            // Pie izquierdo: arco cóncavo CCW 270°→180°
            ctx.beginPath()
            ctx.moveTo(0, bH)
            ctx.lineTo(r, bH)
            ctx.arc(r, bH + r, r, Math.PI * 1.5, Math.PI, true)
            ctx.lineTo(0, bH)
            ctx.closePath()
            ctx.fill()

            // Pie derecho: arco cóncavo CCW 0°→270°
            ctx.beginPath()
            ctx.moveTo(width - r, bH)
            ctx.lineTo(width, bH)
            ctx.lineTo(width, bH + r)
            ctx.arc(width - r, bH + r, r, 0, Math.PI * 1.5, true)
            ctx.closePath()
            ctx.fill()
        }
    }
}
