pragma Singleton
import Quickshell
import quickshell 1.0
import QtQuick
import Quickshell.Io

Singleton {
    // ── Home del usuario actual (sin slash final) ─────────────────────────────
    readonly property string homeDir: Quickshell.env("HOME")

    FileView {
        id: pywalFile
        path: homeDir + "/.cache/wal/colors.json"
        watchChanges: true
        onFileChanged: pywalDebounceTimer.restart()
    }

    Timer {
        id: pywalDebounceTimer
        interval: 150
        repeat: false
        onTriggered: pywalFile.reload()
    }

    property var pywal: {
        try {
            var rawText = pywalFile.text()
            return (rawText && rawText.trim() !== "") ? JSON.parse(rawText) : null
        } catch(e) {
            return null
        }
    }

    // ── Ruta de íconos (punto único de cambio) ────────────────────────────────
    readonly property string iconsPath: "file://" + homeDir + "/.config/quickshell/icons/"

    // ── Colores especiales ────────────────────────────────────────────────────
    property color background: pywal ? pywal.special.background : "#000000"
    property color foreground: pywal ? pywal.special.foreground : "#ffffff"
    property color cursor:     pywal ? pywal.special.cursor     : "#ffffff"

    // ── Paleta completa de 16 colores ─────────────────────────────────────────
    property color color0:  pywal ? pywal.colors.color0  : "#000000"
    property color color1:  pywal ? pywal.colors.color1  : "#ff0000"
    property color color2:  pywal ? pywal.colors.color2  : "#00ff00"
    property color color3:  pywal ? pywal.colors.color3  : "#ffff00"
    property color color4:  pywal ? pywal.colors.color4  : "#0000ff"
    property color color5:  pywal ? pywal.colors.color5  : "#ff00ff"
    property color color6:  pywal ? pywal.colors.color6  : "#00ffff"
    property color color7:  pywal ? pywal.colors.color7  : "#ffffff"
    property color color8:  pywal ? pywal.colors.color8  : "#808080"
    property color color9:  pywal ? pywal.colors.color9  : "#ff8080"
    property color color10: pywal ? pywal.colors.color10 : "#80ff80"
    property color color11: pywal ? pywal.colors.color11 : "#ffff80"
    property color color12: pywal ? pywal.colors.color12 : "#8080ff"
    property color color13: pywal ? pywal.colors.color13 : "#ff80ff"
    property color color14: pywal ? pywal.colors.color14 : "#80ffff"
    property color color15: pywal ? pywal.colors.color15 : "#ffffff"

    // Detecta si el tema cargado es oscuro o claro
    readonly property bool isDark: relLuminance(background) < 0.5

    // ── Aliases semánticos ────────────────────────────────────────────────────
    // Usá estos en los componentes en vez de color1/color2/etc. directamente.
    // Si el esquema pywal cambia, solo ajustás acá.
    readonly property color accent:  color1   // color destacado / acento principal
    readonly property color success: color2   // conectado, activo, positivo
    readonly property color warning: color3   // advertencia, workspace inactivo con ventanas
    readonly property color danger:  color1   // peligro / error / delete
    readonly property color muted:   Qt.rgba(text.r, text.g, text.b, 0.6) // texto secundario, placeholders
    readonly property color text:    color15  // texto principal
    readonly property color surface: color0   // fondo de tarjetas / paneles

    // ── Tipografía ────────────────────────────────────────────────────────────
    // Cambiá acá para migrar fuentes globalmente (ej. de "Google Sans" a "Google Sans").
    readonly property string fontFamily:          FontConfig.fontFamily
    readonly property string fontFamilyDisplay:   FontConfig.fontFamilyDisplay
    readonly property string fontFamilyRounded:   FontConfig.fontFamilyRounded
    readonly property string fontFamilyMonospace: FontConfig.systemMonospaceFontFamily

    // ── Ajustes Generales de Interfaz (GeneralConfig & HyprlandConfig) ─────────
    readonly property bool animationsEnabled:   HyprlandConfig.animationsEnabled && !GamemodeService.gamemodeActive
    readonly property real panelOpacity:        GeneralConfig.panelOpacity / 100.0
    readonly property bool hideScrollbars:      GeneralConfig.hideScrollbars

    // ── Helper functions for adaptive text color (WCAG Luminance) ─────────────
    // Converts sRGB component (0..1) to linear space.
    function _toLinear(c) {
        return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)
    }

    // Calculates relative luminance (0..1) based on WCAG standard.
    function relLuminance(c) {
        return 0.2126 * _toLinear(c.r)
             + 0.7152 * _toLinear(c.g)
             + 0.0722 * _toLinear(c.b)
    }

    // Calculates contrast ratio between two colors based on WCAG standard.
    function contrastRatio(c1, c2) {
        var l1 = relLuminance(c1)
        var l2 = relLuminance(c2)
        return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05)
    }

    // Returns a contrasting text color (theme colors) for a given background color.
    function textOn(bg) {
        return contrastRatio(bg, color15) > contrastRatio(bg, color0) ? color15 : color0
    }
}
// ln -sf ~/.config/quickshell/Theme.qml ~/.config/quickshell/nueva_subcarpeta/Theme.qml
//ln -sf ../Theme.qml Theme.qml
