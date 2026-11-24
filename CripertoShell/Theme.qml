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
    readonly property string iconsPath: "file://" + homeDir + "/.config/quickshell/CripertoShell/icons/"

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
    readonly property color danger:  color1   // peligro / error / delete
    readonly property color muted:   Qt.rgba(text.r, text.g, text.b, 0.6) // texto secundario, placeholders
    readonly property color text:    color15  // texto principal
    readonly property color surface: color0   // fondo de tarjetas / paneles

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
            ? Math.min(1.0, base.hsvValue + dDark)
            : Math.max(0.0, base.hsvValue + dLight)
        var a = (alpha !== undefined) ? alpha : base.a
        var h = base.hsvHue < 0 ? 0.0 : base.hsvHue
        return Qt.hsva(h, Math.min(1.0, base.hsvSaturation), v, a)
    }

    // Helper para íconos de dispositivos Bluetooth según Class of Device (CoD) / Icon / Nombre
    function getBtDeviceIcon(device) {
        if (!device) return iconsPath + "bluetooth.svg"

        var rawIcon = (device.icon || "").toLowerCase()
        var name = (device.name || "").toLowerCase()

        // 1. Auriculares / Audio Sink / Headsets / Earbuds
        if (rawIcon.indexOf("headset") !== -1 || rawIcon.indexOf("headphone") !== -1 || rawIcon.indexOf("audio-card") !== -1 ||
            name.indexOf("headphone") !== -1 || name.indexOf("headset") !== -1 || name.indexOf("auricul") !== -1 ||
            name.indexOf("airpod") !== -1 || name.indexOf("buds") !== -1 || name.indexOf("wh-") !== -1 || name.indexOf("wf-") !== -1 ||
            name.indexOf("freebuds") !== -1 || name.indexOf("earphone") !== -1 || name.indexOf("earbud") !== -1) {
            return iconsPath + "headphones.svg"
        }

        // 2. Altavoces / Parlantes / Speakers
        if (rawIcon.indexOf("speaker") !== -1 || rawIcon.indexOf("audio-speakers") !== -1 ||
            name.indexOf("speaker") !== -1 || name.indexOf("parlante") !== -1 || name.indexOf("altavoz") !== -1 ||
            name.indexOf("soundbar") !== -1 || name.indexOf("boombox") !== -1 || name.indexOf("jbl") !== -1) {
            return iconsPath + "speaker.svg"
        }

        // 3. Micrófonos
        if (rawIcon.indexOf("microphone") !== -1 || name.indexOf("mic") !== -1 || name.indexOf("microfono") !== -1) {
            return iconsPath + "microphone.svg"
        }

        // 4. Teclados
        if (rawIcon.indexOf("keyboard") !== -1 || name.indexOf("keyboard") !== -1 || name.indexOf("teclado") !== -1 || name.indexOf("keychron") !== -1) {
            return iconsPath + "keyboard.svg"
        }

        // 5. Ratón / Pointer / Trackpad
        if (rawIcon.indexOf("mouse") !== -1 || rawIcon.indexOf("pointing") !== -1 || rawIcon.indexOf("tablet") !== -1 ||
            name.indexOf("mouse") !== -1 || name.indexOf("raton") !== -1 || name.indexOf("trackpad") !== -1 || name.indexOf("touchpad") !== -1 || name.indexOf("mx master") !== -1) {
            return iconsPath + "mouse.svg"
        }

        // 6. Gaming / Mandos / Controllers / Joysticks / Toys
        if (rawIcon.indexOf("gaming") !== -1 || rawIcon.indexOf("joystick") !== -1 || rawIcon.indexOf("gamepad") !== -1 || rawIcon.indexOf("toy") !== -1 ||
            name.indexOf("controller") !== -1 || name.indexOf("gamepad") !== -1 || name.indexOf("joystick") !== -1 || name.indexOf("dualsense") !== -1 || name.indexOf("dualshock") !== -1 || name.indexOf("xbox") !== -1 || name.indexOf("switch") !== -1) {
            return iconsPath + "toy.svg"
        }

        // 7. Teléfonos / Smartphone / Celulares
        if (rawIcon.indexOf("phone") !== -1 || rawIcon.indexOf("cellular") !== -1 ||
            name.indexOf("phone") !== -1 || name.indexOf("iphone") !== -1 || name.indexOf("android") !== -1 || name.indexOf("galaxy") !== -1 || name.indexOf("pixel") !== -1) {
            return iconsPath + "phone.svg"
        }

        // 8. Computadoras / Laptops / Desktop
        if (rawIcon.indexOf("computer") !== -1 || rawIcon.indexOf("desktop") !== -1 || rawIcon.indexOf("laptop") !== -1 ||
            name.indexOf("pc") !== -1 || name.indexOf("laptop") !== -1 || name.indexOf("desktop") !== -1 || name.indexOf("macbook") !== -1 || name.indexOf("thinkpad") !== -1) {
            return iconsPath + "computer.svg"
        }

        // 9. Pantallas / Monitores / TV
        if (rawIcon.indexOf("display") !== -1 || rawIcon.indexOf("monitor") !== -1 || rawIcon.indexOf("tv") !== -1 ||
            name.indexOf("tv") !== -1 || name.indexOf("monitor") !== -1 || name.indexOf("display") !== -1) {
            return iconsPath + "monitor.svg"
        }

        // 10. Relojes / Wearables
        if (rawIcon.indexOf("watch") !== -1 || rawIcon.indexOf("wearable") !== -1 ||
            name.indexOf("watch") !== -1 || name.indexOf("reloj") !== -1 || name.indexOf("band") !== -1 || name.indexOf("garmin") !== -1) {
            return iconsPath + "watch.svg"
        }

        // 11. Vehículos / Autos
        if (rawIcon.indexOf("car") !== -1 || rawIcon.indexOf("automotive") !== -1 ||
            name.indexOf("car") !== -1 || name.indexOf("auto") !== -1 || name.indexOf("carplay") !== -1) {
            return iconsPath + "car.svg"
        }

        // 12. Cámaras / Video
        if (rawIcon.indexOf("camera") !== -1 || rawIcon.indexOf("camcorder") !== -1 ||
            name.indexOf("camera") !== -1 || name.indexOf("camara") !== -1 || name.indexOf("webcam") !== -1) {
            return iconsPath + "videocam.svg"
        }

        // 13. Impresoras / Escáneres
        if (rawIcon.indexOf("printer") !== -1 || rawIcon.indexOf("scanner") !== -1 ||
            name.indexOf("printer") !== -1 || name.indexOf("impresora") !== -1) {
            return iconsPath + "print.svg"
        }

        // 14. Salud / Médico
        if (rawIcon.indexOf("health") !== -1 || name.indexOf("health") !== -1 || name.indexOf("thermometer") !== -1) {
            return iconsPath + "health-and-safety.svg"
        }

        // Fallback genérico a bluetooth.svg
        return iconsPath + "bluetooth.svg"
    }

    // Helper estándar USB-IF + subsistemas kernel sysfs para íconos USB (sin hardcodear marcas/modelos)
    function getUsbDeviceIcon(props) {
        if (!props) return iconsPath + "cable.svg"

        var ifaces = (props.interfaces || "").toLowerCase()
        var devType = (props.type || "").toLowerCase()
        var caps = (props.caps || "").toLowerCase()

        // 1. HID Boot Keyboard (03/01/01)
        if (ifaces.indexOf(":030101:") !== -1) {
            return iconsPath + "keyboard.svg"
        }

        // 2. HID Boot Mouse (03/01/02)
        if (ifaces.indexOf(":030102:") !== -1) {
            return iconsPath + "mouse.svg"
        }

        // 3. Joystick / Gamepad reportado por sysfs/udev
        if (caps.indexOf("joystick") !== -1 || props.isJoystick) {
            return iconsPath + "toy.svg"
        }

        // 4. Wireless Controller / Adaptador Bluetooth (sysfs bluetooth o e0/01/01 == 224/1/1)
        if (caps.indexOf("bluetooth") !== -1 || devType.indexOf("224/1/1") === 0 || ifaces.indexOf(":e00101:") !== -1) {
            return iconsPath + "bluetooth.svg"
        }

        // 5. Video / Cámara (sysfs video4linux, V4L2 o USB Video Class 0e)
        if (caps.indexOf("video") !== -1 || props.isVideo || ifaces.indexOf(":0e") !== -1) {
            return iconsPath + "videocam.svg"
        }

        // 6. Adaptador Wi-Fi (sysfs net/*/wireless o phy80211)
        if (caps.indexOf("wifi") !== -1) {
            return iconsPath + "wifi-3.svg"
        }

        // 7. Ethernet / CDC / RNDIS (sysfs net o clases 02, 0a, e0/01/03)
        if (caps.indexOf("net") !== -1 || ifaces.indexOf(":02") !== -1 || ifaces.indexOf(":0a") !== -1 || ifaces.indexOf(":e00103:") !== -1) {
            return iconsPath + "ethernet.svg"
        }

        // 8. Impresora (sysfs usbmisc/lp* o USB Printer Class 07)
        if (caps.indexOf("printer") !== -1 || ifaces.indexOf(":07") !== -1) {
            return iconsPath + "print.svg"
        }

        // 9. USB Mass Storage Class (08 - pendrives, discos externos, lectores)
        if (ifaces.indexOf(":08") !== -1) {
            return iconsPath + "usb.svg"
        }

        // 10. PTP/MTP/ADB (teléfonos, cámaras digitales: 06/01/01, ff/42/01)
        if (props.isMtp || ifaces.indexOf(":060101:") !== -1 || ifaces.indexOf(":ff4201:") !== -1) {
            return iconsPath + "phone.svg"
        }

        // 11. Micrófono dedicado (ALSA capture sin playback)
        if (caps.indexOf("mic") !== -1) {
            return iconsPath + "microphone.svg"
        }

        // 12. USB Audio Class (01 - auriculares, DACs, parlantes)
        if (caps.indexOf("audio") !== -1 || ifaces.indexOf(":01") !== -1) {
            return iconsPath + "headphones.svg"
        }

        // Fallback genérico estándar (hubs, adaptadores vendor-specific, cables/serial)
        return iconsPath + "cable.svg"
    }
}
