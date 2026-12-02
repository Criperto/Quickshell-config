pragma Singleton
import QtQuick
import CripertoShell 1.0

// ColorUtils — Singleton de resolución de colores semánticos Pywal/Theme
// Centraliza la lógica de conversión: colorKey (string) → color QML.
// Elimina la duplicación entre EditorState.resolvedTextColor y
// EditableShape.objFillColor.
QtObject {

    /**
     * Resuelve un identificador de color semántico (e.g. 'accent', 'color15')
     * a su correspondiente valor de color QML desde Theme.
     * @param {string} choice - Clave semántica del color.
     * @returns {color} Color QML resuelto.
     */
    function resolveColor(choice) {
        if (choice === "accent")     return Theme.accent
        if (choice === "mediaAccent") return (typeof LockEnv !== "undefined" && LockEnv.mediaAccent) ? LockEnv.mediaAccent : Theme.accent
        if (choice === "text")       return Theme.text
        if (choice === "muted")      return Theme.muted
        if (choice === "subtext")    return (Theme.subtext !== undefined) ? Theme.subtext : Theme.muted
        if (choice === "background") return Theme.background
        if (choice === "surface")    return Theme.surface
        if (choice === "border")     return (Theme.border !== undefined) ? Theme.border : Theme.muted
        if (choice === "warning")    return Theme.warning
        if (choice === "danger")     return Theme.danger
        if (choice === "success")    return (Theme.success !== undefined) ? Theme.success : Theme.accent
        if (choice === "color0")     return Theme.color0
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

    /**
     * Resuelve un color semántico aplicando un nivel de opacidad (alpha) específico.
     * @param {string} choice - Clave semántica del color.
     * @param {real} alpha - Nivel de opacidad entre 0.0 y 1.0.
     * @returns {color} Color QML resultante con el canal alpha aplicado.
     */
    function resolveColorWithAlpha(choice, alpha) {
        var safeAlpha = Math.max(0.0, Math.min(1.0, alpha !== undefined ? alpha : 1.0))
        if (choice === "white")  return Qt.rgba(1, 1, 1, safeAlpha)
        if (choice === "black")  return Qt.rgba(0, 0, 0, safeAlpha)
        var base = resolveColor(choice)
        return Qt.hsva(base.hsvHue, base.hsvSaturation, base.hsvValue, safeAlpha)
    }

    /**
     * Resuelve un color personalizado definido por valores HSV o cadena Hexadecimal.
     * @param {string} [customHex] - Cadena hexadecimal (e.g. '#ff5500').
     * @param {real} [customHue] - Tono HSV normalizado [0.0, 1.0].
     * @param {real} [customSat] - Saturación HSV [0.0, 1.0].
     * @param {real} [customVal] - Brillo HSV [0.0, 1.0].
     * @returns {color} Color QML resuelto.
     */
    function resolveCustomColor(customHex, customHue, customSat, customVal) {
        if (customHue !== undefined && customSat !== undefined && customVal !== undefined &&
            !isNaN(customHue) && !isNaN(customSat) && !isNaN(customVal)) {
            return Qt.hsva(customHue, customSat, customVal, 1.0)
        }
        if (customHex && typeof customHex === "string" && customHex.trim() !== "") {
            var hex = customHex.trim()
            return hex.charAt(0) === "#" ? hex : "#" + hex
        }
        return Theme.text
    }

    /**
     * Convierte una cadena RGB hexadecimal en sus componentes HSV normalizados [0.0, 1.0].
     * @param {string} hexStr - Cadena hexadecimal (e.g. '#ffffff' o 'ffffff').
     * @returns {object|null} Objeto {h, s, v} con valores flotantes o null si la cadena es inválida.
     */
    function hexToHsv(hexStr) {
        if (!hexStr || typeof hexStr !== "string") return null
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

    /**
     * Convierte componentes HSV normalizados [0.0, 1.0] a una cadena RGB hexadecimal '#rrggbb'.
     * @param {real} h - Tono HSV [0.0, 1.0].
     * @param {real} s - Saturación HSV [0.0, 1.0].
     * @param {real} v - Brillo HSV [0.0, 1.0].
     * @returns {string} Cadena hexadecimal en formato '#rrggbb'.
     */
    function hsvToHex(h, s, v) {
        var c = Qt.hsva(h || 0, s || 0, v !== undefined ? v : 1, 1.0)
        var r = Math.round(c.r * 255).toString(16).padStart(2, "0")
        var g = Math.round(c.g * 255).toString(16).padStart(2, "0")
        var b = Math.round(c.b * 255).toString(16).padStart(2, "0")
        return "#" + r + g + b
    }

    /**
     * Resuelve cualquier representación de color: clave semántica ('accent', 'text'),
     * cadena hexadecimal ('#ff0055', 'ff0055') o función de color Qt ('rgba(...)').
     * @param {string|color} str - Cadena o color a parsear.
     * @returns {color} Color QML resuelto.
     */
    function parseAnyColor(str) {
        if (!str) return Theme.text
        if (typeof str === "object" && str.r !== undefined) return str
        if (typeof str !== "string") return Theme.text
        var s = str.trim()
        if (s === "") return Theme.text
        if (s.startsWith("#") || s.startsWith("rgb") || s.startsWith("hsv")) {
            return Qt.color(s)
        }
        if (/^[0-9A-Fa-f]{6}$/.test(s) || /^[0-9A-Fa-f]{8}$/.test(s)) {
            return Qt.color("#" + s)
        }
        return resolveColor(s)
    }

    /**
     * Interpola suavemente entre dos colores en espacio RGBA.
     * @param {color|string} colA - Color inicial (factor 0.0).
     * @param {color|string} colB - Color final (factor 1.0).
     * @param {real} factor - Factor de mezcla [0.0, 1.0].
     * @returns {color} Color QML interpolado.
     */
    function interpolateColor(colA, colB, factor) {
        var cA = parseAnyColor(colA)
        var cB = parseAnyColor(colB)
        var f = Math.max(0.0, Math.min(1.0, factor !== undefined ? factor : 0.0))
        return Qt.rgba(
            cA.r + (cB.r - cA.r) * f,
            cA.g + (cB.g - cA.g) * f,
            cA.b + (cB.b - cA.b) * f,
            cA.a + (cB.a - cA.a) * f
        )
    }

    /**
     * Devuelve el color con un canal alpha específico [0.0, 1.0].
     */
    function withAlpha(col, a) {
        var c = parseAnyColor(col)
        var numA = Number(a)
        var na = (a !== undefined && !isNaN(numA)) ? Math.max(0.0, Math.min(1.0, numA)) : c.a
        return Qt.rgba(c.r, c.g, c.b, na)
    }

    /**
     * Aclara un color mezclándolo hacia blanco en proporción [0.0, 1.0].
     */
    function lightenColor(col, amount) {
        var c = parseAnyColor(col)
        var amt = Math.max(0.0, Math.min(1.0, Number(amount) || 0.0))
        return interpolateColor(c, "#ffffff", amt)
    }

    /**
     * Oscurece un color mezclándolo hacia negro en proporción [0.0, 1.0].
     */
    function darkenColor(col, amount) {
        var c = parseAnyColor(col)
        var amt = Math.max(0.0, Math.min(1.0, Number(amount) || 0.0))
        return interpolateColor(c, "#000000", amt)
    }
}
