// DisplaysState.qml — estado y operaciones sobre monitores Hyprland.
//
// Sondea `hyprctl monitors all -j` y expone un modelo normalizado.
// Permite aplicar cambios en vivo via `hyprctl keyword monitor ...` y
// persistir reescribiendo ~/.config/hypr/monitors.lua y workspaces.lua
// con la API global `hl.monitor({...})` / `hl.workspace_rule({...})` del
// loader Lua introducido en Hyprland 0.55.
//
// Inspirado en nwg-piotr/nwg-displays (rama main, soporte Lua Hyprland).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // ── Paths ────────────────────────────────────────────────────────────
    readonly property string hyprDir:        Quickshell.env("HOME") + "/.config/hypr"
    readonly property string monitorsLuaPath:   hyprDir + "/monitors.lua"
    readonly property string workspacesLuaPath: hyprDir + "/workspaces.lua"

    // ── Modelo ───────────────────────────────────────────────────────────
    // Cada entry: { name, description, make, model, serial,
    //               width, height, refresh, x, y, scale, transform,
    //               vrr, dpms, mirror, bitdepth, focused, disabled,
    //               availableModes: [{w,h,r}], modesText: ["WxH@R.RRHz"] }
    property var monitors: []

    // Mapeo transform → string nwg
    readonly property var transformLabels: ({
        0: "normal", 1: "90", 2: "180", 3: "270",
        4: "flipped", 5: "flipped-90", 6: "flipped-180", 7: "flipped-270"
    })
    readonly property var transformCodes: ({
        "normal": 0, "90": 1, "180": 2, "270": 3,
        "flipped": 4, "flipped-90": 5, "flipped-180": 6, "flipped-270": 7
    })

    // ── Workspaces (1..10) ───────────────────────────────────────────────
    // Cada entry: { id: 1..10, monitor: "HDMI-A-1", isDefault: true|false }
    property var workspaceRules: []

    // ── Refresh ──────────────────────────────────────────────────────────
    signal monitorsLoaded()   // emitido tras refresh()

    function refresh() { listProc.buf = ""; listProc.running = true }

    Process {
        id: listProc
        command: ["/bin/sh", "-c", "hyprctl monitors all -j"]
        property string buf: ""
        running: false
        stdout: SplitParser { onRead: line => listProc.buf += line }
        onRunningChanged: {
            if (!running && buf !== "") {
                root._parseMonitors(buf)
                buf = ""
                // Tras parsear monitores, leer mirror de monitors.lua existente
                mirrorReadProc.buf = ""
                mirrorReadProc.running = true
            }
        }
    }

    // Lee monitors.lua actual y extrae campo mirror (Hyprland no expone
    // siempre `mirrorOf` distinto de "none" en IPC).
    Process {
        id: mirrorReadProc
        command: ["/bin/sh", "-c", "cat " + root.monitorsLuaPath + " 2>/dev/null || true"]
        property string buf: ""
        running: false
        stdout: SplitParser { onRead: line => mirrorReadProc.buf += line + "\n" }
        onRunningChanged: {
            if (!running) {
                root._applyMirrorFromLua(buf)
                root.monitorsLoaded()
                // Y workspaces
                wsReadProc.buf = ""
                wsReadProc.running = true
            }
        }
    }

    Process {
        id: wsReadProc
        command: ["/bin/sh", "-c", "cat " + root.workspacesLuaPath + " 2>/dev/null || true"]
        property string buf: ""
        running: false
        stdout: SplitParser { onRead: line => wsReadProc.buf += line + "\n" }
        onRunningChanged: {
            if (!running) {
                root._parseWorkspacesLua(buf)
            }
        }
    }

    // ── Parsers ──────────────────────────────────────────────────────────

    function _parseMonitors(jsonText) {
        var arr
        try { arr = JSON.parse(jsonText) } catch (e) { console.warn("DisplaysState: bad json", e); return }
        if (!Array.isArray(arr)) return

        var out = []
        for (var i = 0; i < arr.length; i++) {
            var m = arr[i]
            var modesText = m.availableModes || []
            var avail = []
            for (var k = 0; k < modesText.length; k++) {
                var s = String(modesText[k])
                // Formato "1920x1080@60.00Hz"
                var withoutHz = s.endsWith("Hz") ? s.slice(0, -2) : s
                var atIdx = withoutHz.indexOf("@")
                if (atIdx < 0) continue
                var wh = withoutHz.substring(0, atIdx).split("x")
                var r  = withoutHz.substring(atIdx + 1)
                if (wh.length !== 2) continue
                avail.push({
                    w: parseInt(wh[0], 10),
                    h: parseInt(wh[1], 10),
                    r: parseFloat(r)
                })
            }

            var tCode = (typeof m.transform === "number") ? m.transform : 0
            var tStr  = root.transformLabels[tCode] || "normal"
            var mirror = (m.mirrorOf && m.mirrorOf !== "none") ? String(m.mirrorOf) : ""
            var bit10  = (m.currentFormat === "XRGB2101010" || m.currentFormat === "XBGR2101010")

            out.push({
                name:        String(m.name || ""),
                description: String(m.description || ""),
                make:        String(m.make || ""),
                model:       String(m.model || ""),
                serial:      String(m.serial || ""),
                width:       parseInt(m.width || 0, 10),
                height:      parseInt(m.height || 0, 10),
                refresh:     Math.round((m.refreshRate || 0) * 100) / 100,
                x:           parseInt(m.x || 0, 10),
                y:           parseInt(m.y || 0, 10),
                scale:       parseFloat(m.scale || 1.0),
                transform:   tStr,
                vrr:         !!m.vrr,
                dpms:        m.dpmsStatus !== false,
                mirror:      mirror,
                bitdepth:    bit10,
                focused:     !!m.focused,
                disabled:    !!m.disabled,
                availableModes: avail,
                modesText:   modesText.slice()
            })
        }
        root.monitors = out
    }

    // Parsea líneas hl.monitor({...}) buscando output/mirror.
    function _applyMirrorFromLua(luaText) {
        if (!luaText) return
        var byName = {}
        for (var i = 0; i < root.monitors.length; i++)
            byName[root.monitors[i].name] = root.monitors[i]

        // Cada bloque hl.monitor({ ... })
        var blocks = luaText.split("hl.monitor")
        for (var b = 1; b < blocks.length; b++) {
            var blk = blocks[b]
            var endIdx = blk.indexOf("})")
            if (endIdx < 0) continue
            var body = blk.substring(0, endIdx)
            var outMatch = body.match(/output\s*=\s*["']([^"']+)["']/)
            var mirMatch = body.match(/mirror\s*=\s*["']([^"']+)["']/)
            if (!outMatch) continue
            var name = outMatch[1]
            if (mirMatch && byName[name]) {
                // Solo sobrescribimos si la mirror del IPC vino vacía.
                if (!byName[name].mirror) byName[name].mirror = mirMatch[1]
            }
        }
        // Reasignar para disparar onChange en QML.
        root.monitors = root.monitors.slice()
    }

    function _parseWorkspacesLua(luaText) {
        var rules = []
        for (var i = 1; i <= 10; i++) rules.push({ id: i, monitor: "", isDefault: false })

        if (luaText) {
            var blocks = luaText.split("hl.workspace_rule")
            for (var b = 1; b < blocks.length; b++) {
                var blk = blocks[b]
                var endIdx = blk.indexOf("})")
                if (endIdx < 0) continue
                var body = blk.substring(0, endIdx)
                var monMatch = body.match(/monitor\s*=\s*["']([^"']+)["']/)
                var defMatch = body.match(/default\s*=\s*(true|\(i\s*==\s*1\)|i\s*==\s*1)/)

                // Workspace number explícito: workspace = "N"
                var wsMatch = body.match(/workspace\s*=\s*["']([0-9]+)["']/)
                if (wsMatch) {
                    var wsId = parseInt(wsMatch[1], 10)
                    if (isNaN(wsId) || wsId < 1 || wsId > 10) continue
                    rules[wsId - 1] = {
                        id: wsId,
                        monitor: monMatch ? monMatch[1] : "",
                        isDefault: !!defMatch && defMatch[1] === "true"
                    }
                    continue
                }

                // tostring(N) literal: workspace = tostring(5)
                var tsNumMatch = body.match(/workspace\s*=\s*tostring\(\s*([0-9]+)\s*\)/)
                if (tsNumMatch) {
                    var wsId2 = parseInt(tsNumMatch[1], 10)
                    if (isNaN(wsId2) || wsId2 < 1 || wsId2 > 10) continue
                    rules[wsId2 - 1] = {
                        id: wsId2,
                        monitor: monMatch ? monMatch[1] : "",
                        isDefault: !!defMatch && defMatch[1] === "true"
                    }
                    continue
                }

                // tostring(var) — for-loop con variable: expandir el rango del for
                if (body.match(/workspace\s*=\s*tostring\s*\(/)) {
                    var forMatch = blocks[b - 1].match(/for\s+\w+\s*=\s*(\d+)\s*,\s*(\d+)\s*do/)
                    if (!forMatch) continue
                    var from = parseInt(forMatch[1]), to = parseInt(forMatch[2])
                    for (var k = from; k <= to; k++) {
                        if (k < 1 || k > 10) continue
                        var isDef = defMatch && (
                            defMatch[1] === "true" ||
                            (defMatch[0].indexOf("== 1") >= 0 && k === 1)
                        )
                        rules[k - 1] = { id: k, monitor: monMatch ? monMatch[1] : "", isDefault: !!isDef }
                    }
                }
            }
        }
        root.workspaceRules = rules
    }

    // ── Aplicar en vivo (hyprctl keyword monitor) ───────────────────────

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

    // Aplica un monitor (entry del modelo) via hyprctl.
    function applyMonitor(m) {
        var cmds = []
        if (m.disabled) {
            cmds.push("hyprctl keyword monitor " + _q(m.name + ",disable"))
        } else {
            var mode = m.width + "x" + m.height + "@" + m.refresh
            var pos  = m.x + "x" + m.y
            var line = m.name + "," + mode + "," + pos + "," + m.scale
            if (m.mirror)   line += ",mirror," + m.mirror
            if (m.bitdepth) line += ",bitdepth,10"
            cmds.push("hyprctl keyword monitor " + _q(line))
            if (m.transform && m.transform !== "normal") {
                var t = root.transformCodes[m.transform] || 0
                cmds.push("hyprctl keyword monitor " + _q(m.name + ",transform," + t))
            }
            // VRR (per-monitor en Hyprland 0.55 ya se setea con keyword)
            cmds.push("hyprctl keyword monitor " + _q(m.name + ",vrr," + (m.vrr ? 1 : 0)))
            // DPMS
            cmds.push("hyprctl dispatch dpms " + (m.dpms ? "on" : "off") + " " + m.name)
        }
        applyKeywordProc.command = ["/bin/sh", "-c", cmds.join(" && ")]
        applyKeywordProc.running = true
    }

    function applyAll() {
        for (var i = 0; i < root.monitors.length; i++)
            applyMonitor(root.monitors[i])
    }

    function reload() { reloadProc.running = true }

    // ── Persistencia (escribir Lua) ──────────────────────────────────────

    function _q(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }

    function buildMonitorsLua() {
        var now = new Date()
        var ts  = now.toISOString().replace("T", " ").substring(0, 19)
        var lines = ["-- Generated by Quickshell Config (DisplaysManager) on " + ts + ". Editá manual con cuidado."]

        for (var i = 0; i < root.monitors.length; i++) {
            var m = root.monitors[i]
            if (m.disabled) {
                lines.push("hl.monitor({")
                lines.push('    output   = "' + m.name + '",')
                lines.push("    disabled = true,")
                lines.push("})")
                continue
            }
            var mode = m.width + "x" + m.height + "@" + m.refresh
            var pos  = m.x + "x" + m.y
            lines.push("hl.monitor({")
            lines.push('    output    = "' + m.name + '",')
            lines.push('    mode      = "' + mode + '",')
            lines.push('    position  = "' + pos + '",')
            lines.push("    scale     = " + m.scale + ",")
            if (m.transform && m.transform !== "normal") {
                var t = root.transformCodes[m.transform] || 0
                lines.push("    transform = " + t + ",")
            }
            if (m.mirror)   lines.push('    mirror    = "' + m.mirror + '",')
            if (m.bitdepth) lines.push("    bitdepth  = 10,")
            if (m.vrr)      lines.push("    vrr       = 1,")
            lines.push("})")
        }
        return lines.join("\n") + "\n"
    }

    function buildWorkspacesLua() {
        var now = new Date()
        var ts  = now.toISOString().replace("T", " ").substring(0, 19)
        var lines = ["-- Generated by Quickshell Config (DisplaysManager) on " + ts + "."]
        for (var i = 0; i < root.workspaceRules.length; i++) {
            var r = root.workspaceRules[i]
            if (!r.monitor) continue
            var parts = []
            parts.push('workspace = "' + r.id + '"')
            parts.push('monitor = "' + r.monitor + '"')
            if (r.isDefault) parts.push("default = true")
            lines.push("hl.workspace_rule({ " + parts.join(", ") + " })")
        }
        return lines.join("\n") + "\n"
    }

    // FileViews para leer/escribir los .lua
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

    // Lee snapshot actual de los .lua (para backup antes de escribir).
    function readMonitorsLua()   { return monitorsLuaFile.text() }
    function readWorkspacesLua() { return workspacesLuaFile.text() }

    function writeMonitorsLua()   { monitorsLuaFile.setText(buildMonitorsLua()) }
    function writeWorkspacesLua() { workspacesLuaFile.setText(buildWorkspacesLua()) }

    function writeRawMonitorsLua(text)   { monitorsLuaFile.setText(text) }
    function writeRawWorkspacesLua(text) { workspacesLuaFile.setText(text) }

    // ── Setters por índice (la vista los usa para actualizar el modelo) ─

    function _replace(i, patch) {
        if (i < 0 || i >= root.monitors.length) return
        var arr = root.monitors.slice()
        var cur = Object.assign({}, arr[i])
        for (var k in patch) cur[k] = patch[k]
        arr[i] = cur
        root.monitors = arr
    }
    function setField(name, key, value) {
        for (var i = 0; i < root.monitors.length; i++)
            if (root.monitors[i].name === name) {
                var p = {}; p[key] = value
                _replace(i, p)
                return
            }
    }
    function setWorkspaceRule(idx, key, value) {
        if (idx < 0 || idx >= root.workspaceRules.length) return
        var arr = root.workspaceRules.slice()
        var cur = Object.assign({}, arr[idx])
        cur[key] = value
        arr[idx] = cur
        root.workspaceRules = arr
    }

    Component.onCompleted: refresh()
}
