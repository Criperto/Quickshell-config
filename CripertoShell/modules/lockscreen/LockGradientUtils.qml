pragma Singleton
import QtQuick
import CripertoShell 1.0

QtObject {
    id: root

    function isArrayLike(v) {
        return Boolean(v && typeof v === "object" && typeof v.length === "number")
    }

    function typeToInt(gradType) {
        if (gradType === "radial") return 1
        if (gradType === "angular") return 2
        if (gradType === "diamond") return 3
        return 0
    }

    function computePerpendicularP2(p0x, p0y, p1x, p1y, width, height) {
        var w = Math.max(1.0, Number(width) || 1.0)
        var h = Math.max(1.0, Number(height) || 1.0)
        var dxPx = (p1x - p0x) * w
        var dyPx = (p1y - p0y) * h
        var len = Math.hypot(dxPx, dyPx)
        if (len < 1e-4) {
            return { x: p0x + 0.5, y: p0y }
        }
        return {
            x: p0x + (-dyPx) / w,
            y: p0y + dxPx / h
        }
    }

    function createDefaultGradient(colorChoiceA, colorChoiceB, enabled, gradType) {
        var t = gradType || "linear"
        var isCentered = (t === "radial" || t === "angular" || t === "diamond")
        return {
            enabled: Boolean(enabled),
            type: t,
            p0x: 0.5,
            p0y: isCentered ? 0.5 : 0.0,
            p1x: isCentered ? 0.95 : 0.5,
            p1y: isCentered ? 0.5 : 1.0,
            p2x: isCentered ? 0.5 : 1.0,
            p2y: isCentered ? 0.95 : 0.0,
            stops: [
                {
                    pos: 0.0,
                    colorChoice: colorChoiceA || "accent",
                    isCustom: false,
                    hex: "#3b82f6",
                    alpha: 1.0
                },
                {
                    pos: 1.0,
                    colorChoice: colorChoiceB || "color4",
                    isCustom: false,
                    hex: "#a855f7",
                    alpha: 1.0
                }
            ]
        }
    }

    function _sanitizeStop(stop, fallbackChoice, fallbackPos) {
        var s = stop || {}
        var p = Number(s.pos)
        if (isNaN(p)) p = fallbackPos
        p = Math.max(0.0, Math.min(1.0, p))
        var a = (s.alpha !== undefined && s.alpha !== null) ? Number(s.alpha) : 1.0
        if (isNaN(a)) a = 1.0
        a = Math.max(0.0, Math.min(1.0, a))
        var hex = (s.hex && typeof s.hex === "string" && s.hex.trim() !== "") ? s.hex.trim() : "#ffffff"
        if (hex.charAt(0) !== "#") hex = "#" + hex
        return {
            pos: p,
            colorChoice: (s.colorChoice && typeof s.colorChoice === "string") ? s.colorChoice : (fallbackChoice || "accent"),
            isCustom: Boolean(s.isCustom),
            hex: hex,
            alpha: a
        }
    }

    function sanitize(grad, fallbackChoiceA, fallbackChoiceB) {
        if (!grad || typeof grad !== "object") {
            return createDefaultGradient(fallbackChoiceA, fallbackChoiceB, false, "linear")
        }
        var t = (grad.type === "radial" || grad.type === "angular" || grad.type === "diamond") ? grad.type : "linear"
        var p0x = Number(grad.p0x); if (isNaN(p0x)) p0x = 0.5
        var p0y = Number(grad.p0y); if (isNaN(p0y)) p0y = 0.0
        var p1x = Number(grad.p1x); if (isNaN(p1x)) p1x = 0.5
        var p1y = Number(grad.p1y); if (isNaN(p1y)) p1y = 1.0
        var p2x = Number(grad.p2x)
        var p2y = Number(grad.p2y)
        if (isNaN(p2x) || isNaN(p2y)) {
            var perp = computePerpendicularP2(p0x, p0y, p1x, p1y, 1.0, 1.0)
            p2x = perp.x
            p2y = perp.y
        }

        var rawStops = isArrayLike(grad.stops) ? grad.stops : []
        var cleanStops = []
        for (var i = 0; i < Math.min(rawStops.length, 8); i++) {
            cleanStops.push(_sanitizeStop(rawStops[i], i === 0 ? (fallbackChoiceA || "accent") : (fallbackChoiceB || "color4"), i === 0 ? 0.0 : 1.0))
        }
        if (cleanStops.length === 0) {
            cleanStops.push(_sanitizeStop(null, fallbackChoiceA || "accent", 0.0))
            cleanStops.push(_sanitizeStop(null, fallbackChoiceB || "color4", 1.0))
        } else if (cleanStops.length === 1) {
            var only = cleanStops[0]
            cleanStops.push({
                pos: only.pos < 0.5 ? 1.0 : 0.0,
                colorChoice: fallbackChoiceB || only.colorChoice,
                isCustom: only.isCustom,
                hex: only.hex,
                alpha: only.alpha
            })
        }
        cleanStops.sort(function(a, b) { return a.pos - b.pos })

        return {
            enabled: Boolean(grad.enabled),
            type: t,
            p0x: p0x,
            p0y: p0y,
            p1x: p1x,
            p1y: p1y,
            p2x: p2x,
            p2y: p2y,
            stops: cleanStops
        }
    }

    function clone(grad, fallbackChoiceA, fallbackChoiceB) {
        return sanitize(grad, fallbackChoiceA, fallbackChoiceB)
    }

    function _rotPt90(px, py, width, height) {
        var w = Math.max(1.0, Number(width) || 1.0)
        var h = Math.max(1.0, Number(height) || 1.0)
        var dx = (px - 0.5) * w
        var dy = (py - 0.5) * h
        return {
            x: 0.5 + (-dy) / w,
            y: 0.5 + dx / h
        }
    }

    function rotate90(grad, width, height) {
        var g = clone(grad)
        var r0 = _rotPt90(g.p0x, g.p0y, width, height)
        var r1 = _rotPt90(g.p1x, g.p1y, width, height)
        var r2 = _rotPt90(g.p2x, g.p2y, width, height)
        g.p0x = r0.x; g.p0y = r0.y
        g.p1x = r1.x; g.p1y = r1.y
        g.p2x = r2.x; g.p2y = r2.y
        return g
    }

    function reverseStops(grad) {
        var g = clone(grad)
        for (var i = 0; i < g.stops.length; i++) {
            g.stops[i].pos = Math.round((1.0 - g.stops[i].pos) * 1000) / 1000
        }
        g.stops.sort(function(a, b) { return a.pos - b.pos })
        return g
    }

    function resolveStopColor(stop) {
        if (!stop) return Qt.rgba(1, 1, 1, 1)
        var alpha = (stop.alpha !== undefined && stop.alpha !== null) ? Math.max(0.0, Math.min(1.0, Number(stop.alpha))) : 1.0
        if (stop.isCustom) {
            var baseCol = ColorUtils.parseAnyColor(stop.hex || "#ffffff")
            return Qt.rgba(baseCol.r, baseCol.g, baseCol.b, baseCol.a * alpha)
        }
        return ColorUtils.resolveColorWithAlpha(stop.colorChoice || "accent", alpha)
    }

    function colorToVec4(col) {
        var c = Qt.color(col)
        return Qt.vector4d(c.r, c.g, c.b, c.a)
    }

    function stopHexDisplay(stop) {
        var c = resolveStopColor(stop)
        var r = Math.round(c.r * 255).toString(16).padStart(2, "0")
        var g = Math.round(c.g * 255).toString(16).padStart(2, "0")
        var b = Math.round(c.b * 255).toString(16).padStart(2, "0")
        return "#" + r + g + b
    }

    function packUniforms(grad) {
        var g = sanitize(grad)
        var stops = g.stops
        var cnt = Math.max(2, Math.min(8, stops.length))
        var pos = []
        var cols = []
        for (var i = 0; i < 8; i++) {
            var st = stops[Math.min(i, cnt - 1)]
            pos.push(st.pos)
            cols.push(colorToVec4(resolveStopColor(st)))
        }
        return {
            gradType: typeToInt(g.type),
            stopCount: cnt,
            p0: Qt.vector2d(g.p0x, g.p0y),
            p1: Qt.vector2d(g.p1x, g.p1y),
            p2: Qt.vector2d(g.p2x, g.p2y),
            pos03: Qt.vector4d(pos[0], pos[1], pos[2], pos[3]),
            pos47: Qt.vector4d(pos[4], pos[5], pos[6], pos[7]),
            c0: cols[0], c1: cols[1], c2: cols[2], c3: cols[3],
            c4: cols[4], c5: cols[5], c6: cols[6], c7: cols[7]
        }
    }
}
