.pragma library

var ZONES = ["left", "center", "right"]

function defaultLayout() {
    return {
        left: [
            { id: "launcher_1", type: "launcher_btn" },
            { id: "media_1", type: "media" }
        ],
        center: [
            { id: "workspaces_1", type: "workspaces" }
        ],
        right: [
            { id: "recording_1", type: "recording" },
            { id: "tray_btn_1", type: "tray_btn" },
            { id: "status_cluster_1", type: "status_cluster" },
            { id: "battery_1", type: "battery" },
            { id: "clock_1", type: "clock" },
            { id: "privacy_1", type: "privacy" }
        ]
    }
}

function cloneObj(obj) {
    if (!obj || typeof obj !== "object") return ({})
    try {
        return JSON.parse(JSON.stringify(obj))
    } catch (e) {
        return ({})
    }
}

function parseJsonObject(raw, fallback) {
    if (raw && typeof raw === "object" && !Array.isArray(raw)) return raw
    if (typeof raw === "string") {
        var trimmed = raw.trim()
        if (trimmed !== "") {
            try {
                var parsed = JSON.parse(trimmed)
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    return parsed
                }
            } catch (e) {}
        }
    }
    return fallback !== undefined ? fallback : ({})
}

function parseJsonArray(raw, fallback) {
    if (Array.isArray(raw)) return raw
    if (typeof raw === "string") {
        var trimmed = raw.trim()
        if (trimmed !== "") {
            try {
                var parsed = JSON.parse(trimmed)
                if (Array.isArray(parsed)) return parsed
            } catch (e) {}
        }
    }
    return fallback !== undefined ? fallback : []
}

function _uniqueId(type, usedIds) {
    var base = String(type || "widget").replace(/[^a-zA-Z0-9_]/g, "_")
    var idx = 1
    while (usedIds[base + "_" + idx]) {
        idx++
    }
    var nextId = base + "_" + idx
    usedIds[nextId] = true
    return nextId
}

function normalizeLayout(raw, validTypes) {
    var parsed = parseJsonObject(raw, null)
    if (!parsed) return defaultLayout()

    var hasAnyZone = (parsed.left !== undefined) || (parsed.center !== undefined) || (parsed.right !== undefined)
    if (!hasAnyZone) return defaultLayout()

    var out = { left: [], center: [], right: [] }
    var usedIds = {}

    for (var z = 0; z < ZONES.length; z++) {
        var zone = ZONES[z]
        var arr = Array.isArray(parsed[zone]) ? parsed[zone] : []
        for (var i = 0; i < arr.length; i++) {
            var entry = arr[i]
            var wType = ""
            var wId = ""
            if (typeof entry === "string") {
                wType = entry.trim()
            } else if (entry && typeof entry === "object") {
                wType = String(entry.type || "").trim()
                wId = String(entry.id || "").trim()
            }
            if (!wType) continue
            if (wType === "dynamic_island") continue
            if (validTypes && !validTypes[wType]) continue

            if (!wId || usedIds[wId]) {
                wId = _uniqueId(wType, usedIds)
            } else {
                usedIds[wId] = true
            }

            out[zone].push({ id: wId, type: wType })
        }
    }
    return out
}

function normalizeWidgetConfigs(raw) {
    var parsed = parseJsonObject(raw, {})
    var out = {}
    var keys = Object.keys(parsed)
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i]
        var v = parsed[k]
        if (k && v && typeof v === "object" && !Array.isArray(v)) {
            out[k] = cloneObj(v)
        }
    }
    return out
}

function normalizeMonitorOverrides(raw) {
    var parsed = parseJsonObject(raw, {})
    var out = {}
    var keys = Object.keys(parsed)
    for (var i = 0; i < keys.length; i++) {
        var mon = String(keys[i] || "").trim()
        var v = parsed[keys[i]]
        if (mon && v && typeof v === "object" && !Array.isArray(v)) {
            out[mon] = cloneObj(v)
        }
    }
    return out
}

