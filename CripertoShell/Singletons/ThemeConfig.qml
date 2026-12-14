pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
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
            "key": "wallpaperColorSource",
            "type": "string",
            "default": "primary",
            "label": I18n.t("config.theme.wallpaper_color_source", "Fuente de color del tema"),
            "comment": I18n.t("config.theme.wallpaper_color_source_comment", "Elige qué pantalla provee el wallpaper para generar la paleta de colores")
        },
        {
            "key": "matugenScheme",
            "type": "enum",
            "widget": "combobox",
            "default": "smart",
            "showIf": "useWallpaperColor",
            "values": ["smart", "tonal-spot", "vibrant", "expressive", "content", "fidelity", "fruit-salad", "rainbow", "neutral", "monochrome"],
            "labels": [
                root._smartSchemeLabel(),
                I18n.t("config.theme.scheme_tonal_spot", "Normal (Tonal Spot)"),
                I18n.t("config.theme.scheme_vibrant", "Vívido (Vibrant)"),
                I18n.t("config.theme.scheme_expressive", "Expresivo (Expressive)"),
                I18n.t("config.theme.scheme_content", "Contenido (Content)"),
                I18n.t("config.theme.scheme_fidelity", "Fiel (Fidelity)"),
                I18n.t("config.theme.scheme_fruit_salad", "Frutal (Fruit Salad)"),
                I18n.t("config.theme.scheme_rainbow", "Arcoíris (Rainbow)"),
                I18n.t("config.theme.scheme_neutral", "Neutro (Neutral)"),
                I18n.t("config.theme.scheme_monochrome", "Monocromo (Monochrome)")
            ],
            "label": I18n.t("config.theme.matugen_scheme", "Esquema de colores (Matugen)"),
            "comment": I18n.t("config.theme.matugen_scheme_comment", "Elegí cómo Matugen genera la paleta a partir del fondo de pantalla.")
        }
    ]

    function _smartSchemeLabel() {
        var resolved = Theme.resolvedScheme;
        if (!resolved || resolved === "" || resolved === "smart" || resolved === "auto") {
            return I18n.t("config.theme.scheme_smart", "Inteligente (Auto)");
        }
        var key = "scheme_" + resolved.replace(/-/g, "_");
        var rawMode = I18n.t("config.theme." + key, "");
        if (!rawMode) rawMode = resolved;
        var shortMode = rawMode.replace(/\s*\([^)]*\)\s*$/, "").trim();
        if (!shortMode) shortMode = rawMode;
        return I18n.t("config.theme.scheme_smart_dynamic", "Inteligente (%1)").replace("%1", shortMode);
    }

    property bool useWallpaperColor: true
    property string customThemeName: "amarillo"
    property bool lightMode: false
    property string activePreset: ""
    property string wallpaperColorSource: "primary"
    property string matugenScheme: "smart"

    readonly property bool applying: matugenProcess.running || wallpaperProcess.running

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
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/qs-wallpaper/current"
        preload: true
        watchChanges: true
        printErrors: false
        property string currentPath: ""
        onLoaded: {
            currentPath = (text() || "").trim()
        }
        onFileChanged: reload()
    }

    // Process to run wallpaper.sh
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

    // Process to run qs-helper theme (color / json)
    Process {
        id: matugenProcess
        property bool syncColorsFromOutput: false
        running: false
        stdout: SplitParser {
            onRead: line => {
                if (!matugenProcess.syncColorsFromOutput) return;
                var trimmed = line.trim();
                if (!trimmed.startsWith("{")) return;
                try {
                    var parsed = JSON.parse(trimmed);
                    if (parsed && parsed.colors) {
                        root._applyColorMap(parsed.colors);
                    }
                } catch(e) {
                    console.warn("[ThemeConfig] Failed to parse qs-helper theme output:", e);
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("[ThemeConfig - matugenProcess stderr]", line)
        }
        onExited: exitCode => {
            if (exitCode === 0) {
                postrunProcess.running = false;
                postrunProcess.running = true;
            }
        }
    }

    // Process to execute matugen postrun scripts, reload kitty, and reload hyprland
    Process {
        id: postrunProcess
        command: ["bash", "-c", "DIR=\"${XDG_CONFIG_HOME:-$HOME/.config}/matugen/postrun\"; [ -d \"$DIR\" ] || DIR=\"$HOME/.config/wal/postrun\"; if [ -d \"$DIR\" ]; then for s in \"$DIR\"/*; do [ -x \"$s\" ] && \"$s\"; done; fi; pkill -x -USR1 -u \"${USER:-$(id -un)}\" kitty 2>/dev/null || true; pkill -x -USR2 -u \"${USER:-$(id -un)}\" ghostty 2>/dev/null || true; hyprctl reload"]
        running: false
        stdout: SplitParser {
            onRead: line => console.log("[ThemeConfig - postrunProcess stdout]", line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("[ThemeConfig - postrunProcess stderr]", line)
        }
    }

    function _applyColorMap(colors, saveToDisk) {
        if (!colors) return;
        binder._loading = true;
        try {
            if (colors.color0  && root.color0  !== colors.color0)  root.color0  = colors.color0;
            if (colors.color1  && root.color1  !== colors.color1)  root.color1  = colors.color1;
            if (colors.color2  && root.color2  !== colors.color2)  root.color2  = colors.color2;
            if (colors.color3  && root.color3  !== colors.color3)  root.color3  = colors.color3;
            if (colors.color4  && root.color4  !== colors.color4)  root.color4  = colors.color4;
            if (colors.color5  && root.color5  !== colors.color5)  root.color5  = colors.color5;
            if (colors.color6  && root.color6  !== colors.color6)  root.color6  = colors.color6;
            if (colors.color7  && root.color7  !== colors.color7)  root.color7  = colors.color7;
            if (colors.color8  && root.color8  !== colors.color8)  root.color8  = colors.color8;
            if (colors.color9  && root.color9  !== colors.color9)  root.color9  = colors.color9;
            if (colors.color10 && root.color10 !== colors.color10) root.color10 = colors.color10;
            if (colors.color11 && root.color11 !== colors.color11) root.color11 = colors.color11;
            if (colors.color12 && root.color12 !== colors.color12) root.color12 = colors.color12;
            if (colors.color13 && root.color13 !== colors.color13) root.color13 = colors.color13;
            if (colors.color14 && root.color14 !== colors.color14) root.color14 = colors.color14;
            if (colors.color15 && root.color15 !== colors.color15) root.color15 = colors.color15;
        } finally {
            binder._loading = false;
        }
        if (saveToDisk !== false) {
            binder.saveConfig();
        }
    }

    Connections {
        target: Theme
        function onPywalChanged() {
            if (!binder._loading && root.useWallpaperColor && Theme.pywal && Theme.pywal.colors) {
                root._applyColorMap(Theme.pywal.colors, false);
            }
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
                    root._applyColorMap(data.colors);
                    runMatugenWithJsonFile(path);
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
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/wal/custom_colors.json"
        preload: false
        watchChanges: false
        atomicWrites: true
    }

    // FileView to write custom presets
    FileView {
        id: customPresetWriter
        preload: false
        watchChanges: false
        atomicWrites: true
    }

    Process {
        id: presetMkdirProc
        property string pendingPath: ""
        property string pendingJson: ""
        property string pendingName: ""
        running: false
        onExited: (code) => {
            if (code === 0 && pendingPath !== "") {
                customPresetWriter.path = pendingPath;
                customPresetWriter.setText(pendingJson);
                activePreset = pendingName;
            }
            pendingPath = "";
            pendingJson = "";
            pendingName = "";
        }
    }

    function saveCustomPreset(presetName) {
        var cleanName = String(presetName || "").trim();
        if (!/^[A-Za-z0-9 _-]+$/.test(cleanName)) {
            console.warn("[ThemeConfig] Invalid preset name:", presetName);
            return;
        }
        var dir = (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/presets/theme";
        var jsonPath = dir + "/" + cleanName + ".json";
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
        presetMkdirProc.running = false;
        presetMkdirProc.pendingPath = jsonPath;
        presetMkdirProc.pendingJson = JSON.stringify(obj, null, 4);
        presetMkdirProc.pendingName = cleanName;
        presetMkdirProc.command = ["mkdir", "-p", dir];
        presetMkdirProc.running = true;
    }

    function loadCustomPreset(presetName) {
        var cleanName = String(presetName || "").trim();
        if (!/^[A-Za-z0-9 _-]+$/.test(cleanName)) return;
        var jsonPath = (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/presets/theme/" + cleanName + ".json";
        themeFileReader.path = "";
        themeFileReader.path = jsonPath;
        activePreset = cleanName;
    }

    readonly property var predefinedThemeSeeds: ({
        "rojo":       { "seed": "#E53935", "scheme": "vibrant" },
        "naranja":    { "seed": "#FB8C00", "scheme": "vibrant" },
        "amarillo":   { "seed": "#FDD835", "scheme": "vibrant" },
        "lima":       { "seed": "#C0CA33", "scheme": "vibrant" },
        "verde":      { "seed": "#43A047", "scheme": "vibrant" },
        "cian":       { "seed": "#00ACC1", "scheme": "vibrant" },
        "azul_claro": { "seed": "#29B6F6", "scheme": "vibrant" },
        "azul":       { "seed": "#1E88E5", "scheme": "vibrant" },
        "morado":     { "seed": "#8E24AA", "scheme": "vibrant" },
        "magenta":    { "seed": "#D81B60", "scheme": "vibrant" },
        "rosa":       { "seed": "#F48FB1", "scheme": "vibrant" },
        "blanco":     { "seed": "#E0E0E0", "scheme": "monochrome" },
        "gris_claro": { "seed": "#9E9E9E", "scheme": "monochrome" },
        "gris":       { "seed": "#616161", "scheme": "monochrome" }
    })

    function _resolveShellDir() {
        return ConfigIO.shellDir;
    }

    function _resolveQsHelper() {
        return ConfigIO.qsHelperBin;
    }

    function getPredefinedThemePreview(themeName) {
        var entry = predefinedThemeSeeds[themeName];
        return entry ? entry.seed : "#FDD835";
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
        var entry = predefinedThemeSeeds[themeName] || predefinedThemeSeeds["amarillo"];
        var mode = root.lightMode ? "light" : "dark";
        matugenProcess.syncColorsFromOutput = true;
        matugenProcess.command = [
            _resolveQsHelper(),
            "theme", "color", entry.seed,
            "--mode", mode,
            "--scheme", entry.scheme
        ];
        matugenProcess.running = false;
        matugenProcess.running = true;
    }

    function runMatugenWithJsonFile(jsonPath) {
        matugenProcess.syncColorsFromOutput = false;
        matugenProcess.command = [
            _resolveQsHelper(),
            "theme", "json", jsonPath
        ];
        matugenProcess.running = false;
        matugenProcess.running = true;
    }

    function getThemeWallpaperPath() {
        var src = root.wallpaperColorSource;
        if (src === "primary" || !src) {
            var pMon = (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].name : "";
            var wpP = WallpaperConfig.getWallpaperForMonitor(pMon);
            if (wpP) return wpP;
            return currentWallpaperFile.currentPath;
        }
        if (src === "focused") {
            var fMon = (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor) ? Hyprland.focusedMonitor.name : "";
            var wpF = WallpaperConfig.getWallpaperForMonitor(fMon);
            if (wpF) return wpF;
            return currentWallpaperFile.currentPath;
        }
        // Monitor específico (ej. "HDMI-A-1")
        var wpS = WallpaperConfig.getWallpaperForMonitor(src);
        if (wpS) return wpS;
        return currentWallpaperFile.currentPath;
    }

    function applyCurrentWallpaperColor() {
        var path = getThemeWallpaperPath();
        if (path) {
            var mode = root.lightMode ? "light" : "dark";
            wallpaperProcess.command = [
                "env",
                "FORCE_WALLPAPER_COLOR=true",
                _resolveShellDir() + "/scripts/runtime/wallpaper.sh",
                "--theme-only",
                "--mode", mode,
                "--scheme", root.matugenScheme || "smart",
                path
            ];
            wallpaperProcess.running = false;
            wallpaperProcess.running = true;
        }
    }

    // Debounce manual edits to prevent too many matugen runs in real-time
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
            var jsonPayload = JSON.stringify(obj, null, 4);
            matugenProcess.syncColorsFromOutput = false;
            matugenProcess.command = [
                "bash", "-c",
                "printf '%s' \"$1\" > \"$2\" && exec \"$3\" theme json \"$2\"",
                "_", jsonPayload, customColorsWriter.path, root._resolveQsHelper()
            ];
            matugenProcess.running = false;
            matugenProcess.running = true;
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

    onMatugenSchemeChanged: {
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
        if (useWallpaperColor) {
            applyCurrentWallpaperColor();
        } else if (activePreset === "") {
            loadAndApplyTheme(customThemeName);
        }
    }

    function postApply(raw) {
        // If loaded Externally while running, sync back to matugen
        if (!useWallpaperColor) {
            applyCustomColorsDebounce.restart();
        }
    }

    Component.onCompleted: {
        var dir = (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/presets/theme";
        Quickshell.execDetached(["mkdir", "-p", dir]);
    }

    Component.onDestruction: {
        applyCustomColorsDebounce.stop();
        if (wallpaperProcess.running) wallpaperProcess.running = false;
        if (matugenProcess.running) matugenProcess.running = false;
        if (postrunProcess.running) postrunProcess.running = false;
        if (presetMkdirProc.running) presetMkdirProc.running = false;
        customPresetWriter.waitForJob();
    }
}
