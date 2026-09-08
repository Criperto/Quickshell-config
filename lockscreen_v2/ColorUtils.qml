pragma Singleton
import QtQuick
import quickshell 1.0

// ─────────────────────────────────────────────────────────────────────────────
// ColorUtils — Singleton de resolución de colores semánticos Pywal/Theme
// Centraliza la lógica de conversión: colorKey (string) → color QML.
// Elimina la duplicación entre EditorState.resolvedTextColor y
// EditableShape.objFillColor.
// ─────────────────────────────────────────────────────────────────────────────
QtObject {

    // ── Resolución base (sin alpha) ──────────────────────────────────────────
    function resolveColor(choice) {
        if (choice === "accent")     return Theme.accent
        if (choice === "text")       return Theme.text
        if (choice === "background") return Theme.background
        if (choice === "surface")    return Theme.surface
        if (choice === "color1")     return Theme.color1
        if (choice === "color2")     return Theme.color2
        if (choice === "color3")     return Theme.color3
        if (choice === "color4")     return Theme.color4
        if (choice === "color5")     return Theme.color5
        if (choice === "color6")     return Theme.color6
        if (choice === "color7")     return Theme.color7
        if (choice === "color8")     return Theme.color8
        if (choice === "color9")     return Theme.color9
        if (choice === "color10")    return Theme.color10
        if (choice === "color11")    return Theme.color11
        if (choice === "color12")    return Theme.color12
        if (choice === "color13")    return Theme.color13
        if (choice === "color14")    return Theme.color14
        if (choice === "color15")    return Theme.color15
        if (choice === "white")      return "#ffffff"
        if (choice === "black")      return "#000000"
        return Theme.text
    }

    // ── Resolución con alpha (fills de shapes y sombras) ─────────────────────
    function resolveColorWithAlpha(choice, alpha) {
        if (choice === "white")  return Qt.rgba(1, 1, 1, alpha)
        if (choice === "black")  return Qt.rgba(0, 0, 0, alpha)
        var base = resolveColor(choice)
        return Qt.hsva(base.hsvHue, base.hsvSaturation, base.hsvValue, alpha)
    }

    // ── Utilidad: hex RGB → {h, s, v} ────────────────────────────────────────
    function hexToHsv(hexStr) {
        var clean = hexStr.trim()
        if (clean.charAt(0) !== "#") clean = "#" + clean
        if (!/^#[0-9A-Fa-f]{6}$/.test(clean)) return null
        var r = parseInt(clean.substring(1, 3), 16) / 255.0
        var g = parseInt(clean.substring(3, 5), 16) / 255.0
        var b = parseInt(clean.substring(5, 7), 16) / 255.0
        var max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min
        var h = 0, s = (max === 0 ? 0 : d / max), v = max
        if (max !== min) {
            if (max === r)      h = (g - b) / d + (g < b ? 6 : 0)
            else if (max === g) h = (b - r) / d + 2
            else                h = (r - g) / d + 4
            h /= 6
        }
        return { h: h, s: s, v: v }
    }

    // ── Utilidad: {h, s, v} → hex string ─────────────────────────────────────
    function hsvToHex(h, s, v) {
        var c = Qt.hsva(h, s, v, 1.0)
        var r = Math.round(c.r * 255).toString(16).padStart(2, "0")
        var g = Math.round(c.g * 255).toString(16).padStart(2, "0")
        var b = Math.round(c.b * 255).toString(16).padStart(2, "0")
        return "#" + r + g + b
    }
}
