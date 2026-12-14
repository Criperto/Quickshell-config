pragma Singleton
import Quickshell
import CripertoShell 1.0
import QtQuick
import Quickshell.Io

Singleton {
    // Home del usuario actual (sin slash final)
    readonly property string homeDir: Quickshell.env("HOME")

    FileView {
        id: pywalFile
        path: homeDir + "/.cache/wal/colors.json"
        preload: true
        watchChanges: true
        printErrors: false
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

    // Ruta de íconos (punto único de cambio)
    readonly property string iconsPath: Qt.resolvedUrl("../icons/").toString()

    // Colores especiales
    readonly property var _special: (pywal && pywal.special) ? pywal.special : null
    readonly property var _colors:  (pywal && pywal.colors)  ? pywal.colors  : null

    property color background: (_special && _special.background) ? _special.background : "#000000"
    property color foreground: (_special && _special.foreground) ? _special.foreground : "#ffffff"
    property color cursor:     (_special && _special.cursor)     ? _special.cursor     : "#ffffff"

    // Paleta completa de 16 colores
    property color color0:  (_colors && _colors.color0)  ? _colors.color0  : "#000000"
    property color color1:  (_colors && _colors.color1)  ? _colors.color1  : "#ff0000"
    property color color2:  (_colors && _colors.color2)  ? _colors.color2  : "#00ff00"
    property color color3:  (_colors && _colors.color3)  ? _colors.color3  : "#ffff00"
    property color color4:  (_colors && _colors.color4)  ? _colors.color4  : "#0000ff"
    property color color5:  (_colors && _colors.color5)  ? _colors.color5  : "#ff00ff"
    property color color6:  (_colors && _colors.color6)  ? _colors.color6  : "#00ffff"
    property color color7:  (_colors && _colors.color7)  ? _colors.color7  : "#ffffff"
    property color color8:  (_colors && _colors.color8)  ? _colors.color8  : "#808080"
    property color color9:  (_colors && _colors.color9)  ? _colors.color9  : "#ff8080"
    property color color10: (_colors && _colors.color10) ? _colors.color10 : "#80ff80"
    property color color11: (_colors && _colors.color11) ? _colors.color11 : "#ffff80"
    property color color12: (_colors && _colors.color12) ? _colors.color12 : "#8080ff"
    property color color13: (_colors && _colors.color13) ? _colors.color13 : "#ff80ff"
    property color color14: (_colors && _colors.color14) ? _colors.color14 : "#80ffff"
    property color color15: (_colors && _colors.color15) ? _colors.color15 : "#ffffff"

    // Detecta si el tema cargado es oscuro o claro
    readonly property bool isDark: relLuminance(background) < 0.5
    readonly property string resolvedScheme: (pywal && pywal.resolved_scheme) ? String(pywal.resolved_scheme) : ""

    // Aliases semánticos
    // Usá estos en los componentes en vez de color1/color2/etc. directamente.
    // Si el esquema pywal cambia, solo ajustás acá.
    readonly property color accent:  color1   // color destacado / acento principal
    readonly property color primary: accent   // alias semántico de compatibilidad
    readonly property color success: color2   // conectado, activo, positivo
    readonly property color warning: color3   // advertencia, workspace inactivo con ventanas
    readonly property color danger: {
        var h = accent.hsvHue >= 0 ? accent.hsvHue : 0.0
        var s = accent.hsvSaturation
        var nearRed = (s > 0.25) && (h <= 0.06 || h >= 0.94)
        var base = isDark ? Qt.rgba(0.937, 0.325, 0.314, 1.0) : Qt.rgba(0.827, 0.184, 0.184, 1.0)
        if (!nearRed)
            return base
        var harmonized = isDark ? Qt.rgba(0.957, 0.247, 0.369, 1.0) : Qt.rgba(0.745, 0.071, 0.235, 1.0)
        var dist = Math.abs(harmonized.r - accent.r) + Math.abs(harmonized.g - accent.g) + Math.abs(harmonized.b - accent.b)
        if (dist < 0.15)
            return isDark ? Qt.rgba(1.0, 0.302, 0.427, 1.0) : Qt.rgba(0.624, 0.071, 0.224, 1.0)
        return harmonized
    }
    readonly property color recording:     "#eb3b3b"
    readonly property color paused:        "#f5b82e"
    readonly property color privacyCamMic: "#3ddc84"
    readonly property color privacySsh:    "#ff8c00"
    readonly property color muted:   Qt.rgba(text.r, text.g, text.b, 0.6) // texto secundario, placeholders
    readonly property color text:    color15  // texto principal
    readonly property color surface: color0   // fondo de tarjetas / paneles

    // Superficies y bordes (seguros para temas claros y oscuros)
    readonly property color surfaceBase:   surface
    readonly property color surfaceRaised: elevatedSurface(surface, 0.06, -0.04, panelOpacity)
    readonly property color surfaceCard:   elevatedSurface(surface, 0.12, -0.08, 1.0)
    readonly property color surfaceInput:  elevatedSurface(surface, -0.04, -0.05, 0.75)
    readonly property color borderSubtle:  Qt.rgba(text.r, text.g, text.b, 0.08)
    readonly property color borderDefault: Qt.rgba(text.r, text.g, text.b, 0.12)
    readonly property color borderFocus:   accent

    // Radios y espaciado
    readonly property int radiusSm:   6
    readonly property int radiusMd:   10
    readonly property int radiusLg:   16
    readonly property int radiusPill: 999
    readonly property int spaceXs:    4
    readonly property int spaceSm:    8
    readonly property int spaceMd:    12
    readonly property int spaceLg:    16
    readonly property int spaceXl:    24

    // Helpers interactivos y constantes de movimiento
    readonly property real accentRest:      0.24
    readonly property real accentHover:     0.38
    readonly property real accentPress:     0.54
    readonly property real ghostHover:      0.08
    readonly property real ghostPress:      0.14
    readonly property real disabledOpacity: 0.45
    readonly property real springStiffness: 8.5
    readonly property real springDamping:   0.90
    readonly property real springMass:      0.48
    readonly property int animFast:         120
    readonly property int animNormal:       180

    function tint(c, a) {
        if (!c) return Qt.rgba(0, 0, 0, a !== undefined ? a : 1.0)
        return Qt.rgba(c.r, c.g, c.b, a)
    }

    // Tipografía
    // Cambiá acá para migrar fuentes globalmente (ej. de "Google Sans" a "Google Sans").
    readonly property string fontFamily:          FontConfig.fontFamily
    readonly property string fontFamilyDisplay:   FontConfig.fontFamilyDisplay
    readonly property string fontFamilyRounded:   FontConfig.fontFamilyRounded
    readonly property string fontFamilyMonospace: FontConfig.systemMonospaceFontFamily

    readonly property real fontSizeScale:         FontConfig.fontSizeScale

    readonly property real fontSizeBadge:         Math.round(8  * fontSizeScale)
    readonly property real fontSizeCaption:       Math.round(9  * fontSizeScale)
    readonly property real fontSizeSmall:         Math.round(10 * fontSizeScale)
    readonly property real fontSizeBodySecondary: Math.round(11 * fontSizeScale)
    readonly property real fontSizeBody:          Math.round(12 * fontSizeScale)
    readonly property real fontSizeSubheading:    Math.round(13 * fontSizeScale)
    readonly property real fontSizeTitle:         Math.round(14 * fontSizeScale)
    readonly property real fontSizeTitleLarge:    Math.round(16 * fontSizeScale)
    readonly property real fontSizeHeader:        Math.round(18 * fontSizeScale)
    readonly property real fontSizeDisplay:       Math.round(22 * fontSizeScale)

    // Ajustes Generales de Interfaz (GeneralConfig & HyprlandConfig)
    readonly property bool animationsEnabled:   HyprlandConfig.animationsEnabled && !GamemodeService.gamemodeActive
    readonly property real panelOpacity:        GeneralConfig.panelOpacity / 100.0
    readonly property bool hideScrollbars:      GeneralConfig.hideScrollbars

    // Detección de Pantalla Táctil (0 forks via /proc/bus/input/devices)
    FileView {
        id: inputDevicesFile
        path: "/proc/bus/input/devices"
        preload: true
        watchChanges: false
    }

    readonly property bool hasTouchscreen: {
        if (Quickshell.env("QS_TOUCH_MODE") === "1") return true
        var raw = inputDevicesFile.text()
        if (!raw) return false
        var blocks = raw.split("\n\n")
        for (var i = 0; i < blocks.length; i++) {
            var b = blocks[i]
            // INPUT_PROP_DIRECT (bit 1 = 0x2) identifica pantallas táctiles directas
            var mProp = b.match(/B:\s*PROP=([0-9a-fA-F]+)/)
            if (mProp && (parseInt(mProp[1], 16) & 0x2) !== 0) {
                return true
            }
        }
        return false
    }

    // Helper functions for adaptive text color (WCAG Luminance)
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

    // Ensures a foreground color achieves at least `minRatio` contrast on `bg`.
    // Returns `fg` unchanged when already legible; otherwise blends toward `textOn(bg)`.
    function readableOn(fg, bg, minRatio) {
        var target = (minRatio !== undefined) ? minRatio : 4.5
        if (contrastRatio(fg, bg) >= target)
            return fg
        var anchor = textOn(bg)
        for (var i = 1; i <= 10; i++) {
            var t = i / 10.0
            var candidate = Qt.rgba(
                fg.r + (anchor.r - fg.r) * t,
                fg.g + (anchor.g - fg.g) * t,
                fg.b + (anchor.b - fg.b) * t,
                fg.a
            )
            if (contrastRatio(candidate, bg) >= target)
                return candidate
        }
        return anchor
    }

    // Shifts a surface color cleanly for dark (lighten) or light (darken) themes.
    function elevatedSurface(base, darkDelta, lightDelta, alpha) {
        var dDark = (darkDelta !== undefined) ? darkDelta : 0.14
        var dLight = (lightDelta !== undefined) ? lightDelta : -0.09
        var v = isDark
            ? Math.max(0.0, Math.min(1.0, base.hsvValue + dDark))
            : Math.max(0.0, Math.min(1.0, base.hsvValue + dLight))
        var a = (alpha !== undefined) ? alpha : base.a
        var h = base.hsvHue < 0 ? 0.0 : base.hsvHue
        return Qt.hsva(h, Math.min(1.0, base.hsvSaturation), v, a)
    }

    function getBtDeviceIcon(device) { return DeviceIconResolver.getBtDeviceIcon(device); }
    function getUsbDeviceIcon(props) { return DeviceIconResolver.getUsbDeviceIcon(props); }

    Component.onDestruction: {
        pywalDebounceTimer.stop()
    }
}
