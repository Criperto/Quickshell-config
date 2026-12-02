pragma Singleton
import QtQuick

// ShapeGeometryUtils — Singleton para generación matemática de formas vectoriales (Figma Style)
//
// Proporciona cálculo analítico de vértices y generación de paths SVG (PathSvg)
// acelerados por GPU en QtQuick.Shapes para:
// 1. Polígonos regulares de N lados (Mínimo 3) con esquinas redondeadas (G1 Bézier cuadrático).
// 2. Arcos circulares, donas y sectores de tarta (Ratio, Start, Sweep).
// 3. Estrellas de N puntas con ratio interior/exterior y curvatura de vértices.
QtObject {
    id: utils

    // Helper interno: convierte arreglo de vértices en PathSvg cerrado con esquinas redondeadas G1
    function _pointsToSvgPath(pts, cornerRadius) {
        var N = pts ? pts.length : 0
        if (N < 3) return ""
        var cr = Math.max(0.0, cornerRadius || 0.0)

        if (cr <= 0.001) {
            var parts0 = ["M ", pts[0].x.toFixed(2), " ", pts[0].y.toFixed(2)]
            for (var j = 1; j < N; j++) {
                parts0.push(" L ", pts[j].x.toFixed(2), " ", pts[j].y.toFixed(2))
            }
            parts0.push(" Z")
            return parts0.join("")
        }

        // Redondeo tangencial continuo G1 con curvas Bézier cuadráticas (Q)
        var parts = []
        for (var k = 0; k < N; k++) {
            var prev = pts[(k - 1 + N) % N]
            var curr = pts[k]
            var next = pts[(k + 1) % N]

            var v1x = prev.x - curr.x, v1y = prev.y - curr.y
            var v2x = next.x - curr.x, v2y = next.y - curr.y
            var l1 = Math.sqrt(v1x * v1x + v1y * v1y)
            var l2 = Math.sqrt(v2x * v2x + v2y * v2y)
            if (l1 === 0 || l2 === 0) continue

            var u1x = v1x / l1, u1y = v1y / l1
            var u2x = v2x / l2, u2y = v2y / l2

            var dot = Math.max(-1.0, Math.min(1.0, u1x * u2x + u1y * u2y))
            var theta = Math.acos(dot)
            var tanHalf = theta > 0.001 ? Math.tan(theta / 2.0) : 1.0
            var cutDist = tanHalf > 0 ? (cr / tanHalf) : 0
            cutDist = Math.min(cutDist, Math.min(l1, l2) * 0.49)

            var t1x = curr.x + cutDist * u1x
            var t1y = curr.y + cutDist * u1y
            var t2x = curr.x + cutDist * u2x
            var t2y = curr.y + cutDist * u2y

            parts.push(parts.length === 0 ? "M " : " L ", t1x.toFixed(2), " ", t1y.toFixed(2),
                       " Q ", curr.x.toFixed(2), " ", curr.y.toFixed(2), " ", t2x.toFixed(2), " ", t2y.toFixed(2))
        }
        parts.push(" Z")
        return parts.join("")
    }

    // 0. RECTÁNGULO CON RADIOS INDEPENDIENTES
    function getRoundedRectSvg(w, h, rtl, rtr, rbr, rbl, sw) {
        var halfSw = (sw || 0) / 2.0
        var x0 = halfSw
        var y0 = halfSw
        var x1 = Math.max(x0, w - halfSw)
        var y1 = Math.max(y0, h - halfSw)
        var maxR = Math.max(0.0, Math.min((x1 - x0) / 2.0, (y1 - y0) / 2.0))
        var tl = Math.max(0.0, Math.min(maxR, rtl || 0.0))
        var tr = Math.max(0.0, Math.min(maxR, rtr || 0.0))
        var br = Math.max(0.0, Math.min(maxR, rbr || 0.0))
        var bl = Math.max(0.0, Math.min(maxR, rbl || 0.0))

        function arc(r, ex, ey) {
            if (r <= 0.001) return " L " + ex.toFixed(2) + " " + ey.toFixed(2)
            return " A " + r.toFixed(2) + " " + r.toFixed(2) + " 0 0 1 " + ex.toFixed(2) + " " + ey.toFixed(2)
        }

        return "M " + (x0 + tl).toFixed(2) + " " + y0.toFixed(2) +
               " L " + (x1 - tr).toFixed(2) + " " + y0.toFixed(2) +
               arc(tr, x1, y0 + tr) +
               " L " + x1.toFixed(2) + " " + (y1 - br).toFixed(2) +
               arc(br, x1 - br, y1) +
               " L " + (x0 + bl).toFixed(2) + " " + y1.toFixed(2) +
               arc(bl, x0, y1 - bl) +
               " L " + x0.toFixed(2) + " " + (y0 + tl).toFixed(2) +
               arc(tl, x0 + tl, y0) +
               " Z"
    }

    // Helper unificado para renderizadores de formas vectoriales (circle / star / triangle / polygon)
    function getVectorShapeSvg(shapeType, w, h, cStart, cSweep, cRatio, sPoints, sRatio, sRadius, pSides, pRadius, sw) {
        if (shapeType === "circle") {
            return getCircleArcSvg(w, h, cStart, cSweep, cRatio, sw)
        } else if (shapeType === "star") {
            return getStarSvg(w, h, sPoints, sRatio, sRadius, sw)
        } else {
            var sides = (shapeType === "triangle") ? 3 : pSides
            return getPolygonSvg(w, h, sides, pRadius, sw)
        }
    }

    // 1. POLÍGONO REGULAR (N Lados con Radio de Esquinas)
    // w, h: dimensiones del contenedor
    // sides: cantidad de lados (mínimo 3)
    // cornerRadius: radio de curvatura en px
    // sw: grosor de trazo (strokeWidth) para inset seguro anti-clipping
    function getPolygonSvg(w, h, sides, cornerRadius, sw) {
        sides = Math.max(3, Math.round(sides || 3))
        var halfSw = (sw || 0) / 2.0
        var cx = w / 2.0
        var cy = h / 2.0
        var rx = Math.max(1.0, cx - halfSw)
        var ry = Math.max(1.0, cy - halfSw)

        // Vértices distribuidos en la elipse circumscrita con el vértice inicial a las 12:00 (-PI/2)
        var pts = []
        for (var i = 0; i < sides; i++) {
            var angle = -Math.PI / 2.0 + i * (2.0 * Math.PI / sides)
            pts.push({ x: cx + rx * Math.cos(angle), y: cy + ry * Math.sin(angle) })
        }

        return _pointsToSvgPath(pts, cornerRadius)
    }

    // 2. ESTRELLA (N Puntas, Ratio Interior/Exterior y Curvatura)
    // w, h: dimensiones del contenedor
    // points: cantidad de puntas (mínimo 3)
    // ratio: proporción del radio interior respecto al exterior (0.05 a 0.95)
    // cornerRadius: curvatura de las puntas y valles
    // sw: grosor de trazo para inset anti-clipping
    function getStarSvg(w, h, points, ratio, cornerRadius, sw) {
        points = Math.max(3, Math.round(points || 5))
        var r = ratio !== undefined ? ratio : 0.382
        if (r > 1.0) r = r / 100.0
        ratio = Math.max(0.05, Math.min(0.95, r))
        var halfSw = (sw || 0) / 2.0
        var cx = w / 2.0
        var cy = h / 2.0
        var Rx = Math.max(1.0, cx - halfSw)
        var Ry = Math.max(1.0, cy - halfSw)

        var total = points * 2
        var pts = []
        for (var i = 0; i < total; i++) {
            var angle = -Math.PI / 2.0 + i * (Math.PI / points)
            var rCurX = (i % 2 === 0) ? Rx : Rx * ratio
            var rCurY = (i % 2 === 0) ? Ry : Ry * ratio
            pts.push({ x: cx + rCurX * Math.cos(angle), y: cy + rCurY * Math.sin(angle) })
        }

        return _pointsToSvgPath(pts, cornerRadius)
    }

    // 3. CÍRCULO / ARCO / DONA (Figma Style)
    // startDeg: ángulo inicial en grados (0° = 12:00 en convención Figma)
    // sweepDeg: ángulo de barrido en grados (0° a 360°)
    // ratio: radio interior (0.0 = tarta/sólido, >0.0 = anillo/dona)
    // sw: grosor de trazo para inset anti-clipping
    function getCircleArcSvg(w, h, startDeg, sweepDeg, ratio, sw) {
        var halfSw = (sw || 0) / 2.0
        var cx = w / 2.0
        var cy = h / 2.0
        var Rx = Math.max(1.0, cx - halfSw)
        var Ry = Math.max(1.0, cy - halfSw)

        startDeg = ((startDeg || 0) % 360 + 360) % 360
        var rawSweep = sweepDeg !== undefined ? sweepDeg : 360.0
        if (rawSweep <= 0.001) return ""
        sweepDeg = Math.max(0.1, Math.min(360.0, rawSweep))
        var r = ratio || 0.0
        if (r > 1.0) r = r / 100.0
        ratio = Math.max(0.0, Math.min(0.99, r))

        var rx = Rx * ratio
        var ry = Ry * ratio

        // 3.1 Círculo completo / Dona cerrada (sweep >= 360°)
        if (sweepDeg >= 359.99) {
            if (ratio <= 0.001) {
                // Círculo sólido completo (2 arcos de 180°)
                return "M " + cx + " " + (cy - Ry) +
                       " A " + Rx + " " + Ry + " 0 1 1 " + cx + " " + (cy + Ry) +
                       " A " + Rx + " " + Ry + " 0 1 1 " + cx + " " + (cy - Ry) + " Z"
            } else {
                // Dona completa (Contorno exterior en sentido horario + agujero interior antihorario)
                return "M " + cx + " " + (cy - Ry) +
                       " A " + Rx + " " + Ry + " 0 1 1 " + cx + " " + (cy + Ry) +
                       " A " + Rx + " " + Ry + " 0 1 1 " + cx + " " + (cy - Ry) + " Z " +
                       "M " + cx + " " + (cy - ry) +
                       " A " + rx + " " + ry + " 0 1 0 " + cx + " " + (cy + ry) +
                       " A " + rx + " " + ry + " 0 1 0 " + cx + " " + (cy - ry) + " Z"
            }
        }

        // 3.2 Arco parcial: convención Figma 0° arranca a las 12:00 (-90° en coordenadas estándar)
        var a1 = (startDeg - 90.0) * (Math.PI / 180.0)
        var a2 = (startDeg - 90.0 + sweepDeg) * (Math.PI / 180.0)

        var p1x = cx + Rx * Math.cos(a1), p1y = cy + Ry * Math.sin(a1)
        var p2x = cx + Rx * Math.cos(a2), p2y = cy + Ry * Math.sin(a2)
        var largeArc = sweepDeg > 180.0 ? 1 : 0

        if (ratio <= 0.001) {
            // Sector de tarta / Pacman (conecta los extremos al centro)
            return "M " + cx + " " + cy +
                   " L " + p1x.toFixed(2) + " " + p1y.toFixed(2) +
                   " A " + Rx.toFixed(2) + " " + Ry.toFixed(2) + " 0 " + largeArc + " 1 " + p2x.toFixed(2) + " " + p2y.toFixed(2) +
                   " Z"
        } else {
            // Banda circular / Segmento de anillo (conecta arco exterior con arco interior)
            var q1x = cx + rx * Math.cos(a1), q1y = cy + ry * Math.sin(a1)
            var q2x = cx + rx * Math.cos(a2), q2y = cy + ry * Math.sin(a2)

            return "M " + p1x.toFixed(2) + " " + p1y.toFixed(2) +
                   " A " + Rx.toFixed(2) + " " + Ry.toFixed(2) + " 0 " + largeArc + " 1 " + p2x.toFixed(2) + " " + p2y.toFixed(2) +
                   " L " + q2x.toFixed(2) + " " + q2y.toFixed(2) +
                   " A " + rx.toFixed(2) + " " + ry.toFixed(2) + " 0 " + largeArc + " 0 " + q1x.toFixed(2) + " " + q1y.toFixed(2) +
                   " Z"
        }
    }
}
