// ─────────────────────────────────────────────────────────────────────────────
// MediaColors.qml  —  Singleton: color de acento extraído de la portada.
// Escrito por el extractor en MainPanel (siempre activo), leído por el applet.
// Provee también helpers WCAG para elegir texto negro/blanco sobre el accent.
// ─────────────────────────────────────────────────────────────────────────────
pragma Singleton
import QtQuick
import CripertoShell 1.0

QtObject {
    id: root

    // Color de acento derivado del color dominante de la portada.
    // Empieza con un valor neutro; se actualiza en cuanto hay portada.
    property color accentColor: "white"

    // Umbral de luminancia relativa WCAG. 0.179 ≈ √(1·0): punto donde el
    // contraste con blanco y con negro se iguala. Subir = más negro,
    // bajar = más blanco.
    property real lumThreshold: 0.179

    // sRGB → linear (componente). Qt entrega r/g/b ya en 0..1.
    function _toLinear(c) {
        return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)
    }

    // Luminancia relativa WCAG (0..1).
    function relLuminance(c) {
        return 0.2126 * _toLinear(c.r)
             + 0.7152 * _toLinear(c.g)
             + 0.0722 * _toLinear(c.b)
    }

    // Texto/icono adaptativo sobre un fondo dado.
    function textOn(bg) {
        return relLuminance(bg) > lumThreshold ? "#000000" : "#ffffff"
    }

    // Atajo: texto adaptativo sobre el accentColor actual.
    readonly property color adaptiveOnAccent: textOn(accentColor)
}
