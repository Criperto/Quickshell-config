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
import Quickshell.Hyprland
import CripertoShell 1.0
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
        "type": "directory",
        "multiple": true,
        "default": "$XDG_PICTURES_DIR/Wallpapers:/usr/share/wallpapers",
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
    property string wallpaperDir: "$XDG_PICTURES_DIR/Wallpapers:/usr/share/wallpapers"
    property string sortOrder: "date_desc"
    property string transitionType: "fade"
    property int transitionDuration: 250
    property int transitionFps: 0
    property var recents: []

    // ── Runtime State para el Selector Dinámico e Integrado ─────────────────
    property bool selectorActive: false
    property bool selectorExiting: false
    property bool selectorLoaded: false
    property bool originalAspectMode: false
    property string activeSelectorMonitor: ""
    property string previewPath: ""
    property bool applyingFromSelector: false
    property bool isApplying: false
    property var savedWorkspacesByMonitor: ({})
    property var selectorItems: []
    property int recentCount: 0
    property int globalIndex: 0

    // ── 3D Tilt State para el modo Preview ──────────────────────────────────
    property rect activePreviewRect: Qt.rect(0, 0, 0, 0)
    property real previewTiltX: 0.0
    property real previewTiltY: 0.0
    property bool previewTiltActive: false

    function resetPreviewTilt() {
        if (root.previewTiltX !== 0.0) root.previewTiltX = 0.0;
        if (root.previewTiltY !== 0.0) root.previewTiltY = 0.0;
        if (root.previewTiltActive) root.previewTiltActive = false;
    }

    function toggleOriginalAspectMode() {
        if (!root.selectorActive) return;
        root.resetPreviewTilt();
        root.originalAspectMode = !root.originalAspectMode;
    }

    function setOriginalAspectMode(active) {
        if (!root.selectorActive) return;
        if (root.originalAspectMode !== active) {
            root.resetPreviewTilt();
            root.originalAspectMode = active;
        }
    }

    // ── Helper: Cálculo dinámico de workspace vacío no asignado por monitor ──
    function getEmptyWorkspaceForMonitor(monName, monIndex) {
        var occupied = (typeof HyprlandEvents !== "undefined" && HyprlandEvents.getOccupiedWorkspacesMap) ? (HyprlandEvents.getOccupiedWorkspacesMap() || {}) : {};
        var assigned = (typeof OverviewState !== "undefined" && OverviewState.workspaceMonitors) ? OverviewState.workspaceMonitors : {};
        var connectedMonNames = {};
        var mons = (typeof Hyprland !== "undefined" && Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : [];
        for (var i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name) connectedMonNames[mons[i].name] = true;
        }

        var maxAssigned = 10;
        for (var wsIdStr in assigned) {
            var targetMon = assigned[wsIdStr];
            if (connectedMonNames[targetMon]) {
                var wId = parseInt(wsIdStr, 10);
                if (!isNaN(wId) && wId > maxAssigned) {
                    maxAssigned = wId;
                }
            }
        }

        var candidate = maxAssigned + 1 + (monIndex || 0);
        while (occupied[candidate] || (assigned[candidate] && connectedMonNames[assigned[candidate]])) {
            candidate++;
        }
        return candidate;
    }

    // ── Helper: Ejecución atómica de comandos Hyprland Lua ──────────────────
    function execHyprlandLua(luaCode) {
        if (!luaCode || luaCode.trim() === "") return;
        Quickshell.execDetached(["hyprctl", "eval", luaCode]);
    }

    // ── Apertura y Cierre del Selector ──────────────────────────────────────
    function openSelector() {
        if (root.selectorActive) return;

        root.refreshMonitorWallpapers();

        var focusedMon = (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
            ? Hyprland.focusedMonitor.name
            : ((Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0].name : "");
        root.activeSelectorMonitor = focusedMon;

        // Guardar workspaces actuales de todos los monitores conectados
        var savedWs = {};
        var mons = (typeof Hyprland !== "undefined" && Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : [];
        var luaParts = [
            "hl.config({ decoration = { active_opacity = 0.0, inactive_opacity = 0.0 } })"
        ];

        for (var i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name) {
                var curId = (mons[i].activeWorkspace && mons[i].activeWorkspace.id) ? mons[i].activeWorkspace.id : 1;
                savedWs[mons[i].name] = curId;
                var emptyWs = root.getEmptyWorkspaceForMonitor(mons[i].name, i);
                luaParts.push("hl.dispatch(hl.dsp.focus({ monitor = '" + mons[i].name + "' }))");
                luaParts.push("hl.dispatch(hl.dsp.focus({ workspace = " + emptyWs + " }))");
            }
        }

        if (focusedMon !== "") {
            luaParts.push("hl.dispatch(hl.dsp.focus({ monitor = '" + focusedMon + "' }))");
        }

        root.savedWorkspacesByMonitor = savedWs;
        root.execHyprlandLua(luaParts.join("; "));

        deferredScanTimer.restart();
        unloadTimer.stop();
        exitSequenceTimer.stop();
        root.selectorExiting = false;
        root.selectorLoaded = true;
        root.selectorActive = true;
    }

    Timer {
        id: deferredScanTimer
        interval: 24
        repeat: false
        onTriggered: root.scanSelectorItems()
    }

    function closeSelector() {
        if (!root.selectorActive && !root.selectorLoaded) return;
        if (root.selectorExiting) return;

        root.resetPreviewTilt();
        root.originalAspectMode = false;
        root.selectorActive = false;
        root.selectorExiting = true;
        previewDebounceTimer.stop();
        root.previewPath = "";
        root.isApplying = false;

        exitSequenceTimer.restart();
    }

    function toggleSelector() {
        if (root.selectorActive) root.closeSelector();
        else root.openSelector();
    }

    Timer {
        id: exitSequenceTimer
        interval: 180
        repeat: false
        onTriggered: {
            if (typeof HyprlandConfig !== "undefined" && HyprlandConfig.snapWindowMove) {
                HyprlandConfig.snapWindowMove();
            }

            var mons = (typeof Hyprland !== "undefined" && Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : [];
            var luaParts = [
                "hl.config({ decoration = { active_opacity = 1.0, inactive_opacity = 1.0 } })"
            ];

            for (var i = 0; i < mons.length; i++) {
                var mName = mons[i].name;
                if (root.savedWorkspacesByMonitor[mName]) {
                    luaParts.push("hl.dispatch(hl.dsp.focus({ monitor = '" + mName + "' }))");
                    luaParts.push("hl.dispatch(hl.dsp.focus({ workspace = " + root.savedWorkspacesByMonitor[mName] + " }))");
                }
            }

            if (root.activeSelectorMonitor !== "") {
                luaParts.push("hl.dispatch(hl.dsp.focus({ monitor = '" + root.activeSelectorMonitor + "' }))");
            }

            if (luaParts.length > 0) {
                root.execHyprlandLua(luaParts.join("; "));
            }

            root.selectorExiting = false;
            unloadTimer.restart();
        }
    }

    Timer {
        id: unloadTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (!root.selectorActive && !root.selectorExiting) {
                root.selectorLoaded = false;
                root.selectorItems = [];
                root.applyingFromSelector = false;
                root.isApplying = false;
            }
        }
    }

    // ── Navegación en el Carrusel ───────────────────────────────────────────
    Timer {
        id: previewDebounceTimer
        interval: 35
        repeat: false
        onTriggered: root._doUpdatePreview()
    }

    function nextItem() {
        if (root.selectorItems.length === 0) return;
        if (root.globalIndex < root.selectorItems.length - 1) {
            root.globalIndex++;
            root._updatePreview(false);
        }
    }

    function prevItem() {
        if (root.selectorItems.length === 0) return;
        if (root.globalIndex > 0) {
            root.globalIndex--;
            root._updatePreview(false);
        }
    }

    function selectIndex(idx) {
        if (idx >= 0 && idx < root.selectorItems.length) {
            root.globalIndex = idx;
            root._updatePreview(true);
        }
    }

    function _updatePreview(immediate) {
        if (immediate) {
            previewDebounceTimer.stop();
            root._doUpdatePreview();
        } else {
            previewDebounceTimer.restart();
        }
    }

    function _doUpdatePreview() {
        if (root.globalIndex >= 0 && root.globalIndex < root.selectorItems.length) {
            root.previewPath = root.selectorItems[root.globalIndex];
        } else {
            root.previewPath = "";
        }
    }

    function applyCurrent() {
        previewDebounceTimer.stop();
        if (root.isApplying || root.selectorItems.length === 0) return;
        var p = root.previewPath || root.selectorItems[root.globalIndex];
        if (!p) return;

        // Salir inmediatamente del modo de formato original al aplicar
        root.resetPreviewTilt();
        root.originalAspectMode = false;

        root.isApplying = true;
        root.applyingFromSelector = true;

        applyWallpaperProc.targetPath = p;
        applyWallpaperProc.targetMonitor = root.activeSelectorMonitor;
        applyWallpaperProc.running = false;
        applyWallpaperProc.running = true;
    }

    function finishSelectorSession() {
        if (root.selectorActive) {
            root.closeSelector();
        }
    }

    // ── Actualización de Recientes con Límite de 15 ─────────────────────────
    function addToRecents(path) {
        if (!path || path.trim() === "") return;
        var updated = [path];
        var curRecents = root.recents || [];
        for (var i = 0; i < curRecents.length && updated.length < 15; i++) {
            if (curRecents[i] !== path) {
                updated.push(curRecents[i]);
            }
        }
        root.recents = updated;
    }

    // ── Escaneo y Filtrado de Wallpapers ────────────────────────────────────
    function scanSelectorItems() {
        var dirs = root.resolvePaths(root.wallpaperDir);
        if (!dirs || dirs.length === 0) {
            root.selectorItems = [];
            return;
        }

        root.refreshMonitorWallpapers();

        // 1. Filtrar las primeras 3 recientes
        var rawRecents = (root.recents || []).slice(0, 3);

        // 2. Agregar los wallpapers actuales de todas las pantallas conectadas si no están ya en la lista
        var screens = Quickshell.screens || [];
        var curMons = root.monitorWallpapers || {};
        for (var s = 0; s < screens.length; s++) {
            var mName = screens[s] ? screens[s].name : "";
            if (mName && curMons[mName]) {
                var sWp = curMons[mName].trim();
                if (sWp !== "" && rawRecents.indexOf(sWp) === -1) {
                    rawRecents.push(sWp);
                }
            }
        }
        for (var monKey in curMons) {
            var wPath = (curMons[monKey] || "").trim();
            if (wPath !== "" && rawRecents.indexOf(wPath) === -1) {
                rawRecents.push(wPath);
            }
        }

        if (rawRecents.length > 0) {
            validateRecentsProc.targetRecents = rawRecents;
            var parts = [];
            for (var r = 0; r < rawRecents.length; r++) {
                parts.push("test -f '" + rawRecents[r].replace(/'/g, "'\\''") + "' && echo '" + rawRecents[r].replace(/'/g, "'\\''") + "'");
            }
            validateRecentsProc.command = ["/bin/sh", "-c", parts.join("; ")];
            validateRecentsProc.running = false;
            validateRecentsProc.running = true;
        } else {
            validateRecentsProc.validRecents = [];
            root._runFindProc([]);
        }
    }

    Process {
        id: validateRecentsProc
        property var targetRecents: []
        property var validRecents: []
        command: ["/bin/sh", "-c", "true"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim();
                if (p !== "") validateRecentsProc.validRecents.push(p);
            }
        }
        onRunningChanged: {
            if (running) {
                validRecents = [];
            } else {
                root._runFindProc(validRecents);
            }
        }
    }

    function _runFindProc(validRecents) {
        var dirs = root.resolvePaths(root.wallpaperDir);
        if (!dirs || dirs.length === 0) {
            findProc.validRecents = validRecents || [];
            findProc.collectedFiles = [];
            findProc.command = ["/bin/sh", "-c", "true"];
            findProc.running = false;
            findProc.running = true;
            return;
        }

        var findSuffix = "";
        switch (root.sortOrder) {
            case "name_asc":  findSuffix = " | awk '!seen[$0]++' | sort"; break;
            case "name_desc": findSuffix = " | awk '!seen[$0]++' | sort -r"; break;
            case "date_desc": findSuffix = " -printf '%T@ %p\\n' | awk '{ p=$0; sub(/^[^ ]+ /, \"\", p); if (!seen[p]++) print }' | sort -rn | cut -d' ' -f2-"; break;
            case "date_asc":  findSuffix = " -printf '%T@ %p\\n' | awk '{ p=$0; sub(/^[^ ]+ /, \"\", p); if (!seen[p]++) print }' | sort -n | cut -d' ' -f2-"; break;
            case "random":    findSuffix = " | awk '!seen[$0]++' | shuf"; break;
            default:          findSuffix = " | awk '!seen[$0]++' | sort"; break;
        }

        var script =
            "valid_dirs=()\n" +
            "for d in \"$@\"; do\n" +
            "    [ -d \"$d\" ] && valid_dirs+=(\"$d\")\n" +
            "done\n" +
            "[ ${#valid_dirs[@]} -eq 0 ] && exit 0\n" +
            "find -L \"${valid_dirs[@]}\" -type f ! -path '*/.*' \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp' \\)" + findSuffix;

        findProc.validRecents = validRecents;
        findProc.command = ["/bin/bash", "-c", script, "bash"].concat(dirs);
        findProc.running = false;
        findProc.running = true;
    }

    Process {
        id: findProc
        property var validRecents: []
        property var collectedFiles: []
        command: ["/bin/sh", "-c", "true"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim();
                if (p !== "") findProc.collectedFiles.push(p);
            }
        }
        onRunningChanged: {
            if (running) {
                collectedFiles = [];
            } else {
                var rec = validRecents || [];
                var recMap = {};
                for (var i = 0; i < rec.length; i++) recMap[rec[i]] = true;

                var filtered = [];
                for (var j = 0; j < collectedFiles.length; j++) {
                    if (!recMap[collectedFiles[j]]) {
                        filtered.push(collectedFiles[j]);
                    }
                }

                var fullList = rec.concat(filtered);
                root.selectorItems = fullList;
                root.recentCount = rec.length;

                // Buscar el índice del wallpaper actualmente activo en el monitor enfocado
                var curWp = root.getWallpaperForMonitor(root.activeSelectorMonitor);
                var foundIdx = -1;
                if (curWp) {
                    for (var k = 0; k < fullList.length; k++) {
                        if (fullList[k] === curWp) {
                            foundIdx = k;
                            break;
                        }
                    }
                }
                root.globalIndex = (foundIdx >= 0) ? foundIdx : 0;
                root._updatePreview(true);
            }
        }
    }

    Process {
        id: applyWallpaperProc
        property string targetPath: ""
        property string targetMonitor: ""
        command: {
            var home = Quickshell.env("HOME") || "";
            var script = (Quickshell.shellDir ?? ((Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")) + "/quickshell/CripertoShell")) + "/scripts/wallpaper.sh";
            var args = [script];
            if (targetMonitor !== "") {
                args.push("-m", targetMonitor);
            }
            args.push(targetPath);
            return args;
        }
        running: false
        onExited: exitCode => {
            root.isApplying = false;
            if (exitCode === 0) {
                root.addToRecents(targetPath);
                root.refreshMonitorWallpapers();
            }
            // Fallback de seguridad por si Background ya estaba en la misma imagen
            fallbackExitTimer.restart();
        }
    }

    Timer {
        id: fallbackExitTimer
        interval: 650
        repeat: false
        onTriggered: {
            if (root.selectorActive && root.applyingFromSelector) {
                root.finishSelectorSession();
            }
        }
    }

    // Seguimiento dinámico de foco y cambios de monitor
    Connections {
        target: HyprlandEvents
        function onFocusedMonChanged() {
            if (root.selectorActive) {
                var mon = (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : "";
                if (mon && mon !== root.activeSelectorMonitor) {
                    root.activeSelectorMonitor = mon;
                    var curWp = root.getWallpaperForMonitor(mon);
                    if (curWp) {
                        for (var i = 0; i < root.selectorItems.length; i++) {
                            if (root.selectorItems[i] === curWp) {
                                root.globalIndex = i;
                                root._updatePreview(true);
                                break;
                            }
                        }
                    }
                }
            }
        }
        function onMonitorChanged() {
            root.refreshMonitorWallpapers();
        }
    }

    Process {
        id: readMonitorCachesProc
        command: ["python3", "-B", "-c", "import os, glob, json\n" +
            "cache_dir = os.path.expanduser('~/.cache/qs-wallpaper')\n" +
            "res = {}\n" +
            "for f in glob.glob(cache_dir + '/current_*'):\n" +
            "    b = os.path.basename(f)\n" +
            "    if not b.startswith('current_mask') and b.startswith('current_') and 'alpha' not in b and 'lock' not in b:\n" +
            "        m = b[8:]\n" +
            "        try:\n" +
            "            p = open(f).read().strip()\n" +
            "            if p: res[m] = p\n" +
            "        except Exception: pass\n" +
            "print(json.dumps(res))\n"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                try {
                    var parsed = JSON.parse(line.trim());
                    var merged = Object.assign({}, root.monitorWallpapers, parsed);
                    root.monitorWallpapers = merged;
                } catch (e) {}
            }
        }
    }

    function refreshMonitorWallpapers() {
        readMonitorCachesProc.running = false;
        readMonitorCachesProc.running = true;
    }

    Component.onCompleted: {
        root.refreshMonitorWallpapers();
    }

    // ── XDG User Dirs Parser & Path Resolver ──────────────────────────────
    FileView {
        id: xdgDirsFile
        path: (Quickshell.env("HOME") || "") + "/.config/user-dirs.dirs"
        printErrors: false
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
        if (p.length > 1) {
            p = p.replace(/\/+$/, "")
        }
        return p
    }

    function resolvePaths(rawDirs) {
        if (!rawDirs) return []
        var parts = String(rawDirs).split(/[:;]/)
        var out = []
        for (var i = 0; i < parts.length; i++) {
            var resolved = resolvePath(parts[i])
            if (resolved && resolved.trim() !== "") {
                out.push(resolved.trim())
            }
        }
        return out
    }

    readonly property string resolvedWallpaperDir: resolvePaths(wallpaperDir).join(" : ")

    // ── Configuraciones por monitor ───────────────────────────────────────
    property var monitorWallpapers: ({})
    property var monitorMasks: ({})
    property var monitorParallax: ({})
    property var monitorZoom: ({})

    readonly property string activeMonitorWallpaper: {
        var mon = activeSelectorMonitor;
        var map = monitorWallpapers;
        if (mon && map && (mon in map)) return map[mon];
        return "";
    }

    function isTransparentFormat(filePath) {
        if (!filePath) return false;
        var lower = filePath.toLowerCase();
        return lower.endsWith(".png") || lower.endsWith(".webp") || lower.endsWith(".svg") || lower.endsWith(".gif");
    }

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
            "cfg_dir = os.environ.get('XDG_CONFIG_HOME', os.path.expanduser('~/.config'))\n" +
            "conf = os.path.join(cfg_dir, 'cripertoshell', 'wallpaper.conf')\n" +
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
            themeStyleProc.command = ["python3", "-B", "-c",
                "import os, re, subprocess, sys\n" +
                "s = sys.argv[1]\n" +
                "subprocess.run(['hyprctl', 'eval', f'hl.animation({{ leaf = \"workspaces\", enabled = true, speed = 7, bezier = \"menu_decel\", style = \"{s}\" }})'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n" +
                "p = os.path.expanduser('~/.config/hypr/user_settings.lua')\n" +
                "if os.path.exists(p):\n" +
                "    line = f'hl.animation({{ leaf = \"workspaces\", enabled = true, speed = 7, bezier = \"menu_decel\", style = \"{s}\" }})\\n'\n" +
                "    content = open(p, 'r', encoding='utf-8').read()\n" +
                "    if 'leaf = \"workspaces\"' in content:\n" +
                "        content = re.sub(r'hl\\.animation\\(\\{\\s*leaf\\s*=\\s*\"workspaces\"[^\\n]+\\n', line, content)\n" +
                "    else:\n" +
                "        content = content.rstrip() + '\\n\\n' + line\n" +
                "    with open(p, 'w', encoding='utf-8') as f: f.write(content)\n",
                s
            ];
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
