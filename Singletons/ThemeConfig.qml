pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
Singleton {
    id: root

    readonly property var schema: [
        { "header": I18n.t("config.theme.config_header") },
        {
            "key": "useWallpaperColor",
            "type": "bool",
            "default": true,
            "label": I18n.t("config.theme.use_wallpaper_color"),
            "comment": I18n.t("config.theme.use_wallpaper_color_comment")
        },
        {
            "key": "customThemeName",
            "type": "string",
            "default": "amarillo",
            "label": I18n.t("config.theme.custom_theme"),
            "comment": I18n.t("config.theme.custom_theme_comment")
        },
        {
            "key": "lightMode",
            "type": "bool",
            "default": false,
            "label": I18n.t("config.theme.light_mode"),
            "comment": I18n.t("config.theme.light_mode_comment")
        },
        { "key": "color0", "type": "string", "default": "#151309" },
        { "key": "color1", "type": "string", "default": "#B28C00" },
        { "key": "color2", "type": "string", "default": "#A59000" },
        { "key": "color3", "type": "string", "default": "#909700" },
        { "key": "color4", "type": "string", "default": "#846700" },
        { "key": "color5", "type": "string", "default": "#7A6A00" },
        { "key": "color6", "type": "string", "default": "#6A6F00" },
        { "key": "color7", "type": "string", "default": "#c4c4c1" },
        { "key": "color8", "type": "string", "default": "#6c6958" },
        { "key": "color9", "type": "string", "default": "#F3C000" },
        { "key": "color10", "type": "string", "default": "#E0C62E" },
        { "key": "color11", "type": "string", "default": "#C6CE43" },
        { "key": "color12", "type": "string", "default": "#D2A500" },
        { "key": "color13", "type": "string", "default": "#FF7351" },
        { "key": "color14", "type": "string", "default": "#C7330E" },
        { "key": "color15", "type": "string", "default": "#c4c4c1" },
        {
            "key": "activePreset",
            "type": "string",
            "default": "",
            "label": "Active Preset"
        },
        {
            "key": "pywalBackend",
            "type": "string",
            "default": "matugen",
            "label": "Pywal Color Backend",
            "comment": "Which color generation backend to use"
        },
        {
            "key": "wallpaperColorSource",
            "type": "string",
            "default": "primary",
            "label": I18n.t("config.theme.wallpaper_color_source", "Fuente de color del tema"),
            "comment": I18n.t("config.theme.wallpaper_color_source_comment", "Elige qué pantalla provee el wallpaper para generar la paleta de colores")
        }
    ]

    property bool useWallpaperColor: true
    property string customThemeName: "amarillo"
    property bool lightMode: false
    property string activePreset: ""
    property string pywalBackend: "matugen"
    property string wallpaperColorSource: "primary"

    readonly property bool applying: walProcess.running || wallpaperProcess.running

    property string color0: "#151309"
    property string color1: "#B28C00"
    property string color2: "#A59000"
    property string color3: "#909700"
    property string color4: "#846700"
    property string color5: "#7A6A00"
    property string color6: "#6A6F00"
    property string color7: "#c4c4c1"
    property string color8: "#6c6958"
    property string color9: "#F3C000"
    property string color10: "#E0C62E"
    property string color11: "#C6CE43"
    property string color12: "#D2A500"
    property string color13: "#FF7351"
    property string color14: "#C7330E"
    property string color15: "#c4c4c1"

    ConfigBinder {
        id: binder
        target: root
        configName: "theme"
    }

    // FileView to track current wallpaper path
    FileView {
        id: currentWallpaperFile
        path: Quickshell.env("HOME") + "/.cache/qs-wallpaper/current"
        preload: true
        watchChanges: true
        property string currentPath: ""
        onLoaded: {
            currentPath = (text() || "").trim()
        }
        onFileChanged: reload()
    }

    // Process to run ~/wallpaper.sh
    Process {
        id: wallpaperProcess
        running: false
        stdout: SplitParser {
            onRead: line => console.log("[ThemeConfig - wallpaperProcess stdout]", line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("[ThemeConfig - wallpaperProcess stderr]", line)
        }
    }

    // Process to run wal -f
    Process {
        id: walProcess
        running: false
        stdout: SplitParser {
            onRead: line => console.log("[ThemeConfig - walProcess stdout]", line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("[ThemeConfig - walProcess stderr]", line)
        }
        onRunningChanged: {
            if (!running) {
                postrunProcess.running = false;
                postrunProcess.running = true;
            }
        }
    }

    // Process to execute pywal postrun scripts and hyprctl reload
    Process {
        id: postrunProcess
        command: ["bash", "-c", "if [ -d \"$HOME/.config/wal/postrun\" ]; then for s in \"$HOME/.config/wal/postrun\"/*; do [ -x \"$s\" ] && \"$s\"; done; fi; hyprctl reload"]
        running: false
        stdout: SplitParser {
            onRead: line => console.log("[ThemeConfig - postrunProcess stdout]", line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("[ThemeConfig - postrunProcess stderr]", line)
        }
    }

    // FileView to read selected theme JSON file
    FileView {
        id: themeFileReader
        preload: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            try {
                var data = JSON.parse(text());
                if (data && data.colors) {
                    binder._loading = true; // disable auto-saving during updates
                    try {
                        root.color0 = data.colors.color0 || root.color0;
                        root.color1 = data.colors.color1 || root.color1;
                        root.color2 = data.colors.color2 || root.color2;
                        root.color3 = data.colors.color3 || root.color3;
                        root.color4 = data.colors.color4 || root.color4;
                        root.color5 = data.colors.color5 || root.color5;
                        root.color6 = data.colors.color6 || root.color6;
                        root.color7 = data.colors.color7 || root.color7;
                        root.color8 = data.colors.color8 || root.color8;
                        root.color9 = data.colors.color9 || root.color9;
                        root.color10 = data.colors.color10 || root.color10;
                        root.color11 = data.colors.color11 || root.color11;
                        root.color12 = data.colors.color12 || root.color12;
                        root.color13 = data.colors.color13 || root.color13;
                        root.color14 = data.colors.color14 || root.color14;
                        root.color15 = data.colors.color15 || root.color15;
                    } finally {
                        binder._loading = false;
                    }
                    binder.saveConfig();

                    // Apply the JSON to pywal
                    runWalWithFile(path);
                }
            } catch(e) {
                console.warn("[ThemeConfig] Failed to parse theme JSON: " + e);
            }
        }
        onLoadFailed: function(error) {
            console.warn("[ThemeConfig] Failed to load theme file: " + path);
        }
    }

    // FileView to write ~/.cache/wal/custom_colors.json
    FileView {
        id: customColorsWriter
        path: Quickshell.env("HOME") + "/.cache/wal/custom_colors.json"
        preload: false
        watchChanges: false
    }

    // FileView to write custom presets
    FileView {
        id: customPresetWriter
        preload: false
        watchChanges: false
    }

    // Process to ensure custom presets directory exists
    Process {
        id: mkdirProcess
        command: ["mkdir", "-p", Quickshell.env("HOME") + "/.config/quickshell/theme_presets"]
        running: false
    }

    function saveCustomPreset(presetName) {
        mkdirProcess.running = false;
        mkdirProcess.running = true;
        var dir = Quickshell.env("HOME") + "/.config/quickshell/theme_presets";
        var jsonPath = dir + "/" + presetName + ".json";
        var obj = {
            "checksum": "user-custom-preset",
            "wallpaper": "",
            "alpha": "100",
            "special": {
                "background": Theme.color0.toString(),
                "foreground": Theme.color15.toString(),
                "cursor": Theme.color15.toString()
            },
            "colors": {
                "color0": Theme.color0.toString(),
                "color1": Theme.color1.toString(),
                "color2": Theme.color2.toString(),
                "color3": Theme.color3.toString(),
                "color4": Theme.color4.toString(),
                "color5": Theme.color5.toString(),
                "color6": Theme.color6.toString(),
                "color7": Theme.color7.toString(),
                "color8": Theme.color8.toString(),
                "color9": Theme.color9.toString(),
                "color10": Theme.color10.toString(),
                "color11": Theme.color11.toString(),
                "color12": Theme.color12.toString(),
                "color13": Theme.color13.toString(),
                "color14": Theme.color14.toString(),
                "color15": Theme.color15.toString()
            }
        };
        customPresetWriter.path = jsonPath;
        customPresetWriter.setText(JSON.stringify(obj, null, 4));
        activePreset = presetName;
    }

    function loadCustomPreset(presetName) {
        var jsonPath = Quickshell.env("HOME") + "/.config/quickshell/theme_presets/" + presetName + ".json";
        themeFileReader.path = "";
        themeFileReader.path = jsonPath;
        activePreset = presetName;
    }

    function getPredefinedThemeColors(themeName, isLight) {
        var hue = 0.14; // Default Amarillo
        var isMonochrome = false;

        if (themeName === "rojo") {
            hue = 0.0;
        } else if (themeName === "naranja") {
            hue = 0.08;
        } else if (themeName === "amarillo") {
            hue = 0.14;
        } else if (themeName === "lima") {
            hue = 0.24;
        } else if (themeName === "verde") {
            hue = 0.33;
        } else if (themeName === "cian") {
            hue = 0.50;
        } else if (themeName === "azul_claro") {
            hue = 0.56;
        } else if (themeName === "azul") {
            hue = 0.63;
        } else if (themeName === "morado") {
            hue = 0.76;
        } else if (themeName === "magenta") {
            hue = 0.83;
        } else if (themeName === "rosa") {
            hue = 0.92;
        } else if (themeName === "blanco") {
            isMonochrome = true;
            hue = 0.0;
        } else if (themeName === "gris_claro") {
            isMonochrome = true;
            hue = 0.0;
        } else if (themeName === "gris") {
            isMonochrome = true;
            hue = 0.0;
        }

        function hsvaToHex(h, s, v) {
            var c = Qt.hsva(h, s, v, 1.0);
            var hex = c.toString();
            if (hex.length === 9) {
                return "#" + hex.substring(3);
            }
            return hex;
        }

        var obj = {
            "special": {},
            "colors": {}
        };

        if (isLight) {
            // Light Mode
            var bgH = hue;
            var bgS = isMonochrome ? 0.0 : 0.10;
            var bgV = themeName === "gris" ? 0.82 : (themeName === "gris_claro" ? 0.90 : 0.98);
            
            var fgH = hue;
            var fgS = isMonochrome ? 0.0 : 0.15;
            var fgV = 0.12;
            
            var c0 = hsvaToHex(bgH, bgS, bgV);
            var c7 = hsvaToHex(fgH, fgS, fgV);
            var c15 = hsvaToHex(fgH, fgS + 0.05, 0.05);
            
            obj.special.background = c0;
            obj.special.foreground = c7;
            obj.special.cursor = c7;
            
            obj.colors.color0 = c0;
            obj.colors.color7 = c7;
            obj.colors.color8 = hsvaToHex(bgH, bgS + 0.05, bgV - 0.10);
            obj.colors.color15 = c15;
            
            if (isMonochrome) {
                var baseV = (themeName === "blanco") ? 0.45 : (themeName === "gris_claro" ? 0.35 : 0.25);
                for (var i = 1; i <= 6; i++) {
                    obj.colors["color" + i] = hsvaToHex(0, 0, baseV + (i - 1) * 0.04);
                    obj.colors["color" + (i + 8)] = hsvaToHex(0, 0, baseV + (i - 1) * 0.04 - 0.10);
                }
            } else {
                var hues = [hue, hue + 0.03, hue - 0.03, hue + 0.06, hue - 0.06, hue + 0.09];
                var sats = [0.80, 0.70, 0.60, 0.50, 0.40, 0.30];
                var vals = [0.60, 0.65, 0.70, 0.75, 0.80, 0.85];
                var satsB = [0.90, 0.80, 0.70, 0.60, 0.50, 0.40];
                var valsB = [0.50, 0.55, 0.60, 0.65, 0.70, 0.75];
                for (var i = 1; i <= 6; i++) {
                    var h = (hues[i - 1] + 1.0) % 1.0;
                    obj.colors["color" + i] = hsvaToHex(h, sats[i - 1], vals[i - 1]);
                    obj.colors["color" + (i + 8)] = hsvaToHex(h, satsB[i - 1], valsB[i - 1]);
                }
            }
        } else {
            // Dark Mode
            var bgH = hue;
            var bgS = isMonochrome ? 0.0 : 0.16;
            var bgV = themeName === "blanco" ? 0.10 : (themeName === "gris_claro" ? 0.07 : 0.05);
            
            var fgH = hue;
            var fgS = isMonochrome ? 0.0 : 0.08;
            var fgV = 0.90;
            
            var c0 = hsvaToHex(bgH, bgS, bgV);
            var c7 = hsvaToHex(fgH, fgS, fgV);
            var c15 = hsvaToHex(fgH, fgS - 0.04, 0.98);
            
            obj.special.background = c0;
            obj.special.foreground = c7;
            obj.special.cursor = c7;
            
            obj.colors.color0 = c0;
            obj.colors.color7 = c7;
            obj.colors.color8 = hsvaToHex(bgH, bgS + 0.04, bgV + 0.08);
            obj.colors.color15 = c15;
            
            if (isMonochrome) {
                var baseV = (themeName === "blanco") ? 0.80 : (themeName === "gris_claro" ? 0.65 : 0.50);
                for (var i = 1; i <= 6; i++) {
                    obj.colors["color" + i] = hsvaToHex(0, 0, baseV - (i - 1) * 0.05);
                    obj.colors["color" + (i + 8)] = hsvaToHex(0, 0, baseV - (i - 1) * 0.05 + 0.10);
                }
            } else {
                var hues = [hue, hue + 0.03, hue - 0.03, hue + 0.06, hue - 0.06, hue + 0.09];
                var sats = [0.75, 0.65, 0.55, 0.45, 0.35, 0.25];
                var vals = [0.80, 0.85, 0.90, 0.95, 1.00, 1.00];
                var satsB = [0.85, 0.75, 0.65, 0.55, 0.45, 0.35];
                var valsB = [0.90, 0.95, 1.00, 1.00, 1.00, 1.00];
                for (var i = 1; i <= 6; i++) {
                    var h = (hues[i - 1] + 1.0) % 1.0;
                    obj.colors["color" + i] = hsvaToHex(h, sats[i - 1], vals[i - 1]);
                    obj.colors["color" + (i + 8)] = hsvaToHex(h, satsB[i - 1], valsB[i - 1]);
                }
            }
        }

        return obj;
    }

    function selectAndApplyTheme(themeName) {
        if (customThemeName === themeName) {
            loadAndApplyTheme(themeName);
        } else {
            customThemeName = themeName;
        }
    }

    function loadAndApplyTheme(themeName) {
        activePreset = "";
        var data = getPredefinedThemeColors(themeName, root.lightMode);

        binder._loading = true; // disable auto-saving during updates
        try {
            root.color0 = data.colors.color0;
            root.color1 = data.colors.color1;
            root.color2 = data.colors.color2;
            root.color3 = data.colors.color3;
            root.color4 = data.colors.color4;
            root.color5 = data.colors.color5;
            root.color6 = data.colors.color6;
            root.color7 = data.colors.color7;
            root.color8 = data.colors.color8;
            root.color9 = data.colors.color9;
            root.color10 = data.colors.color10;
            root.color11 = data.colors.color11;
            root.color12 = data.colors.color12;
            root.color13 = data.colors.color13;
            root.color14 = data.colors.color14;
            root.color15 = data.colors.color15;
        } finally {
            binder._loading = false;
        }
        binder.saveConfig();

        var obj = {
            "wallpaper": "custom",
            "alpha": "100",
            "special": data.special,
            "colors": data.colors
        };
        customColorsWriter.setText(JSON.stringify(obj, null, 4));
        runWalWithFile(customColorsWriter.path);
    }

    function runWalWithFile(jsonPath) {
        walProcess.command = ["wal", "-f", jsonPath];
        walProcess.running = false;
        walProcess.running = true;
    }

    function getThemeWallpaperPath() {
        var src = root.wallpaperColorSource;
        if (src === "primary" || !src) {
            var pMon = (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].name : "";
            var wpP = WallpaperConfig.getWallpaperForMonitor(pMon);
            if (wpP) return wpP;
            try {
                var pCur = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + pMon);
                if (pCur && pCur.trim() !== "") return pCur.trim();
            } catch(e) {}
            return currentWallpaperFile.currentPath;
        }
        if (src === "focused") {
            var fMon = (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor) ? Hyprland.focusedMonitor.name : "";
            var wpF = WallpaperConfig.getWallpaperForMonitor(fMon);
            if (wpF) return wpF;
            try {
                var fCur = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + fMon);
                if (fCur && fCur.trim() !== "") return fCur.trim();
            } catch(e) {}
            return currentWallpaperFile.currentPath;
        }
        // Monitor específico (ej. "HDMI-A-1")
        var wpS = WallpaperConfig.getWallpaperForMonitor(src);
        if (wpS) return wpS;
        try {
            var sCur = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + src);
            if (sCur && sCur.trim() !== "") return sCur.trim();
        } catch(e) {}
        return currentWallpaperFile.currentPath;
    }

    function applyCurrentWallpaperColor() {
        var path = getThemeWallpaperPath();
        if (path) {
            wallpaperProcess.command = [
                "env",
                "FORCE_WALLPAPER_COLOR=true",
                Quickshell.env("HOME") + "/.config/hypr/scripts/wallpaper.sh",
                "--theme-only",
                "-b", pywalBackend,
                path
            ];
            wallpaperProcess.running = false;
            wallpaperProcess.running = true;
        }
    }

    // Debounce manual edits to prevent too many pywal runs in real-time
    Timer {
        id: applyCustomColorsDebounce
        interval: 350
        repeat: false
        onTriggered: {
            if (root.useWallpaperColor) return;

            var obj = {
                "wallpaper": "custom",
                "alpha": "100",
                "special": {
                    "background": root.color0,
                    "foreground": root.color15,
                    "cursor": root.color15
                },
                "colors": {
                    "color0": root.color0,
                    "color1": root.color1,
                    "color2": root.color2,
                    "color3": root.color3,
                    "color4": root.color4,
                    "color5": root.color5,
                    "color6": root.color6,
                    "color7": root.color7,
                    "color8": root.color8,
                    "color9": root.color9,
                    "color10": root.color10,
                    "color11": root.color11,
                    "color12": root.color12,
                    "color13": root.color13,
                    "color14": root.color14,
                    "color15": root.color15
                }
            };
            customColorsWriter.setText(JSON.stringify(obj, null, 4));
            runWalWithFile(customColorsWriter.path);
        }
    }

    function handleColorChange() {
        if (binder._loading) return;
        if (!useWallpaperColor) {
            activePreset = "";
        }
        applyCustomColorsDebounce.restart();
    }

    onColor0Changed: handleColorChange()
    onColor1Changed: handleColorChange()
    onColor2Changed: handleColorChange()
    onColor3Changed: handleColorChange()
    onColor4Changed: handleColorChange()
    onColor5Changed: handleColorChange()
    onColor6Changed: handleColorChange()
    onColor7Changed: handleColorChange()
    onColor8Changed: handleColorChange()
    onColor9Changed: handleColorChange()
    onColor10Changed: handleColorChange()
    onColor11Changed: handleColorChange()
    onColor12Changed: handleColorChange()
    onColor13Changed: handleColorChange()
    onColor14Changed: handleColorChange()
    onColor15Changed: handleColorChange()

    onUseWallpaperColorChanged: {
        if (binder._loading) return;
        if (useWallpaperColor) {
            applyCurrentWallpaperColor();
        } else {
            if (activePreset !== "") {
                loadCustomPreset(activePreset);
            } else {
                loadAndApplyTheme(root.customThemeName);
            }
        }
    }

    onWallpaperColorSourceChanged: {
        if (binder._loading) return;
        if (useWallpaperColor) {
            applyCurrentWallpaperColor();
        }
    }

    onCustomThemeNameChanged: {
        if (binder._loading) return;
        if (!useWallpaperColor) {
            loadAndApplyTheme(customThemeName);
        }
    }

    onLightModeChanged: {
        if (binder._loading) return;
        if (!useWallpaperColor) {
            loadAndApplyTheme(customThemeName);
        }
    }

    onPywalBackendChanged: {
        if (binder._loading) return;
        if (useWallpaperColor) {
            applyCurrentWallpaperColor();
        }
    }

    function postApply(raw) {
        // If loaded Externally while running, sync back to pywal
        if (!useWallpaperColor) {
            applyCustomColorsDebounce.restart();
        }
    }

    Component.onCompleted: {
        mkdirProcess.running = true;
    }
}