function normalizeCustomButtons(raw) {
    var arr = parseJsonArray(raw, [])
    var out = []
    var seen = {}
    for (var i = 0; i < arr.length; i++) {
        var b = arr[i]
        if (!b || typeof b !== "object") continue
        var id = String(b.id || "").trim()
        if (!id || seen[id]) continue
        seen[id] = true
        out.push({
            id: id,
            label: String(b.label || ""),
            icon: String(b.icon || "terminal.svg"),
            colorizeIcon: b.colorizeIcon !== false,
            onClickCommand: String(b.onClickCommand || ""),
            onRightClickCommand: String(b.onRightClickCommand || ""),
            statusCommand: String(b.statusCommand || ""),
            statusIntervalSec: Math.max(0, parseInt(b.statusIntervalSec || 0, 10) || 0),
            showLabel: b.showLabel !== false
        })
    }
    return out
}

function collectUsedIds(layout) {
    var used = {}
    for (var z = 0; z < ZONES.length; z++) {
        var arr = (layout && Array.isArray(layout[ZONES[z]])) ? layout[ZONES[z]] : []
        for (var i = 0; i < arr.length; i++) {
            if (arr[i] && arr[i].id) used[arr[i].id] = true
        }
    }
    return used
}

function addWidget(layout, zone, type, atIdx, validTypes) {
    var norm = normalizeLayout(layout, validTypes)
    if (ZONES.indexOf(zone) === -1) zone = "right"
    if (validTypes && !validTypes[type]) return norm

    var used = collectUsedIds(norm)
    var newId = _uniqueId(type, used)
    var targetArr = norm[zone]
    var idx = (atIdx === undefined || atIdx === null || atIdx < 0 || atIdx > targetArr.length)
        ? targetArr.length
        : atIdx
    targetArr.splice(idx, 0, { id: newId, type: type })
    return { layout: norm, createdId: newId }
}

function removeWidget(layout, zone, idx, validTypes) {
    var norm = normalizeLayout(layout, validTypes)
    if (ZONES.indexOf(zone) === -1) return norm
    var arr = norm[zone]
    if (idx < 0 || idx >= arr.length) return norm
    arr.splice(idx, 1)
    return norm
}

function moveWidget(layout, fromZone, fromIdx, toZone, toIdx, validTypes) {
    var norm = normalizeLayout(layout, validTypes)
    if (ZONES.indexOf(fromZone) === -1 || ZONES.indexOf(toZone) === -1) return norm
    var srcArr = norm[fromZone]
    if (fromIdx < 0 || fromIdx >= srcArr.length) return norm

    var item = srcArr.splice(fromIdx, 1)[0]
    var dstArr = norm[toZone]
    var clampedIdx = (toIdx === undefined || toIdx === null)
        ? dstArr.length
        : Math.max(0, Math.min(dstArr.length, toIdx))
    dstArr.splice(clampedIdx, 0, item)
    return norm
}

function findWidget(layout, instanceId) {
    if (!layout || !instanceId) return null
    for (var z = 0; z < ZONES.length; z++) {
        var zone = ZONES[z]
        var arr = Array.isArray(layout[zone]) ? layout[zone] : []
        for (var i = 0; i < arr.length; i++) {
            if (arr[i] && arr[i].id === instanceId) {
                return { zone: zone, index: i, item: arr[i] }
            }
        }
    }
    return null
}

function resolveScreenSettings(baseObj, overrides, screenName) {
    var out = cloneObj(baseObj)
    if (!screenName || !overrides || typeof overrides !== "object") return out
    var ov = overrides[screenName]
    if (!ov || typeof ov !== "object") return out
    var keys = Object.keys(ov)
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i]
        if (ov[k] !== undefined && ov[k] !== null && ov[k] !== "__inherit__") {
            out[k] = ov[k]
        }
    }
    return out
}
