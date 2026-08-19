// DisplaysState.qml — estado y operaciones sobre monitores Hyprland.
// Sondea `hyprctl monitors all -j` y expone un modelo normalizado.
// Permite aplicar cambios en vivo via `hyprctl keyword monitor ...` y
// persistir reescribiendo ~/.config/hypr/monitors.lua y workspaces.lua
// con la API global `hl.monitor({...})` / `hl.workspace_rule({...})` del
// loader Lua introducido en Hyprland 0.55.
// Inspirado en nwg-piotr/nwg-displays (rama main, soporte Lua Hyprland).

import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
pragma Singleton

Singleton {
    // emitido tras refresh()
    // ── Parsers ──────────────────────────────────────────────────────────
    // ── Aplicar en vivo (hyprctl keyword monitor) ───────────────────────
    // ── Persistencia (escribir Lua) ──────────────────────────────────────
    // ── Setters por índice (la vista los usa para actualizar el modelo) ─

    id: root

    // ── Auto-Refresh Reactivo ante Hotplug / Unplug de Monitores ────────────
    Timer {
        id: autoRefreshDebounce
        interval: 300
        repeat: false
        onTriggered: root.refresh()
    }

    Connections {
        target: HyprlandEvents
        function onMonitorChanged() {
            autoRefreshDebounce.restart()
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            autoRefreshDebounce.restart()
        }
    }

    // ── Paths ────────────────────────────────────────────────────────────
    readonly property string hyprDir: Quickshell.env("HOME") + "/.config/hypr"
    readonly property string monitorsLuaPath: hyprDir + "/monitors.lua"
    readonly property string workspacesLuaPath: hyprDir + "/workspaces.lua"
    // ── Modelo ───────────────────────────────────────────────────────────
    // Cada entry: { name, description, make, model, serial,
    //               width, height, refresh, x, y, scale, transform,
    //               vrr, dpms, mirror, bitdepth, focused, disabled,
    //               availableModes: [{w,h,r}], modesText: ["WxH@R.RRHz"] }
    property var monitors: []
    property int monitorsVersion: 0
    property var monitorNames: []
    property int workspacesVersion: 0
    readonly property string sunsetConfPath: hyprDir + "/hyprsunset.conf"
    property bool sunsetEnabled: false
    property bool sunsetScheduled: false
    property int sunsetTemp: 6600
    property int sunsetGamma: 100
    property int sunsetStartHour: 21
    property int sunsetStartMin: 0
    property int sunsetEndHour: 7
    property int sunsetEndMin: 0
    property int sunsetNightTemp: 3500
    // Temperatura independiente del filtro azul (modo siempre activo)
    // Separada de sunsetTemp (calibración general)
    property int sunsetFilterTemp: 3500
    // Temperatura actualmente mostrada por hyprsunset (para transiciones suaves)
    property int _sunsetDisplayTemp: 6600
    property bool _isParsing: false
    property string _monitorsSnapshot: ""
    property string _workspaceRulesSnapshot: ""
    property string _sunsetEnabledSnapshot: "false"
    property string _sunsetScheduledSnapshot: "false"
    property int _sunsetTempSnapshot: 6600
    property int _sunsetGammaSnapshot: 100
    property int _sunsetStartHourSnapshot: 21
    property int _sunsetStartMinSnapshot: 0
    property int _sunsetEndHourSnapshot: 7
    property int _sunsetEndMinSnapshot: 0
    property int _sunsetNightTempSnapshot: 3500
    property int _sunsetFilterTempSnapshot: 3500
    readonly property bool hasChanges: {
        monitorsVersion;
        workspacesVersion;
        return (JSON.stringify(monitors) !== _monitorsSnapshot) || (JSON.stringify(workspaceRules) !== _workspaceRulesSnapshot);
    }
    // Mapeo transform → string nwg
    readonly property var transformLabels: ({
        "0": "normal",
        "1": "90",
        "2": "180",
        "3": "270",
        "4": "flipped",
        "5": "flipped-90",
        "6": "flipped-180",
        "7": "flipped-270"
    })
    readonly property var transformCodes: ({
        "normal": 0,
        "90": 1,
        "180": 2,
        "270": 3,
        "flipped": 4,
        "flipped-90": 5,
        "flipped-180": 6,
        "flipped-270": 7
    })
    // ── Workspaces (1..10) ───────────────────────────────────────────────
    // Cada entry: { id: 1..10, monitor: "HDMI-A-1", isDefault: true|false }
    property var workspaceRules: []

    // ── Refresh ──────────────────────────────────────────────────────────
    signal monitorsLoaded()

    function refresh() {
        listProc.buf = "";
        listProc.running = true;
    }

    function _parseMonitors(jsonText) {
        var arr;
        try {
            arr = JSON.parse(jsonText);
        } catch (e) {
            console.warn("DisplaysState: bad json", e);
            return ;
        }
        if (!Array.isArray(arr))
            return ;

        var out = [];
        for (var i = 0; i < arr.length; i++) {
            var m = arr[i];
            var modesText = m.availableModes || [];
            var avail = [];
            for (var k = 0; k < modesText.length; k++) {
                var s = String(modesText[k]);
                // Formato "1920x1080@60.00Hz"
                var withoutHz = s.endsWith("Hz") ? s.slice(0, -2) : s;
                var atIdx = withoutHz.indexOf("@");
                if (atIdx < 0)
                    continue;

                var wh = withoutHz.substring(0, atIdx).split("x");
                var r = withoutHz.substring(atIdx + 1);
                if (wh.length !== 2)
                    continue;

                avail.push({
                    "w": parseInt(wh[0], 10),
                    "h": parseInt(wh[1], 10),
                    "r": parseFloat(r)
                });
            }
            var tCode = (typeof m.transform === "number") ? m.transform : 0;
            var tStr = root.transformLabels[tCode] || "normal";
            var mirror = (m.mirrorOf && m.mirrorOf !== "none") ? String(m.mirrorOf) : "";
            var bit10 = (m.currentFormat === "XRGB2101010" || m.currentFormat === "XBGR2101010");
            out.push({
                "name": String(m.name || ""),
                "description": String(m.description || ""),
                "make": String(m.make || ""),
                "model": String(m.model || ""),
                "serial": String(m.serial || ""),
                "width": parseInt(m.width || 0, 10),
                "height": parseInt(m.height || 0, 10),
                "refresh": Math.round((m.refreshRate || 0) * 100) / 100,
                "x": parseInt(m.x || 0, 10),
                "y": parseInt(m.y || 0, 10),
                "scale": parseFloat(m.scale || 1),
                "transform": tStr,
                "vrr": !!m.vrr,
                "dpms": m.dpmsStatus !== false,
                "mirror": mirror,
                "bitdepth": bit10,
                "focused": !!m.focused,
                "disabled": !!m.disabled,
                "availableModes": avail,
                "modesText": modesText.slice()
            });
        }
        root.monitors = out;
        var names = [];
        for (var i = 0; i < out.length; i++) {
            names.push(out[i].name);
        }
        if (JSON.stringify(names) !== JSON.stringify(root.monitorNames))
            root.monitorNames = names;

    }

    // Parsea líneas hl.monitor({...}) buscando output/mirror.
    function _applyMirrorFromLua(luaText) {
        if (!luaText)
            return ;

        var byName = {
        };
        for (var i = 0; i < root.monitors.length; i++) byName[root.monitors[i].name] = root.monitors[i]
        // Cada bloque hl.monitor({ ... })
        var blocks = luaText.split("hl.monitor");
        for (var b = 1; b < blocks.length; b++) {
            var blk = blocks[b];
            var endIdx = blk.indexOf("})");
            if (endIdx < 0)
                continue;

            var body = blk.substring(0, endIdx);
            var outMatch = body.match(/output\s*=\s*["']([^"']+)["']/);
            var mirMatch = body.match(/mirror\s*=\s*["']([^"']+)["']/);
            if (!outMatch)
                continue;

            var name = outMatch[1];
            if (mirMatch && byName[name]) {
                // Solo sobrescribimos si la mirror del IPC vino vacía.
                if (!byName[name].mirror)
                    byName[name].mirror = mirMatch[1];

            }
        }
        // Reasignar para disparar onChange en QML.
        root.monitors = root.monitors.slice();
    }

    function _parseWorkspacesLua(luaText) {
        var rules = [];
        for (var i = 1; i <= 10; i++) rules.push({
            "id": i,
            "monitor": "",
            "isDefault": false
        })
        if (luaText) {
            var blocks = luaText.split("hl.workspace_rule");
            for (var b = 1; b < blocks.length; b++) {
                var blk = blocks[b];
                var endIdx = blk.indexOf("})");
                if (endIdx < 0)
                    continue;

                var body = blk.substring(0, endIdx);
                var monMatch = body.match(/monitor\s*=\s*["']([^"']+)["']/);
                var defMatch = body.match(/default\s*=\s*(true|\(i\s*==\s*1\)|i\s*==\s*1)/);
                // Workspace number explícito: workspace = "N"
                var wsMatch = body.match(/workspace\s*=\s*["']([0-9]+)["']/);
                if (wsMatch) {
                    var wsId = parseInt(wsMatch[1], 10);
                    if (isNaN(wsId) || wsId < 1 || wsId > 10)
                        continue;

                    rules[wsId - 1] = {
                        "id": wsId,
                        "monitor": monMatch ? monMatch[1] : "",
                        "isDefault": !!defMatch && defMatch[1] === "true"
                    };
                    continue;
                }
                // tostring(N) literal: workspace = tostring(5)
                var tsNumMatch = body.match(/workspace\s*=\s*tostring\(\s*([0-9]+)\s*\)/);
                if (tsNumMatch) {
                    var wsId2 = parseInt(tsNumMatch[1], 10);
                    if (isNaN(wsId2) || wsId2 < 1 || wsId2 > 10)
                        continue;

                    rules[wsId2 - 1] = {
                        "id": wsId2,
                        "monitor": monMatch ? monMatch[1] : "",
                        "isDefault": !!defMatch && defMatch[1] === "true"
                    };
                    continue;
                }
                // tostring(var) — for-loop con variable: expandir el rango del for
                if (body.match(/workspace\s*=\s*tostring\s*\(/)) {
                    var forMatch = blocks[b - 1].match(/for\s+\w+\s*=\s*(\d+)\s*,\s*(\d+)\s*do/);
                    if (!forMatch)
                        continue;

                    var from = parseInt(forMatch[1]), to = parseInt(forMatch[2]);
                    for (var k = from; k <= to; k++) {
                        if (k < 1 || k > 10)
                            continue;

                        var isDef = defMatch && (defMatch[1] === "true" || (defMatch[0].indexOf("== 1") >= 0 && k === 1));
                        rules[k - 1] = {
                            "id": k,
                            "monitor": monMatch ? monMatch[1] : "",
                            "isDefault": !!isDef
                        };
                    }
                }
            }
        }
        root.workspaceRules = rules;
        root.workspacesVersion++;
    }

    function _parseSunsetConf(text) {
        root._isParsing = true;
        var enabled = false;
        var scheduled = false;
        var temp = 6600;
        var gamma = 100;
        var startHour = 21, startMin = 0;
        var endHour = 7, endMin = 0;
        var nightTemp = 3500;
        var filterTemp = 3500;
        var nightGamma = 80;
        if (text) {
            // ── Leer metadatos guardados como comentarios especiales ──────
            // Formato: # qs-hours: HH:MM HH:MM
            var hoursCommentMatch = text.match(/# qs-hours:\s*(\d+):(\d+)\s+(\d+):(\d+)/);
            if (hoursCommentMatch) {
                startHour = parseInt(hoursCommentMatch[1], 10);
                startMin  = parseInt(hoursCommentMatch[2], 10);
                endHour   = parseInt(hoursCommentMatch[3], 10);
                endMin    = parseInt(hoursCommentMatch[4], 10);
            }
            // Formato: # qs-filter-temp: N
            var filterTempCommentMatch = text.match(/# qs-filter-temp:\s*(\d+)/);
            if (filterTempCommentMatch)
                filterTemp = parseInt(filterTempCommentMatch[1], 10);

            var profileRegex = /profile\s*\{([^}]+)\}/g;
            var match;
            var profiles = [];
            while ((match = profileRegex.exec(text)) !== null) {
                var body = match[1];
                var profile = {
                    "time": "00:00",
                    "identity": false,
                    "temperature": undefined,
                    "gamma": undefined
                };
                var timeMatch = body.match(/time\s*=\s*([0-9]+):([0-9]+)/);
                if (timeMatch)
                    profile.time = timeMatch[1] + ":" + timeMatch[2];

                var identityMatch = body.match(/identity\s*=\s*(true|false)/);
                if (identityMatch)
                    profile.identity = (identityMatch[1] === "true");

                var tempMatch = body.match(/temperature\s*=\s*([0-9]+)/);
                if (tempMatch)
                    profile.temperature = parseInt(tempMatch[1], 10);

                var gammaMatch = body.match(/gamma\s*=\s*([0-9.]+)/);
                if (gammaMatch) {
                    var gFloat = parseFloat(gammaMatch[1]);
                    if (gFloat <= 2)
                        profile.gamma = Math.round(gFloat * 100);
                    else
                        profile.gamma = Math.round(gFloat);
                }
                profiles.push(profile);
            }
            if (profiles.length > 0) {
                var isScheduled = false;
                var nightProfile = null;
                var dayProfile = null;
                for (var i = 0; i < profiles.length; i++) {
                    if (profiles[i].time !== "00:00")
                        isScheduled = true;

                    if (profiles[i].identity)
                        dayProfile = profiles[i];
                    else if (profiles[i].temperature !== undefined)
                        nightProfile = profiles[i];
                }
                if (isScheduled && (nightProfile || dayProfile)) {
                    scheduled = true;
                    enabled = true;
                    if (nightProfile) {
                        nightTemp = nightProfile.temperature;
                        if (nightProfile.gamma !== undefined)
                            gamma = nightProfile.gamma;

                        // Solo sobreescribir horas si NO había comentario qs-hours
                        if (!hoursCommentMatch) {
                            var timeParts = nightProfile.time.split(":");
                            if (timeParts.length === 2) {
                                startHour = parseInt(timeParts[0], 10);
                                startMin  = parseInt(timeParts[1], 10);
                            }
                        }
                    }
                    if (dayProfile) {
                        if (dayProfile.gamma !== undefined)
                            gamma = dayProfile.gamma;

                        if (!hoursCommentMatch) {
                            var dayTimeParts = dayProfile.time.split(":");
                            if (dayTimeParts.length === 2) {
                                endHour = parseInt(dayTimeParts[0], 10);
                                endMin  = parseInt(dayTimeParts[1], 10);
                            }
                        }
                    }
                } else if (profiles.length === 1) {
                    var single = profiles[0];
                    if (single.identity) {
                        enabled = false;
                    } else {
                        enabled = true;
                        if (single.temperature !== undefined) {
                            // En modo siempre activo, el perfil único guarda filterTemp
                            // temp (calibración) se mantiene en 6600 (identity) a menos
                            // que haya un comentario explícito en el futuro.
                            filterTemp = single.temperature;
                            temp = 6600;
                        }
                        if (single.gamma !== undefined)
                            gamma = single.gamma;
                    }
                }
            }
        }
        root.sunsetEnabled = enabled;
        root.sunsetScheduled = scheduled;
        root.sunsetTemp = temp;
        root.sunsetGamma = Math.max(20, gamma);
        root.sunsetStartHour = startHour;
        root.sunsetStartMin = startMin;
        root.sunsetEndHour = endHour;
        root.sunsetEndMin = endMin;
        root.sunsetNightTemp = nightTemp;
        root.sunsetFilterTemp = Math.max(1000, Math.min(filterTemp, temp === 6600 ? 10000 : temp));
        // Inicializar displayTemp con el estado real al arrancar
        root._sunsetDisplayTemp = (root.sunsetEnabled && !root.sunsetScheduled)
            ? root.sunsetFilterTemp
            : (root.sunsetTemp === 6600 ? 6600 : root.sunsetTemp);
        // Capture all snapshots at the end of parsing
        root._monitorsSnapshot = JSON.stringify(root.monitors);
        root._workspaceRulesSnapshot = JSON.stringify(root.workspaceRules);
        root._sunsetEnabledSnapshot = String(root.sunsetEnabled);
        root._sunsetScheduledSnapshot = String(root.sunsetScheduled);
        root._sunsetTempSnapshot = root.sunsetTemp;
        root._sunsetGammaSnapshot = root.sunsetGamma;
        root._sunsetStartHourSnapshot = root.sunsetStartHour;
        root._sunsetStartMinSnapshot = root.sunsetStartMin;
        root._sunsetEndHourSnapshot = root.sunsetEndHour;
        root._sunsetEndMinSnapshot = root.sunsetEndMin;
        root._sunsetNightTempSnapshot = root.sunsetNightTemp;
        root._sunsetFilterTempSnapshot = root.sunsetFilterTemp;
        root._isParsing = false;
    }

    function buildSunsetConf() {
        var lines = ["# Generated by Quickshell Config (DisplaysManager). Edit with care."];
        var pad = function pad(val) {
            var s = String(val);
            return s.length < 2 ? "0" + s : s;
        };
        // Siempre persistir horas (para recuperarlas aunque el modo sea siempre activo)
        lines.push("# qs-hours: " + pad(root.sunsetStartHour) + ":" + pad(root.sunsetStartMin) + " " + pad(root.sunsetEndHour) + ":" + pad(root.sunsetEndMin));
        // Persistir temperatura del filtro independiente
        lines.push("# qs-filter-temp: " + root.sunsetFilterTemp);
        if (!root.sunsetScheduled) {
            lines.push("profile {");
            lines.push("    time = 00:00");
            // En modo siempre activo: si el filtro está habilitado usar filterTemp,
            // si no, usar sunsetTemp (calibración). Identity = sin filtro de color.
            var activeTemp = root.sunsetEnabled ? root.sunsetFilterTemp : root.sunsetTemp;
            if (activeTemp !== 6600)
                lines.push("    temperature = " + activeTemp);
            else
                lines.push("    identity = true");
            var g = Math.max(20, root.sunsetGamma);
            var gFloat = (g / 100).toFixed(2);
            lines.push("    gamma = " + gFloat);
            lines.push("}");
        } else {
            var dayTime = pad(root.sunsetEndHour) + ":" + pad(root.sunsetEndMin);
            var nightTime = pad(root.sunsetStartHour) + ":" + pad(root.sunsetStartMin);
            // Daytime profile (calibración general)
            lines.push("profile {");
            lines.push("    time = " + dayTime);
            if (root.sunsetTemp !== 6600)
                lines.push("    temperature = " + root.sunsetTemp);
            else
                lines.push("    identity = true");
            var g = Math.max(20, root.sunsetGamma);
            var gFloat = (g / 100).toFixed(2);
            lines.push("    gamma = " + gFloat);
            lines.push("}");
            // Nighttime profile
            lines.push("profile {");
            lines.push("    time = " + nightTime);
            if (root.sunsetEnabled && root.sunsetNightTemp !== 6600)
                lines.push("    temperature = " + root.sunsetNightTemp);
            else
                lines.push("    identity = true");
            var ng = Math.max(20, root.sunsetGamma);
            var ngFloat = (ng / 100).toFixed(2);
            lines.push("    gamma = " + ngFloat);
            lines.push("}");
        }
        return lines.join("\n") + "\n";
    }

    // Aplica un monitor (entry del modelo) via hyprctl.
    function applyMonitor(m) {
        var cmds = [];
        if (m.disabled) {
            cmds.push("hyprctl keyword monitor " + _q(m.name + ",disable"));
        } else {
            var mode = m.width + "x" + m.height + "@" + m.refresh;
            var pos = m.x + "x" + m.y;
            var line = m.name + "," + mode + "," + pos + "," + m.scale;
            if (m.mirror)
                line += ",mirror," + m.mirror;

            if (m.bitdepth)
                line += ",bitdepth,10";

            cmds.push("hyprctl keyword monitor " + _q(line));
            if (m.transform && m.transform !== "normal") {
                var t = root.transformCodes[m.transform] || 0;
                cmds.push("hyprctl keyword monitor " + _q(m.name + ",transform," + t));
            }
            // VRR (per-monitor en Hyprland 0.55 ya se setea con keyword)
            cmds.push("hyprctl keyword monitor " + _q(m.name + ",vrr," + (m.vrr ? 1 : 0)));
            // DPMS
            cmds.push("hyprctl dispatch dpms " + (m.dpms ? "on" : "off") + " " + m.name);
        }
        applyKeywordProc.command = ["/bin/sh", "-c", cmds.join(" && ")];
        applyKeywordProc.running = true;
    }

    function applySunsetLive() {
        var cmds = [];
        if (!root.sunsetScheduled) {
            // En modo siempre activo: si filtro ON usar filterTemp, si OFF usar sunsetTemp
            var activeTemp = root.sunsetEnabled ? root.sunsetFilterTemp : root.sunsetTemp;
            if (activeTemp !== 6600)
                cmds.push("hyprctl hyprsunset temperature " + activeTemp);
            else
                cmds.push("hyprctl hyprsunset identity");
            var g = Math.max(20, root.sunsetGamma);
            cmds.push("hyprctl hyprsunset gamma " + g);
        } else {
            var now = new Date();
            var currentMin = now.getHours() * 60 + now.getMinutes();
            var startMin = root.sunsetStartHour * 60 + root.sunsetStartMin;
            var endMin = root.sunsetEndHour * 60 + root.sunsetEndMin;
            var isNight = false;
            if (startMin > endMin)
                isNight = (currentMin >= startMin || currentMin < endMin);
            else
                isNight = (currentMin >= startMin && currentMin < endMin);
            if (isNight) {
                if (root.sunsetEnabled && root.sunsetNightTemp !== 6600)
                    cmds.push("hyprctl hyprsunset temperature " + root.sunsetNightTemp);
                else
                    cmds.push("hyprctl hyprsunset identity");
                var ng = Math.max(20, root.sunsetGamma);
                cmds.push("hyprctl hyprsunset gamma " + ng);
            } else {
                if (root.sunsetTemp !== 6600)
                    cmds.push("hyprctl hyprsunset temperature " + root.sunsetTemp);
                else
                    cmds.push("hyprctl hyprsunset identity");
                var dg = Math.max(20, root.sunsetGamma);
                cmds.push("hyprctl hyprsunset gamma " + dg);
            }
        }
        sunsetCmdProc.command = ["/bin/sh", "-c", cmds.join(" && ")];
        sunsetCmdProc.running = true;
    }

    function reloadSunset() {
        // Hard reload: mata hyprsunset y lo reinicia.
        // Usar SOLO cuando cambia la configuración del schedule (hyprsunset lee
        // el .conf al arrancar para conocer los perfiles con tiempo).
        var cmds = [];
        cmds.push("pkill -x hyprsunset || true");
        var need = root.sunsetEnabled
            || root.sunsetGamma !== 100
            || root.sunsetTemp !== 6600
            || root.sunsetFilterTemp !== 6600
            || (root.sunsetScheduled && root.sunsetNightTemp !== 6600);
        if (need)
            cmds.push("hyprsunset >/dev/null 2>&1 &");
        sunsetCmdProc.command = ["/bin/sh", "-c", cmds.join(" && ")];
        sunsetCmdProc.running = true;
    }

    // Asegura que hyprsunset esté corriendo SIN matarlo si ya está vivo.
    // Usar para cambios de temperatura/gamma donde solo necesitamos IPC.
    function _ensureSunsetRunning(thenCmd) {
        // Arranca hyprsunset si no está corriendo, luego ejecuta thenCmd via IPC.
        var need = root.sunsetEnabled
            || root.sunsetGamma !== 100
            || root.sunsetTemp !== 6600
            || root.sunsetFilterTemp !== 6600;
        var cmd;
        if (need) {
            // pgrep: si NO está corriendo, arrancarlo y esperar un poco
            cmd = "pgrep -x hyprsunset >/dev/null && " + thenCmd
                + " || (hyprsunset >/dev/null 2>&1 & sleep 0.4 && " + thenCmd + ")";
        } else {
            // No se necesita filtro: matar si está corriendo
            cmd = "pkill -x hyprsunset || true";
        }
        sunsetCmdProc.command = ["/bin/sh", "-c", cmd];
        sunsetCmdProc.running = true;
    }

    function applyAll() {
        for (var i = 0; i < root.monitors.length; i++) applyMonitor(root.monitors[i])
        applySunsetLive();
    }

    function reload() {
        reloadProc.running = true;
        reloadSunset();
    }

    function _q(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function buildMonitorsLua() {
        var now = new Date();
        var ts = now.toISOString().replace("T", " ").substring(0, 19);
        var lines = ["-- Generated by Quickshell Config (DisplaysManager) on " + ts + ". Editá manual con cuidado."];
        for (var i = 0; i < root.monitors.length; i++) {
            var m = root.monitors[i];
            if (m.disabled) {
                lines.push("hl.monitor({");
                lines.push('    output   = "' + m.name + '",');
                lines.push("    disabled = true,");
                lines.push("})");
                continue;
            }
            var mode = m.width + "x" + m.height + "@" + m.refresh;
            var pos = m.x + "x" + m.y;
            lines.push("hl.monitor({");
            lines.push('    output    = "' + m.name + '",');
            lines.push('    mode      = "' + mode + '",');
            lines.push('    position  = "' + pos + '",');
            lines.push("    scale     = " + m.scale + ",");
            if (m.transform && m.transform !== "normal") {
                var t = root.transformCodes[m.transform] || 0;
                lines.push("    transform = " + t + ",");
            }
            if (m.mirror)
                lines.push('    mirror    = "' + m.mirror + '",');

            if (m.bitdepth)
                lines.push("    bitdepth  = 10,");

            if (m.vrr)
                lines.push("    vrr       = 1,");

            lines.push("})");
        }
        return lines.join("\n") + "\n";
    }

    function buildWorkspacesLua() {
        var now = new Date();
        var ts = now.toISOString().replace("T", " ").substring(0, 19);
        var lines = ["-- Generated by Quickshell Config (DisplaysManager) on " + ts + "."];
        for (var i = 0; i < root.workspaceRules.length; i++) {
            var r = root.workspaceRules[i];
            if (!r.monitor)
                continue;

            var parts = [];
            parts.push('workspace = "' + r.id + '"');
            parts.push('monitor = "' + r.monitor + '"');
            if (r.isDefault)
                parts.push("default = true");

            lines.push("hl.workspace_rule({ " + parts.join(", ") + " })");
        }
        return lines.join("\n") + "\n";
    }

    // Lee snapshot actual (para backup antes de escribir).
    function readMonitorsLua() {
        return monitorsLuaFile.text();
    }

    function readWorkspacesLua() {
        return workspacesLuaFile.text();
    }

    function readSunsetConf() {
        return sunsetConfFile.text();
    }

    function writeMonitorsLua() {
        monitorsLuaFile.setText(buildMonitorsLua());
    }

    function writeWorkspacesLua() {
        workspacesLuaFile.setText(buildWorkspacesLua());
    }

    function writeSunsetConf() {
        sunsetConfFile.setText(buildSunsetConf());
    }

    function writeRawMonitorsLua(text) {
        monitorsLuaFile.setText(text);
    }

    function writeRawWorkspacesLua(text) {
        workspacesLuaFile.setText(text);
    }

    function writeRawSunsetConf(text) {
        sunsetConfFile.setText(text);
    }

    function _replace(i, patch) {
        if (i < 0 || i >= root.monitors.length)
            return ;

        var cur = root.monitors[i];
        for (var k in patch) cur[k] = patch[k]
        root.monitorsVersion++;
        root.monitors = root.monitors.slice();
    }

    function setField(name, key, value) {
        for (var i = 0; i < root.monitors.length; i++) if (root.monitors[i].name === name) {
            var p = {
            };
            p[key] = value;
            _replace(i, p);
            return ;
        }
    }

    function setFields(name, patch) {
        for (var i = 0; i < root.monitors.length; i++) {
            if (root.monitors[i].name === name) {
                _replace(i, patch);
                return ;
            }
        }
    }

    function setWorkspaceRule(idx, key, value) {
        if (idx < 0 || idx >= root.workspaceRules.length)
            return ;

        var rules = root.workspaceRules.slice();
        var obj = {
            "id": rules[idx].id,
            "monitor": rules[idx].monitor,
            "isDefault": rules[idx].isDefault
        };
        obj[key] = value;
        rules[idx] = obj;
        root.workspaceRules = rules;
        root.workspacesVersion++;
    }

    function updateGammaLive(value) {
        value = Math.max(20, Math.min(100, Math.round(value)));
        root.sunsetGamma = value;
        var cmd = "pgrep -x hyprsunset >/dev/null || (hyprsunset >/dev/null 2>&1 &) && sleep 0.05 && hyprctl hyprsunset gamma " + value;
        sunsetCmdProc.command = ["/bin/sh", "-c", cmd];
        sunsetCmdProc.running = true;
    }

    function persistGamma(value) {
        value = Math.max(20, Math.min(100, Math.round(value)));
        root.sunsetGamma = value;
        root._sunsetGammaSnapshot = value;
        writeSunsetConf();
        // IPC directo, sin matar hyprsunset
        _ensureSunsetRunning("hyprctl hyprsunset gamma " + value);
    }

    function persistSunsetSettings() {
        // Usado para cambios de SCHEDULE (modos, horas). Necesita restart
        // porque hyprsunset lee el .conf de perfiles con tiempo al arrancar.
        writeSunsetConf();
        reloadSunset();
        // No llamar applySunsetLive() aqui: hay race condition con el process
        // de reloadSunset. hyprsunset lee el conf al arrancar y aplica el perfil.
    }

    function updateTempLive(value) {
        value = Math.max(1000, Math.min(10000, Math.round(value / 100) * 100));
        root.sunsetTemp = value;
        // Si el filtro está off, esta es la temp que hyprsunset muestra
        if (!root.sunsetEnabled || root.sunsetScheduled)
            root._sunsetDisplayTemp = value;
        var subcmd = value !== 6600 ? "temperature " + value : "identity";
        var cmd = "pgrep -x hyprsunset >/dev/null || (hyprsunset >/dev/null 2>&1 &) && sleep 0.05 && hyprctl hyprsunset " + subcmd;
        sunsetCmdProc.command = ["/bin/sh", "-c", cmd];
        sunsetCmdProc.running = true;
    }

    function persistTemp(value) {
        value = Math.max(1000, Math.min(10000, Math.round(value / 100) * 100));
        root.sunsetTemp = value;
        root._sunsetTempSnapshot = value;
        // Clampear filterTemp si el nuevo tope es menor
        if (root.sunsetFilterTemp > value) {
            root.sunsetFilterTemp = value;
            root._sunsetFilterTempSnapshot = value;
        }
        writeSunsetConf();
        // Si filtro activo en modo siempre activo, la temperatura activa es filterTemp
        // (que ya fue clampeada). Si filtro OFF, aplicar sunsetTemp.
        if (!root.sunsetScheduled) {
            var activeTemp = root.sunsetEnabled ? root.sunsetFilterTemp : value;
            var subcmd = activeTemp !== 6600 ? "temperature " + activeTemp : "identity";
            _ensureSunsetRunning("hyprctl hyprsunset " + subcmd);
        }
        // Modo scheduled: no tocar hyprsunset, el conf ya fue actualizado
    }

    function updateNightTempLive(value) {
        value = Math.max(1000, Math.min(10000, Math.round(value / 100) * 100));
        root.sunsetNightTemp = value;
        var now = new Date();
        var currentMin = now.getHours() * 60 + now.getMinutes();
        var startMin = root.sunsetStartHour * 60 + root.sunsetStartMin;
        var endMin = root.sunsetEndHour * 60 + root.sunsetEndMin;
        var isNight = false;
        if (startMin > endMin)
            isNight = (currentMin >= startMin || currentMin < endMin);
        else
            isNight = (currentMin >= startMin && currentMin < endMin);
        if (isNight) {
            var subcmd = value !== 6600 ? "temperature " + value : "identity";
            var cmd = "pgrep -x hyprsunset >/dev/null || (hyprsunset >/dev/null 2>&1 &) && sleep 0.05 && hyprctl hyprsunset " + subcmd;
            sunsetCmdProc.command = ["/bin/sh", "-c", cmd];
            sunsetCmdProc.running = true;
        }
    }

    function persistNightTemp(value) {
        value = Math.max(1000, Math.min(10000, Math.round(value / 100) * 100));
        root.sunsetNightTemp = value;
        root._sunsetNightTempSnapshot = value;
        writeSunsetConf();
        // Modo scheduled: necesita restart para que hyprsunset lea el nuevo perfil.
        // En modo always-on este slider no es visible.
        if (root.sunsetScheduled)
            reloadSunset();
    }

    // ── Filtro de luz azul (modo siempre activo) ─────────────────────────
    function updateFilterTempLive(value) {
        value = Math.max(1000, Math.min(root.sunsetTemp, Math.round(value / 100) * 100));
        root.sunsetFilterTemp = value;
        root._sunsetDisplayTemp = value;  // trackear para transiciones
        if (root.sunsetEnabled && !root.sunsetScheduled) {
            var subcmd = value !== 6600 ? "temperature " + value : "identity";
            _ensureSunsetRunning("hyprctl hyprsunset " + subcmd);
        }
    }

    function persistFilterTemp(value) {
        value = Math.max(1000, Math.min(root.sunsetTemp, Math.round(value / 100) * 100));
        root.sunsetFilterTemp = value;
        root._sunsetFilterTempSnapshot = value;
        writeSunsetConf();
        if (root.sunsetEnabled && !root.sunsetScheduled) {
            var subcmd = value !== 6600 ? "temperature " + value : "identity";
            _ensureSunsetRunning("hyprctl hyprsunset " + subcmd);
        }
    }

    // Toggle del filtro — llamado desde IPC y desde la UI
    function toggleBlueLightFilter() {
        root.sunsetEnabled = !root.sunsetEnabled;
    }

    // Transición suave de temperatura al hacer toggle del filtro de luz azul.
    // Interpola en 12 pasos con ease-in-out desde _sunsetDisplayTemp hasta toTemp.
    function startSunsetTransition(fromTemp, toTemp) {
        // Cancelar cualquier transición en curso
        sunsetTransitionTimer.stop();
        sunsetTransitionTimer._from = fromTemp;
        sunsetTransitionTimer._to   = toTemp;
        sunsetTransitionTimer._step = 0;
        sunsetTransitionTimer.start();
    }

    onSunsetEnabledChanged: {
        if (!root._isParsing) {
            root._sunsetEnabledSnapshot = String(root.sunsetEnabled);
            writeSunsetConf();
            if (!root.sunsetScheduled) {
                // Modo siempre activo: transición suave SIN matar hyprsunset.
                var fromTemp = root._sunsetDisplayTemp;
                var toTemp   = root.sunsetEnabled ? root.sunsetFilterTemp : root.sunsetTemp;
                // Arrancar hyprsunset si no está corriendo (no bloqueante)
                var need = root.sunsetEnabled || root.sunsetGamma !== 100 || root.sunsetFilterTemp !== 6600;
                if (need) {
                    sunsetCmdProc.command = ["/bin/sh", "-c",
                        "pgrep -x hyprsunset >/dev/null || hyprsunset >/dev/null 2>&1 &"];
                    sunsetCmdProc.running = true;
                }
                startSunsetTransition(fromTemp, toTemp);
            } else {
                // Modo scheduled: necesita restart para que hyprsunset aplique el schedule
                reloadSunset();
            }
        }
    }
    onSunsetScheduledChanged: {
        if (!root._isParsing) {
            root._sunsetScheduledSnapshot = String(root.sunsetScheduled);
            persistSunsetSettings();
        }
    }
    onSunsetGammaChanged: {
        if (sunsetGamma < 20)
            sunsetGamma = 20;
        else if (sunsetGamma > 100)
            sunsetGamma = 100;
    }
    onSunsetStartHourChanged: {
        if (sunsetStartHour < 0)
            sunsetStartHour = 0;
        else if (sunsetStartHour > 23)
            sunsetStartHour = 23;
        if (!root._isParsing) {
            root._sunsetStartHourSnapshot = root.sunsetStartHour;
            persistSunsetSettings();
        }
    }
    onSunsetStartMinChanged: {
        if (sunsetStartMin < 0)
            sunsetStartMin = 0;
        else if (sunsetStartMin > 59)
            sunsetStartMin = 59;
        if (!root._isParsing) {
            root._sunsetStartMinSnapshot = root.sunsetStartMin;
            persistSunsetSettings();
        }
    }
    onSunsetEndHourChanged: {
        if (sunsetEndHour < 0)
            sunsetEndHour = 0;
        else if (sunsetEndHour > 23)
            sunsetEndHour = 23;
        if (!root._isParsing) {
            root._sunsetEndHourSnapshot = root.sunsetEndHour;
            persistSunsetSettings();
        }
    }
    onSunsetEndMinChanged: {
        if (sunsetEndMin < 0)
            sunsetEndMin = 0;
        else if (sunsetEndMin > 59)
            sunsetEndMin = 59;
        if (!root._isParsing) {
            root._sunsetEndMinSnapshot = root.sunsetEndMin;
            persistSunsetSettings();
        }
    }
    Component.onCompleted: refresh()

    Process {
        id: listProc

        property string buf: ""

        command: ["/bin/sh", "-c", "hyprctl monitors all -j"]
        running: false
        onRunningChanged: {
            if (!running && buf !== "") {
                root._parseMonitors(buf);
                buf = "";
                // Tras parsear monitores, leer mirror de monitors.lua existente
                mirrorReadProc.buf = "";
                mirrorReadProc.running = true;
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return listProc.buf += line;
            }
        }

    }

    // Lee monitors.lua actual y extrae campo mirror (Hyprland no expone
    // siempre `mirrorOf` distinto de "none" en IPC).
    Process {
        id: mirrorReadProc

        property string buf: ""

        command: ["/bin/sh", "-c", "cat " + root.monitorsLuaPath + " 2>/dev/null || true"]
        running: false
        onRunningChanged: {
            if (!running) {
                root._applyMirrorFromLua(buf);
                // Y workspaces
                wsReadProc.buf = "";
                wsReadProc.running = true;
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return mirrorReadProc.buf += line + "\n";
            }
        }

    }

    Process {
        id: wsReadProc

        property string buf: ""

        command: ["/bin/sh", "-c", "cat " + root.workspacesLuaPath + " 2>/dev/null || true"]
        running: false
        onRunningChanged: {
            if (!running) {
                root._parseWorkspacesLua(buf);
                // Y sunset
                sunsetReadProc.buf = "";
                sunsetReadProc.running = true;
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return wsReadProc.buf += line + "\n";
            }
        }

    }

    Process {
        id: sunsetReadProc

        property string buf: ""

        command: ["/bin/sh", "-c", "cat " + root.sunsetConfPath + " 2>/dev/null || true"]
        running: false
        onRunningChanged: {
            if (!running) {
                root._parseSunsetConf(buf);
                root.monitorsLoaded();
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return sunsetReadProc.buf += line + "\n";
            }
        }

    }

    Process {
        id: applyKeywordProc

        command: ["/bin/sh", "-c", "true"]
        running: false
    }

    Process {
        id: dpmsProc

        command: ["/bin/sh", "-c", "true"]
        running: false
    }

    Process {
        id: reloadProc

        command: ["/bin/sh", "-c", "hyprctl reload"]
        running: false
    }

    Process {
        id: sunsetCmdProc

        command: ["/bin/sh", "-c", "true"]
        running: false
    }

    // ── Transición suave del filtro de luz azul ────────────────────────
    // Proceso dedicado para los pasos de interpolación (separado de sunsetCmdProc)
    Process {
        id: sunsetTransitionProc

        command: ["/bin/sh", "-c", "true"]
        running: false
    }

    // Timer que interpola la temperatura en pasos con ease-in-out cubic.
    // 12 pasos × 45ms ≈ 540ms de transición suave.
    Timer {
        id: sunsetTransitionTimer

        property int _from: 6600
        property int _to:   3500
        property int _step: 0
        readonly property int _totalSteps: 12

        interval: 45
        repeat: true

        onTriggered: {
            _step++;
            var t = _step / _totalSteps;
            // Ease in-out cubic: suave al principio y al final
            t = t < 0.5
                ? 4 * t * t * t
                : 1 - Math.pow(-2 * t + 2, 3) / 2;

            var v = Math.round((_from + (_to - _from) * t) / 100) * 100;
            v = Math.max(1000, Math.min(10000, v));
            root._sunsetDisplayTemp = v;

            var ipcArg = v === 6600 ? "identity" : "temperature " + v;
            sunsetTransitionProc.command = ["/bin/sh", "-c", "hyprctl hyprsunset " + ipcArg];
            sunsetTransitionProc.running = true;

            if (_step >= _totalSteps) {
                stop();
                // Aterrizar exactamente en el valor destino
                root._sunsetDisplayTemp = _to;
                var finalArg = _to === 6600 ? "identity" : "temperature " + _to;
                sunsetTransitionProc.command = ["/bin/sh", "-c", "hyprctl hyprsunset " + finalArg];
                sunsetTransitionProc.running = true;
            }
        }
    }

    // FileViews para leer/escribir los .lua e hyprsunset.conf
    FileView {
        id: monitorsLuaFile

        path: root.monitorsLuaPath
        preload: true
        printErrors: false
    }

    FileView {
        id: workspacesLuaFile

        path: root.workspacesLuaPath
        preload: true
        printErrors: false
    }

    FileView {
        id: sunsetConfFile

        path: root.sunsetConfPath
        preload: true
        printErrors: false
    }

}
