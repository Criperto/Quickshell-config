// CurvedBarBackground.qml — Fondo curvo cóncavo para el modo bar-curved

import QtQuick
import CripertoShell 1.0

Canvas {
    id: curvedBgCanvas

    required property color bgColor
    required property int curveR
    property string barPosition: BarStyleConfig.barPosition

    onBgColorChanged: requestPaint()
    onCurveRChanged:  requestPaint()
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
        var bH  = BarStyleConfig.barHeight
        var r   = curvedBgCanvas.curveR
        var atBottom = curvedBgCanvas.barPosition === "bottom"

        ctx.clearRect(0, 0, width, height)
        ctx.fillStyle = Qt.rgba(bgColor.r, bgColor.g, bgColor.b, bgColor.a)

        if (r <= 0) {
            ctx.fillRect(0, atBottom ? (height - bH) : 0, width, bH)
            return
        }

        if (!atBottom) {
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
        } else {
            // Barra en BOTTOM: barra principal + orejas de cuarto de círculo en esquinas superiores.
            var bY = height - bH
            ctx.fillRect(0, bY, width, bH)

            // Oreja izquierda: arco cóncavo CW 90°→0° (esquina superior-izquierda)
            ctx.beginPath()
            ctx.moveTo(0, bY)
            ctx.lineTo(0, bY - r)
            ctx.arc(r, bY - r, r, Math.PI, Math.PI * 0.5, true)
            ctx.lineTo(r, bY)
            ctx.closePath()
            ctx.fill()

            // Oreja derecha: arco cóncavo CW 90°→180° (esquina superior-derecha)
            ctx.beginPath()
            ctx.moveTo(width, bY)
            ctx.lineTo(width - r, bY)
            ctx.arc(width - r, bY - r, r, Math.PI * 0.5, 0, true)
            ctx.lineTo(width, bY - r)
            ctx.closePath()
            ctx.fill()
        }
    }
}
