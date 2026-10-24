// WallpaperConfig.qml — Configuración persistente del wallpaper y parallax.
//   • enableParallax:  activa/desactiva el efecto de desplazamiento
//   • zoomPercent:     multiplicador de zoom adicional sobre el ajuste mínimo
//   • direction:       eje del desplazamiento entre workspaces
//   • autoVertical:    detecta imagen vertical y usa el eje Y automáticamente
//   • reverseDirection: invierte el sentido del desplazamiento (WS 1↔N)
//   • wallpaperDir:    ruta por defecto del selector
//   • sortOrder:       criterio de orden del listado
//   • recents:         últimos N wallpapers aplicados (migrado de sort-pref.txt)
// Patrón idéntico a DockConfig.qml: schema declarativo + .conf + FileView.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
Singleton {
    id: root

    readonly property var schema: [{
        "header": I18n.t("config.wallpaper.header_parallax")
    }, {
        "key": "enableParallax",
        "type": "bool",
        "default": true,
        "label": I18n.t("config.wallpaper.enable_parallax"),
        "comment": I18n.t("config.wallpaper.enable_parallax_comment")
    }, {
        "key": "zoomPercent",
        "type": "int",
        "min": 100,
        "max": 200,
        "default": 110,
        "label": I18n.t("config.wallpaper.zoom_percent"),
        "comment": I18n.t("config.wallpaper.zoom_percent_comment")
    }, {
        "key": "direction",
        "type": "enum",
        "values": ["horizontal", "vertical"],
        "default": "horizontal",
        "labels": [I18n.t("config.wallpaper.direction_horizontal"), I18n.t("config.wallpaper.direction_vertical")],
        "label": I18n.t("config.wallpaper.direction"),
        "comment": I18n.t("config.wallpaper.direction_comment"),
        "disabledWhen": {
            "key": "enableParallax",
            "equals": false
        }
    }, {
        "key": "autoVertical",
        "type": "bool",
        "default": true,
        "label": I18n.t("config.wallpaper.auto_vertical"),
        "comment": I18n.t("config.wallpaper.auto_vertical_comment"),
        "disabledWhen": {
            "key": "enableParallax",
            "equals": false
        }
    }, {
        "key": "reverseDirection",
        "type": "bool",
        "default": false,
        "label": I18n.t("config.wallpaper.reverse_direction"),
        "comment": I18n.t("config.wallpaper.reverse_direction_comment"),
        "disabledWhen": {
            "key": "enableParallax",
            "equals": false
        }
    }, {
        "header": I18n.t("config.wallpaper.header_folder")
    }, {
        "key": "wallpaperDir",
        "type": "string",
        "default": "$XDG_PICTURES_DIR/Wallpapers",
        "label": I18n.t("config.wallpaper.wallpaper_dir"),
        "comment": I18n.t("config.wallpaper.wallpaper_dir_comment")
    }, {
        "key": "sortOrder",
        "type": "enum",
        "values": ["name_asc", "name_desc", "date_asc", "date_desc", "random"],
        "default": "date_desc",
        "labels": [I18n.t("wallpaper.sort.name_asc"), I18n.t("wallpaper.sort.name_desc"), I18n.t("wallpaper.sort.date_asc"), I18n.t("wallpaper.sort.date_desc"), I18n.t("wallpaper.sort.random")],
        "label": I18n.t("config.wallpaper.sort_order"),
        "comment": I18n.t("config.wallpaper.sort_order_comment")
    }, {
        "header": I18n.t("config.wallpaper.header_transition", "Efecto de transición")
    }, {
        "key": "transitionType",
        "type": "enum",
        "values": ["simple", "fade", "slide_left", "slide_right", "slide_up", "slide_down", "wipe_left", "wipe_right", "wipe_up", "wipe_down"],
        "default": "fade",
        "labels": [
            I18n.t("config.wallpaper.transition_simple"),
            I18n.t("config.wallpaper.transition_fade"),
            I18n.t("config.wallpaper.transition_slide_left"),
            I18n.t("config.wallpaper.transition_slide_right"),
            I18n.t("config.wallpaper.transition_slide_up"),
            I18n.t("config.wallpaper.transition_slide_down"),
            I18n.t("config.wallpaper.transition_wipe_left"),
            I18n.t("config.wallpaper.transition_wipe_right"),
            I18n.t("config.wallpaper.transition_wipe_up"),
            I18n.t("config.wallpaper.transition_wipe_down")
        ],
        "label": I18n.t("config.wallpaper.transition_type"),
        "comment": I18n.t("config.wallpaper.transition_type_comment")
    }, {
        "key": "transitionDuration",
        "type": "int",
        "min": 0,
        "max": 5000,
        "default": 250,
        "label": I18n.t("config.wallpaper.transition_duration"),
        "comment": I18n.t("config.wallpaper.transition_duration_comment")
    }, {
        "key": "transitionFps",
        "type": "int",
        "min": 0,
        "max": 240,
        "default": 0,
        "label": I18n.t("config.wallpaper.transition_fps"),
        "comment": I18n.t("config.wallpaper.transition_fps_comment")
    }, {
        "header": I18n.t("config.wallpaper.header_recents", "Recientes")
    }, {
        "key": "recents",
        "type": "list",
        "separator": "|",
        "default": [],
        "comment": I18n.t("config.wallpaper.recents_comment", "Últimos wallpapers aplicados (uso interno, no editar manualmente)"),
        "internal": true
    }]
    property bool enableParallax: true
    property int zoomPercent: 110
    property string direction: "horizontal"
    property bool autoVertical: true
    property bool reverseDirection: false
    property string wallpaperDir: "$XDG_PICTURES_DIR/Wallpapers"
    property string sortOrder: "date_desc"
    property string transitionType: "fade"
    property int transitionDuration: 250
    property int transitionFps: 0
    property var recents: []

    // ── XDG User Dirs Parser & Path Resolver ──────────────────────────────
    FileView {
        id: xdgDirsFile
        path: (Quickshell.env("HOME") || "") + "/.config/user-dirs.dirs"
    }

    readonly property var xdgDirs: {
        var dirs = {}
        var home = Quickshell.env("HOME") || ""
        if (xdgDirsFile.text() !== "") {
            var lines = xdgDirsFile.text().split("\n")
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim()
                var match = line.match(/^XDG_([A-Z_]+)_DIR\s*=\s*"([^"]+)"/)
                if (match) {
                    var val = match[2].replace("$HOME", home).replace("${HOME}", home)
                    dirs[match[1]] = val
                }
            }
        }
        return dirs
    }

    function resolvePath(path) {
        if (!path) return ""
        var p = path.trim()
        var home = Quickshell.env("HOME") || ""

        if (p === "~") return home
        if (p.startsWith("~/")) {
            p = home + p.substring(1)
        }
        p = p.replace(/\$HOME/g, home).replace(/\$\{HOME\}/g, home)

        for (var key in xdgDirs) {
            var val = xdgDirs[key]
            var regex = new RegExp("\\$XDG_" + key + "_DIR", "g")
            var regexCurly = new RegExp("\\$\\{XDG_" + key + "_DIR\\}", "g")
            p = p.replace(regex, val).replace(regexCurly, val)
        }
        p = p.replace(/\$([A-Za-z0-9_]+)/g, function(match, name) {
            var envVal = Quickshell.env(name)
            return envVal ? envVal : match
        })
        return p
    }

    readonly property string resolvedWallpaperDir: resolvePath(wallpaperDir)

    // ── Configuraciones por monitor ───────────────────────────────────────
    property var monitorWallpapers: ({})
    property var monitorMasks: ({})
    property var monitorParallax: ({})
    property var monitorZoom: ({})

    function getWallpaperForMonitor(monName) {
        if (monName && monitorWallpapers && (monName in monitorWallpapers) && monitorWallpapers[monName] !== "") {
            return monitorWallpapers[monName];
        }
        return "";
    }

    function getMaskForMonitor(monName) {
        if (monName && monitorMasks && (monName in monitorMasks) && monitorMasks[monName] !== "") {
            return monitorMasks[monName];
        }
        return "";
    }

    function isParallaxEnabledFor(monName) {
        if (!enableParallax) return false;
        if (monName && monitorParallax && (monName in monitorParallax)) {
            return monitorParallax[monName];
        }
        return enableParallax;
    }

    function getZoomForMonitor(monName) {
        if (monName && monitorZoom && (monName in monitorZoom)) {
            return monitorZoom[monName];
        }
        return zoomPercent;
    }

    function setMonitorWallpaper(monName, path) {
        if (!monName) return;
        var map = Object.assign({}, root.monitorWallpapers);
        map[monName] = path;
        root.monitorWallpapers = map;
        _persistMonitorKey("monitor." + monName + ".wallpaper", path);
    }

    function setMonitorMask(monName, path) {
        if (!monName) return;
        var map = Object.assign({}, root.monitorMasks);
        map[monName] = path;
        root.monitorMasks = map;
        _persistMonitorKey("monitor." + monName + ".mask", path);
    }

    function setMonitorParallax(monName, enabled) {
        if (!monName) return;
        var map = Object.assign({}, root.monitorParallax);
        map[monName] = enabled;
        root.monitorParallax = map;
        _persistMonitorKey("monitor." + monName + ".enableParallax", enabled ? "true" : "false");
    }

    function setMonitorZoom(monName, zoom) {
        if (!monName) return;
        var map = Object.assign({}, root.monitorZoom);
        map[monName] = zoom;
        root.monitorZoom = map;
        _persistMonitorKey("monitor." + monName + ".zoomPercent", zoom.toString());
    }

    function _persistMonitorKey(key, value) {
        saveMonitorKeyProc.keyToSave = key;
        saveMonitorKeyProc.valToSave = value;
        saveMonitorKeyProc.running = false;
        saveMonitorKeyProc.running = true;
    }

    function postApply(raw) {
        if (!raw) return;
        var mWp = {};
        var mMk = {};
        var mPar = {};
        var mZoom = {};
        for (var k in raw) {
            var match = k.match(/^monitor\.([^.]+)\.(.+)$/);
            if (match) {
                var mon = match[1];
                var prop = match[2];
                if (prop === "wallpaper") {
                    mWp[mon] = raw[k];
                } else if (prop === "mask") {
                    mMk[mon] = raw[k];
                } else if (prop === "enableParallax") {
                    mPar[mon] = (raw[k] === "true" || raw[k] === true);
                } else if (prop === "zoomPercent") {
                    mZoom[mon] = parseInt(raw[k], 10) || 110;
                }
            }
        }
        root.monitorWallpapers = mWp;
        root.monitorMasks = mMk;
        root.monitorParallax = mPar;
        root.monitorZoom = mZoom;
    }

    Process {
        id: saveMonitorKeyProc
        property string keyToSave: ""
        property string valToSave: ""
        command: ["python3", "-B", "-c", "import os, sys, re\n" +
            "conf = os.path.expanduser('~/.config/quickshell/config/wallpaper.conf')\n" +
            "if len(sys.argv) >= 3 and os.path.exists(conf):\n" +
            "    k = sys.argv[1]\n    v = sys.argv[2]\n" +
            "    with open(conf, 'r', encoding='utf-8') as f: content = f.read()\n" +
            "    pat = rf'^{re.escape(k)}\\s*=.*$'\n" +
            "    if re.search(pat, content, re.M): content = re.sub(pat, f'{k} = {v}', content, flags=re.M)\n" +
            "    else: content = content.rstrip() + f'\\n{k} = {v}\\n'\n" +
            "    with open(conf, 'w', encoding='utf-8') as f: f.write(content)", keyToSave, valToSave]
        running: false
    }

    // Eje efectivo del parallax en el monitor primario.
    // "horizontal" | "vertical". Lo actualiza Background.qml (monitor primario).
    property string effectiveAxis: "horizontal"
    // Último style aplicado a theme.lua, para evitar escrituras/reloads redundantes.
    property string _lastAppliedStyle: ""
    // Style que se aplicaría AHORA, sin filtrar.
    readonly property string _desiredStyle: {
        var axis = root.effectiveAxis;
        var rev = root.reverseDirection;
        var base = (axis === "vertical") ? "slidevert" : "slide";
        return rev ? (base + " -100%") : base;
    }
    function _scheduleStyleApply() {
        styleDebounce.restart();
    }

    onReverseDirectionChanged: _scheduleStyleApply()
    onEffectiveAxisChanged: _scheduleStyleApply()

    ConfigBinder { target: root; configName: "wallpaper" }

    // ── Migración one-time: sort-pref.txt → wallpaper.conf ──────────────
    // Si el archivo legacy existe y recents está vacío, lee los paths,
    // los pone en recents (que dispara saveConfig → wallpaper.conf),
    // y elimina el archivo. Idempotente: si no existe, no hace nada.
    Process {
        id: migrateRecentsProc

        command: ["/bin/sh", "-c", "F=" + Quickshell.env("HOME") + "/.config/quickshell/wallpaper_selector/sort-pref.txt; " + "if [ -f \"$F\" ]; then " + "  cat \"$F\" 2>/dev/null | grep -v '^$' | head -3 | paste -sd '|' -; " + "  rm -f \"$F\"; " + "fi"]
        running: true

        stdout: SplitParser {
            onRead: (line) => {
                var s = line.trim();
                if (s !== "" && root.recents.length === 0)
                    root.recents = ConfigIO.toList(s, "|", []);

            }
        }

    }

    // ── Sync animation style de Hyprland ───────────────────────────────────
    // Cuando cambia effectiveAxis o reverseDirection, se edita theme.lua
    // (hl.animation workspaces style) y se dispara hyprctl reload.
    // Debounce 400ms para coalescer cambios rápidos (scroll de wallpapers).
    Timer {
        id: styleDebounce

        interval: 400
        repeat: false
        onTriggered: {
            var s = root._desiredStyle;
            if (s === root._lastAppliedStyle)
                return ;

            root._lastAppliedStyle = s;
            var home = Quickshell.env("HOME");
            themeStyleProc.command = ["/bin/sh", "-c", "F=\"" + home + "/.config/hypr/theme.lua\"; " + "if [ ! -f \"$F\" ]; then " + "  echo \"[wallpaper] theme.lua no existe en $F\" >&2; exit 1; " + "fi; " + "if ! grep -q 'leaf = \"workspaces\"' \"$F\"; then " + "  echo \"[wallpaper] hl.animation workspaces no encontrada en $F\" >&2; exit 1; " + "fi; " + "if grep -qE 'leaf = \"workspaces\"[^}]*style = \"" + s + "\"' \"$F\"; then " + "  echo \"[wallpaper] style ya es " + s + ", no-op\"; exit 0; " + "fi; " + "sed -i.bak -E 's/(leaf = \"workspaces\"[^}]*style = \")[^\"]*(\"[^}]*})/\\1" + s + "\\2/' \"$F\" " + "  && hyprctl reload " + "  && echo \"[wallpaper] theme.lua style -> " + s + "\" " + "  || echo \"[wallpaper] sed/reload falló\" >&2"];
            themeStyleProc.running = true;
        }
    }

    Process {
        id: themeStyleProc

        command: ["/bin/sh", "-c", "true"]
        running: false
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                console.warn("[wallpaper] themeStyleProc exit=" + exitCode);
                root._lastAppliedStyle = "";
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return console.log(line);
            }
        }

        stderr: SplitParser {
            onRead: (line) => {
                return console.warn(line);
            }
        }

    }

}
