.pragma library

var TRANSFORM_LABELS = {
    "0": "normal",
    "1": "90",
    "2": "180",
    "3": "270",
    "4": "flipped",
    "5": "flipped-90",
    "6": "flipped-180",
    "7": "flipped-270"
};

var TRANSFORM_CODES = {
    "normal": 0,
    "90": 1,
    "180": 2,
    "270": 3,
    "flipped": 4,
    "flipped-90": 5,
    "flipped-180": 6,
    "flipped-270": 7
};

function isVirtualMonitorName(name) {
    return !!String(name || "").match(/^(HEADLESS|VIRTUAL|NOOP)/i);
}

function hasRealMonitorIn(list) {
    if (!list || !list.length)
        return false;
    for (var i = 0; i < list.length; i++) {
        var item = list[i];
        var n = item ? item.name : "";
        if (n && !isVirtualMonitorName(n))
            return true;
    }
    return false;
}

function cloneObj(obj) {
    if (!obj || typeof obj !== "object")
        return obj;
    if (Array.isArray(obj)) {
        var outArr = [];
        for (var i = 0; i < obj.length; i++)
            outArr.push(cloneObj(obj[i]));
        return outArr;
    }
    var out = {};
    for (var k in obj) {
        if (Object.prototype.hasOwnProperty.call(obj, k))
            out[k] = cloneObj(obj[k]);
    }
    return out;
}

function makeDefaultWorkspaceRule(id, monitorName, isDefault, monitorKey) {
    return {
        "id": id,
        "monitor": monitorName || "",
        "monitorKey": monitorKey !== undefined ? String(monitorKey || "") : String(monitorName || ""),
        "isDefault": !!isDefault,
        "persistent": false,
        "onCreatedEmpty": "",
        "defaultName": "",
        "borderOverride": 0,
        "borderSize": -1,
        "gapsIn": -1,
        "gapsOut": -1
    };
}

function _isPureDefaultEmptyRule(r) {
    if (!r)
        return true;
    if ((r.monitor || "") !== "")
        return false;
    return !r.isDefault
        && !r.persistent
        && !(r.onCreatedEmpty || "")
        && !(r.defaultName || "")
        && (r.borderOverride || 0) === 0
        && (typeof r.borderSize !== "number" || r.borderSize < 0)
        && (typeof r.gapsIn !== "number" || r.gapsIn < 0)
        && (typeof r.gapsOut !== "number" || r.gapsOut < 0);
}

function trimTrailingEmptyWorkspaceRules(rules) {
    if (!Array.isArray(rules))
        return [];
    var end = rules.length;
    while (end > 0 && _isPureDefaultEmptyRule(rules[end - 1])) {
        end--;
    }
    var out = [];
    for (var i = 0; i < end; i++) {
        out.push(cloneObj(rules[i]));
    }
    return out;
}

function parseMonitorsJson(jsonText) {
    var arr;
    try {
        arr = JSON.parse(jsonText);
    } catch (e) {
        return null;
    }
    if (!Array.isArray(arr))
        return null;

    var hasReal = hasRealMonitorIn(arr);
    var out = [];
    for (var i = 0; i < arr.length; i++) {
        var m = arr[i];
        if (!m || !m.name)
            continue;
        if (hasReal && isVirtualMonitorName(m.name))
            continue;

        var modesText = m.availableModes || [];
        var avail = [];
        for (var k = 0; k < modesText.length; k++) {
            var s = String(modesText[k]);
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
        var tStr = TRANSFORM_LABELS[String(tCode)] || "normal";
        var mirror = (m.mirrorOf && m.mirrorOf !== "none") ? String(m.mirrorOf) : "";
        var bit10 = (m.currentFormat === "XRGB2101010" || m.currentFormat === "XBGR2101010");
        var bitStr = bit10 ? "10" : "auto";
        var vrrRaw = (typeof m.vrr === "number") ? m.vrr : (m.vrr ? 1 : 0);
        var cmPreset = (m.colorManagementPreset && m.colorManagementPreset !== "srgb")
            ? String(m.colorManagementPreset)
            : "";

        out.push({
            "name": String(m.name || ""),
            "description": String(m.description || "").trim(),
            "effectiveDescription": "",
            "hasUniqueDescription": false,
            "profileKey": "",
            "lastPort": String(m.name || ""),
            "identifyByDescription": false,
            "make": String(m.make || "").trim(),
            "model": String(m.model || "").trim(),
            "serial": String(m.serial || "").trim(),
            "width": parseInt(m.width || 0, 10),
            "height": parseInt(m.height || 0, 10),
            "refresh": Math.round((m.refreshRate || 0) * 100) / 100,
            "x": parseInt(m.x || 0, 10),
            "y": parseInt(m.y || 0, 10),
            "scale": parseFloat(m.scale || 1),
            "transform": tStr,
            "vrr": vrrRaw > 0,
            "vrrMode": vrrRaw,
            "dpms": m.dpmsStatus !== false,
            "mirror": mirror,
            "bitdepth": bitStr,
            "colorManagement": cmPreset,
            "sdrBrightness": (typeof m.sdrBrightness === "number") ? m.sdrBrightness : 1.0,
            "sdrSaturation": (typeof m.sdrSaturation === "number") ? m.sdrSaturation : 1.0,
            "sdrMinLuminance": (typeof m.sdrMinLuminance === "number") ? m.sdrMinLuminance : 0.2,
            "sdrMaxLuminance": (typeof m.sdrMaxLuminance === "number") ? m.sdrMaxLuminance : 80.0,
            "minLuminance": 0.0,
            "maxLuminance": 800.0,
            "maxAvgLuminance": 500.0,
            "focused": !!m.focused,
            "disabled": !!m.disabled,
            "availableModes": avail,
            "modesText": modesText.slice()
        });
    }
    return assignMonitorIdentities(out);
}

function _computeEffectiveDesc(m) {
    var raw = String((m && m.description) || "").trim();
    if (raw)
        return raw;
    var parts = [];
    if (m && m.make) parts.push(String(m.make).trim());
    if (m && m.model) parts.push(String(m.model).trim());
    if (m && m.serial) parts.push(String(m.serial).trim());
    return parts.join(" ").trim();
}

function assignMonitorIdentities(monitors) {
    if (!Array.isArray(monitors))
        return [];
    var descCounts = {};
    for (var i = 0; i < monitors.length; i++) {
        var d = _computeEffectiveDesc(monitors[i]);
        monitors[i].effectiveDescription = d;
        if (d)
            descCounts[d] = (descCounts[d] || 0) + 1;
    }
    for (var j = 0; j < monitors.length; j++) {
        var mon = monitors[j];
        var eff = mon.effectiveDescription || "";
        var unique = eff !== "" && descCounts[eff] === 1 && !isVirtualMonitorName(mon.name);
        mon.hasUniqueDescription = unique;
        if (unique)
            mon.profileKey = "desc:" + eff;
        else if (eff !== "" && !isVirtualMonitorName(mon.name))
            mon.profileKey = "desc:" + eff + "@" + mon.name;
        else
            mon.profileKey = "port:" + mon.name;

        mon.lastPort = mon.name;
        mon.identifyByDescription = unique;
    }
    return monitors;
}

function resolveLuaOutput(m) {
    if (!m)
        return "";
    if (m.identifyByDescription && m.hasUniqueDescription && m.effectiveDescription)
        return "desc:" + m.effectiveDescription;
    if (m.identifyByDescription && m.description && !m.hasUniqueDescription && m.profileKey && m.profileKey.indexOf("@") < 0)
        return "desc:" + m.description;
    return m.name;
}

function computeSetupKey(monitors) {
    if (!Array.isArray(monitors) || monitors.length === 0)
        return "";
    var hasReal = hasRealMonitorIn(monitors);
    var keys = [];
    for (var i = 0; i < monitors.length; i++) {
        var m = monitors[i];
        if (!m || !m.name)
            continue;
        if (hasReal && isVirtualMonitorName(m.name))
            continue;
        var k = m.profileKey || ("port:" + m.name);
        if (keys.indexOf(k) < 0)
            keys.push(k);
    }
    keys.sort();
    return keys.join("|");
}

function parseMonitorsLua(luaText) {
    if (!luaText)
        return [];
    var entries = [];
    var blocks = luaText.split("hl.monitor");
    for (var b = 1; b < blocks.length; b++) {
        var prefix = blocks[b - 1] || "";
        var blk = blocks[b];
        var endIdx = blk.indexOf("})");
        if (endIdx < 0)
            continue;

        var body = blk.substring(0, endIdx);
        var outMatch = body.match(/output\s*=\s*["']([^"']*)["']/);
        if (!outMatch)
            continue;
        var outStr = String(outMatch[1] || "").trim();
        // Ignorar la regla catch-all fallback (output = "")
        if (outStr === "")
            continue;

        var tailComment = "";
        var linesBefore = prefix.split("\n");
        var checkLimit = Math.max(0, linesBefore.length - 4);
        for (var li = linesBefore.length - 1; li >= checkLimit; li--) {
            var ln = linesBefore[li].trim();
            if (ln.indexOf("--") === 0)
                tailComment = ln + "\n" + tailComment;
            else if (ln !== "")
                break;
        }
        var explicitPortIdentify = /qs-identify:\s*port/i.test(tailComment) || /qs-port-only/i.test(tailComment);
        var portHintMatch = tailComment.match(/--\s*(?:\[[^\]]+\]\s*|Monitor:\s*)?([A-Za-z0-9_-]+-[0-9]+|[A-Za-z]+-[A-Z0-9-]+)\s*(?:\||—|$)/m);

        var entry = {
            "output": outStr,
            "isDesc": outStr.indexOf("desc:") === 0,
            "descValue": outStr.indexOf("desc:") === 0 ? outStr.substring(5).trim() : "",
            "explicitPortIdentify": explicitPortIdentify,
            "portHint": portHintMatch ? portHintMatch[1] : (outStr.indexOf("desc:") === 0 ? "" : outStr),
            "disabled": /disabled\s*=\s*true/.test(body)
        };

        var modeMatch = body.match(/mode\s*=\s*["']([0-9]+)x([0-9]+)@([0-9.]+)["']/);
        if (modeMatch) {
            entry.width = parseInt(modeMatch[1], 10);
            entry.height = parseInt(modeMatch[2], 10);
            entry.refresh = Math.round(parseFloat(modeMatch[3]) * 100) / 100;
        }

        var posMatch = body.match(/position\s*=\s*["'](-?[0-9]+)x(-?[0-9]+)["']/);
        if (posMatch) {
            entry.x = parseInt(posMatch[1], 10);
            entry.y = parseInt(posMatch[2], 10);
        }

        var scaleMatch = body.match(/scale\s*=\s*([0-9.]+)/);
        if (scaleMatch)
            entry.scale = parseFloat(scaleMatch[1]);

        var trMatch = body.match(/transform\s*=\s*([0-7])/);
        if (trMatch)
            entry.transform = TRANSFORM_LABELS[trMatch[1]] || "normal";

        var mirMatch = body.match(/mirror\s*=\s*["']([^"']+)["']/);
        if (mirMatch)
            entry.mirror = mirMatch[1];

        var vrrMatch = body.match(/vrr\s*=\s*([0-3])/);
        if (vrrMatch) {
            entry.vrrMode = parseInt(vrrMatch[1], 10);
            entry.vrr = entry.vrrMode > 0;
        }

        var bitMatch = body.match(/bitdepth\s*=\s*([0-9]+)/);
        if (bitMatch)
            entry.bitdepth = bitMatch[1];

        var cmMatch = body.match(/cm\s*=\s*["']([^"']+)["']/);
        if (cmMatch)
            entry.colorManagement = cmMatch[1];

        var sdrBMatch = body.match(/sdr_?brightness\s*=\s*([0-9.]+)/);
        if (sdrBMatch)
            entry.sdrBrightness = parseFloat(sdrBMatch[1]);

        var sdrSMatch = body.match(/sdr_?saturation\s*=\s*([0-9.]+)/);
        if (sdrSMatch)
            entry.sdrSaturation = parseFloat(sdrSMatch[1]);

        var sdrMinLMatch = body.match(/sdr_min_luminance\s*=\s*([0-9.]+)/);
        if (sdrMinLMatch)
            entry.sdrMinLuminance = parseFloat(sdrMinLMatch[1]);

        var sdrMaxLMatch = body.match(/sdr_max_luminance\s*=\s*([0-9.]+)/);
        if (sdrMaxLMatch)
            entry.sdrMaxLuminance = parseFloat(sdrMaxLMatch[1]);

        var minLMatch = body.match(/min_luminance\s*=\s*([0-9.]+)/);
        if (minLMatch)
            entry.minLuminance = parseFloat(minLMatch[1]);

        var maxLMatch = body.match(/max_luminance\s*=\s*([0-9.]+)/);
        if (maxLMatch)
            entry.maxLuminance = parseFloat(maxLMatch[1]);

        var maxAvgLMatch = body.match(/max_avg_luminance\s*=\s*([0-9.]+)/);
        if (maxAvgLMatch)
            entry.maxAvgLuminance = parseFloat(maxAvgLMatch[1]);

        entries.push(entry);
    }
    return entries;
}

function parseWorkspacesLua(luaText) {
    var rulesById = {};
    var maxWsId = 0;
    if (!luaText)
        return { "rulesById": rulesById, "maxWsId": 0, "hasRules": false };

    var hasRules = false;
    var blocks = luaText.split("hl.workspace_rule");
    for (var b = 1; b < blocks.length; b++) {
        var blk = blocks[b];
        var endIdx = blk.indexOf("})");
        if (endIdx < 0)
            continue;

        var body = blk.substring(0, endIdx);
        var monMatch = body.match(/monitor\s*=\s*["']([^"']*)["']/);
        var defMatch = body.match(/default\s*=\s*(true|\(i\s*==\s*1\)|i\s*==\s*1)/);
        var perMatch = body.match(/persistent\s*=\s*true/);
        var onCreatedMatch = body.match(/on_created_empty\s*=\s*["']([^"']*)["']/);
        var defNameMatch = body.match(/default_name\s*=\s*["']([^"']*)["']/);
        var noBorderMatch = body.match(/no_border\s*=\s*(true|false)/);
        var borderOverrideVal = 0;
        if (noBorderMatch)
            borderOverrideVal = (noBorderMatch[1] === "true") ? 2 : 1;

        var borderSizeMatch = body.match(/(?:border_size|bordersize)\s*=\s*([0-9]+)/);
        var gapsInMatch = body.match(/(?:gaps_in|gapsin)\s*=\s*([0-9]+)/);
        var gapsOutMatch = body.match(/(?:gaps_out|gapsout)\s*=\s*([0-9]+)/);

        var ruleData = {
            "monitor": monMatch ? monMatch[1] : "",
            "monitorKey": monMatch ? monMatch[1] : "",
            "isDefault": !!defMatch && defMatch[1] === "true",
            "persistent": !!perMatch,
            "onCreatedEmpty": onCreatedMatch ? onCreatedMatch[1] : "",
            "defaultName": defNameMatch ? defNameMatch[1] : "",
            "borderOverride": borderOverrideVal,
            "borderSize": borderSizeMatch ? parseInt(borderSizeMatch[1], 10) : -1,
            "gapsIn": gapsInMatch ? parseInt(gapsInMatch[1], 10) : -1,
            "gapsOut": gapsOutMatch ? parseInt(gapsOutMatch[1], 10) : -1
        };

        var wsMatch = body.match(/workspace\s*=\s*["']([0-9]+)["']/);
        if (wsMatch) {
            var wsId = parseInt(wsMatch[1], 10);
            if (!isNaN(wsId) && wsId >= 1) {
                rulesById[wsId] = Object.assign({ "id": wsId }, ruleData);
                if (wsId > maxWsId) maxWsId = wsId;
                hasRules = true;
            }
            continue;
        }

        var tsNumMatch = body.match(/workspace\s*=\s*tostring\(\s*([0-9]+)\s*\)/);
        if (tsNumMatch) {
            var wsId2 = parseInt(tsNumMatch[1], 10);
            if (!isNaN(wsId2) && wsId2 >= 1) {
                rulesById[wsId2] = Object.assign({ "id": wsId2 }, ruleData);
                if (wsId2 > maxWsId) maxWsId = wsId2;
                hasRules = true;
            }
            continue;
        }

        if (body.match(/workspace\s*=\s*tostring\s*\(/)) {
            var forMatch = blocks[b - 1].match(/for\s+\w+\s*=\s*(\d+)\s*,\s*(\d+)\s*do/);
            if (!forMatch)
                continue;
            var from = parseInt(forMatch[1], 10);
            var to = parseInt(forMatch[2], 10);
            for (var k = from; k <= to; k++) {
                if (k < 1)
                    continue;
                var isDef = defMatch && (defMatch[1] === "true" || (defMatch[0].indexOf("== 1") >= 0 && k === 1));
                rulesById[k] = Object.assign({ "id": k }, ruleData, { "isDefault": !!isDef });
                if (k > maxWsId) maxWsId = k;
                hasRules = true;
            }
        }
    }

    return { "rulesById": rulesById, "maxWsId": maxWsId, "hasRules": hasRules };
}

function createEmptyStore() {
    return {
        "version": 1,
        "activeSetupKey": "",
        "monitors": {},
        "setups": {}
    };
}

function normalizeStore(raw) {
    if (!raw || typeof raw !== "object" || typeof raw.version !== "number")
        return null;
    var store = createEmptyStore();
    store.version = raw.version;
    store.activeSetupKey = typeof raw.activeSetupKey === "string" ? raw.activeSetupKey : "";
    if (raw.monitors && typeof raw.monitors === "object" && !Array.isArray(raw.monitors)) {
        for (var mk in raw.monitors) {
            if (Object.prototype.hasOwnProperty.call(raw.monitors, mk) && raw.monitors[mk])
                store.monitors[mk] = cloneObj(raw.monitors[mk]);
        }
    }
    if (raw.setups && typeof raw.setups === "object" && !Array.isArray(raw.setups)) {
        for (var sk in raw.setups) {
            if (Object.prototype.hasOwnProperty.call(raw.setups, sk) && raw.setups[sk])
                store.setups[sk] = cloneObj(raw.setups[sk]);
        }
    }
    return store;
}

function parseStoreJson(jsonText) {
    if (!jsonText || !String(jsonText).trim())
        return null;
    try {
        return normalizeStore(JSON.parse(jsonText));
    } catch (e) {
        return null;
    }
}

function extractMonitorHardwareProfile(m, timestampStr) {
    return {
        "profileKey": m.profileKey,
        "lastPort": m.name,
        "description": m.description || "",
        "effectiveDescription": m.effectiveDescription || "",
        "make": m.make || "",
        "model": m.model || "",
        "serial": m.serial || "",
        "identifyByDescription": !!m.identifyByDescription,
        "width": m.width,
        "height": m.height,
        "refresh": m.refresh,
        "scale": m.scale,
        "transform": m.transform || "normal",
        "vrrMode": (typeof m.vrrMode === "number") ? m.vrrMode : (m.vrr ? 1 : 0),
        "vrr": !!m.vrr,
        "dpms": m.dpms !== false,
        "bitdepth": m.bitdepth || "auto",
        "colorManagement": m.colorManagement || "",
        "sdrBrightness": (typeof m.sdrBrightness === "number") ? m.sdrBrightness : 1.0,
        "sdrSaturation": (typeof m.sdrSaturation === "number") ? m.sdrSaturation : 1.0,
        "sdrMinLuminance": (typeof m.sdrMinLuminance === "number") ? m.sdrMinLuminance : 0.2,
        "sdrMaxLuminance": (typeof m.sdrMaxLuminance === "number") ? m.sdrMaxLuminance : 80.0,
        "minLuminance": (typeof m.minLuminance === "number") ? m.minLuminance : 0.0,
        "maxLuminance": (typeof m.maxLuminance === "number") ? m.maxLuminance : 800.0,
        "maxAvgLuminance": (typeof m.maxAvgLuminance === "number") ? m.maxAvgLuminance : 500.0,
        "updatedAt": timestampStr || ""
    };
}

function _applySavedProfileToLiveMonitor(liveMon, savedProfile, savedPos) {
    if (savedProfile) {
        if (typeof savedProfile.width === "number" && savedProfile.width > 0
            && typeof savedProfile.height === "number" && savedProfile.height > 0) {
            liveMon.width = savedProfile.width;
            liveMon.height = savedProfile.height;
        }
        if (typeof savedProfile.refresh === "number" && savedProfile.refresh > 0) {
            // Si la tasa live difiere <= 0.1Hz para la misma resolución, conservar precisión de availableModes
            var sameDims = savedProfile.width === liveMon.width && savedProfile.height === liveMon.height;
            if (!sameDims || Math.abs(savedProfile.refresh - liveMon.refresh) > 0.1)
                liveMon.refresh = savedProfile.refresh;
        }
        if (typeof savedProfile.scale === "number" && savedProfile.scale > 0)
            liveMon.scale = savedProfile.scale;
        if (savedProfile.transform)
            liveMon.transform = savedProfile.transform;
        if (typeof savedProfile.vrrMode === "number") {
            liveMon.vrrMode = savedProfile.vrrMode;
            liveMon.vrr = savedProfile.vrrMode > 0;
        } else if (typeof savedProfile.vrr === "boolean") {
            liveMon.vrr = savedProfile.vrr;
            liveMon.vrrMode = savedProfile.vrr ? 1 : 0;
        }
        if (typeof savedProfile.dpms === "boolean")
            liveMon.dpms = savedProfile.dpms;
        if (savedProfile.bitdepth !== undefined)
            liveMon.bitdepth = String(savedProfile.bitdepth);
        if (savedProfile.colorManagement !== undefined)
            liveMon.colorManagement = String(savedProfile.colorManagement || "");
        if (typeof savedProfile.sdrBrightness === "number")
            liveMon.sdrBrightness = savedProfile.sdrBrightness;
        if (typeof savedProfile.sdrSaturation === "number")
            liveMon.sdrSaturation = savedProfile.sdrSaturation;
        if (typeof savedProfile.sdrMinLuminance === "number")
            liveMon.sdrMinLuminance = savedProfile.sdrMinLuminance;
        if (typeof savedProfile.sdrMaxLuminance === "number")
            liveMon.sdrMaxLuminance = savedProfile.sdrMaxLuminance;
        if (typeof savedProfile.minLuminance === "number")
            liveMon.minLuminance = savedProfile.minLuminance;
        if (typeof savedProfile.maxLuminance === "number")
            liveMon.maxLuminance = savedProfile.maxLuminance;
        if (typeof savedProfile.maxAvgLuminance === "number")
            liveMon.maxAvgLuminance = savedProfile.maxAvgLuminance;
        if (typeof savedProfile.identifyByDescription === "boolean")
            liveMon.identifyByDescription = savedProfile.identifyByDescription && liveMon.hasUniqueDescription;
    }

    if (savedPos) {
        if (typeof savedPos.x === "number")
            liveMon.x = savedPos.x;
        if (typeof savedPos.y === "number")
            liveMon.y = savedPos.y;
        if (typeof savedPos.disabled === "boolean")
            liveMon.disabled = savedPos.disabled;
        if (typeof savedPos.mirror === "string")
            liveMon.mirror = savedPos.mirror;
    }
}

function _applyLuaEntryToMonitor(liveMon, entry, isFirstMigration) {
    if (!liveMon || !entry)
        return;
    if (entry.explicitPortIdentify)
        liveMon.identifyByDescription = false;
    else if (entry.isDesc && liveMon.hasUniqueDescription)
        liveMon.identifyByDescription = true;
    else if (isFirstMigration && liveMon.hasUniqueDescription)
        liveMon.identifyByDescription = true;

    if (entry.disabled)
        liveMon.disabled = true;
    if (typeof entry.width === "number" && entry.width > 0 && typeof entry.height === "number" && entry.height > 0) {
        var sameDims = (entry.width === liveMon.width && entry.height === liveMon.height);
        liveMon.width = entry.width;
        liveMon.height = entry.height;
        if (typeof entry.refresh === "number" && entry.refresh > 0) {
            if (!sameDims || Math.abs(entry.refresh - liveMon.refresh) > 0.1)
                liveMon.refresh = entry.refresh;
        }
    }
    if (typeof entry.x === "number")
        liveMon.x = entry.x;
    if (typeof entry.y === "number")
        liveMon.y = entry.y;
    if (typeof entry.scale === "number" && entry.scale > 0)
        liveMon.scale = entry.scale;
    if (entry.transform)
        liveMon.transform = entry.transform;
    if (entry.mirror && !liveMon.mirror)
        liveMon.mirror = entry.mirror;
    if (typeof entry.vrrMode === "number") {
        liveMon.vrrMode = entry.vrrMode;
        liveMon.vrr = entry.vrrMode > 0;
    }
    if (entry.bitdepth)
        liveMon.bitdepth = String(entry.bitdepth);
    if (entry.colorManagement)
        liveMon.colorManagement = entry.colorManagement;
    if (typeof entry.sdrBrightness === "number")
        liveMon.sdrBrightness = entry.sdrBrightness;
    if (typeof entry.sdrSaturation === "number")
        liveMon.sdrSaturation = entry.sdrSaturation;
    if (typeof entry.sdrMinLuminance === "number")
        liveMon.sdrMinLuminance = entry.sdrMinLuminance;
    if (typeof entry.sdrMaxLuminance === "number")
        liveMon.sdrMaxLuminance = entry.sdrMaxLuminance;
    if (typeof entry.minLuminance === "number")
        liveMon.minLuminance = entry.minLuminance;
    if (typeof entry.maxLuminance === "number")
        liveMon.maxLuminance = entry.maxLuminance;
    if (typeof entry.maxAvgLuminance === "number")
        liveMon.maxAvgLuminance = entry.maxAvgLuminance;
}

function _matchLuaEntryToMonitor(entry, monitors) {
    if (!entry || !monitors)
        return null;
    if (entry.isDesc) {
        for (var i = 0; i < monitors.length; i++) {
            var m = monitors[i];
            if (m.effectiveDescription === entry.descValue || m.description === entry.descValue)
                return m;
        }
        for (var j = 0; j < monitors.length; j++) {
            var m2 = monitors[j];
            var d = m2.effectiveDescription || m2.description || "";
            if (d && (d.indexOf(entry.descValue) >= 0 || entry.descValue.indexOf(d) >= 0))
                return m2;
        }
        return null;
    }
    for (var k = 0; k < monitors.length; k++) {
        if (monitors[k].name === entry.output)
            return monitors[k];
    }
    return null;
}

function _orderMonitorsForWorkspaces(monitors) {
    var realMons = [];
    var fallbackMons = [];
    for (var i = 0; i < monitors.length; i++) {
        var mon = monitors[i];
        if (!mon || !mon.name)
            continue;
        if (isVirtualMonitorName(mon.name))
            fallbackMons.push(mon);
        else
            realMons.push(mon);
    }
    var targetMons = realMons.length > 0 ? realMons : fallbackMons;
    var orderedMons = [];
    if (targetMons.length > 0) {
        var primaryIdx = 0;
        var foundPrimary = false;
        for (var p = 0; p < targetMons.length; p++) {
            if ((targetMons[p].x || 0) === 0 && (targetMons[p].y || 0) === 0) {
                primaryIdx = p;
                foundPrimary = true;
                break;
            }
        }
        if (!foundPrimary) {
            for (var p2 = 0; p2 < targetMons.length; p2++) {
                if ((targetMons[p2].x || 0) === 0) {
                    primaryIdx = p2;
                    foundPrimary = true;
                    break;
                }
            }
        }
        if (!foundPrimary) {
            for (var p3 = 0; p3 < targetMons.length; p3++) {
                if (targetMons[p3].focused) {
                    primaryIdx = p3;
                    foundPrimary = true;
                    break;
                }
            }
        }
        orderedMons.push(targetMons[primaryIdx]);
        for (var o = 0; o < targetMons.length; o++) {
            if (o !== primaryIdx)
                orderedMons.push(targetMons[o]);
        }
    }
    return orderedMons;
}

function buildDefaultWorkspaceRulesForMonitors(monitors) {
    var ordered = _orderMonitorsForWorkspaces(monitors || []);
    var rules = [];
    if (ordered.length === 0) {
        for (var fb = 0; fb < 10; fb++) {
            rules.push(makeDefaultWorkspaceRule(fb + 1, "FALLBACK", fb === 0, "FALLBACK"));
        }
        return rules;
    }
    for (var m = 0; m < ordered.length; m++) {
        var mon = ordered[m];
        var startId = m * 10 + 1;
        for (var w = 0; w < 10; w++) {
            rules.push(makeDefaultWorkspaceRule(startId + w, mon.name, w === 0, mon.profileKey || ("port:" + mon.name)));
        }
    }
    return rules;
}

function _resolveMonitorTargetToKeyAndName(rawTarget, monitors) {
    var t = String(rawTarget || "").trim();
    if (t === "")
        return { "monitor": "", "monitorKey": "" };
    if (t === "FALLBACK")
        return { "monitor": "FALLBACK", "monitorKey": "FALLBACK" };

    if (t.indexOf("desc:") === 0) {
        var descVal = t.substring(5).trim();
        for (var i = 0; i < monitors.length; i++) {
            var m = monitors[i];
            if (m.effectiveDescription === descVal || m.description === descVal) {
                return { "monitor": m.name, "monitorKey": m.profileKey || t };
            }
        }
        return { "monitor": t, "monitorKey": t };
    }

    for (var j = 0; j < monitors.length; j++) {
        var m2 = monitors[j];
        if (m2.name === t || m2.profileKey === t) {
            return { "monitor": m2.name, "monitorKey": m2.profileKey || ("port:" + m2.name) };
        }
    }
    if (t.indexOf("port:") === 0)
        return { "monitor": t.substring(5), "monitorKey": t };
    return { "monitor": t, "monitorKey": "port:" + t };
}

function _isAutoGeneratedFallbackBlock(rulesSlice) {
    if (!rulesSlice || rulesSlice.length !== 10)
        return false;
    for (var i = 0; i < rulesSlice.length; i++) {
        var r = rulesSlice[i];
        if (!r || r.monitor !== "FALLBACK")
            return false;
        if (!!r.isDefault !== (i === 0))
            return false;
        if (r.persistent || r.onCreatedEmpty || r.defaultName || (r.borderOverride || 0) !== 0
            || (typeof r.borderSize === "number" && r.borderSize >= 0)
            || (typeof r.gapsIn === "number" && r.gapsIn >= 0)
            || (typeof r.gapsOut === "number" && r.gapsOut >= 0)) {
            return false;
        }
    }
    return true;
}

function materializeWorkspaceRulesForUI(storedRules, monitors) {
    if (!Array.isArray(storedRules) || storedRules.length === 0)
        return [];

    var byId = {};
    var maxId = 0;
    for (var i = 0; i < storedRules.length; i++) {
        var sr = storedRules[i];
        if (!sr || typeof sr.id !== "number" || sr.id < 1)
            continue;
        var resolved = _resolveMonitorTargetToKeyAndName(sr.monitorKey !== undefined ? sr.monitorKey : sr.monitor, monitors);
        var copy = cloneObj(sr);
        copy.monitor = resolved.monitor;
        copy.monitorKey = resolved.monitorKey;
        if (copy.monitor === "")
            copy.isDefault = false;
        byId[sr.id] = copy;
        if (sr.id > maxId) maxId = sr.id;
    }
    if (maxId === 0)
        return [];

    var out = [];
    for (var id = 1; id <= maxId; id++) {
        out.push(byId[id] || makeDefaultWorkspaceRule(id, "", false, ""));
    }
    return trimTrailingEmptyWorkspaceRules(out);
}

function _extractWorkspaceRulesFromLua(luaText, monitors, pruneLegacyFallback) {
    var parsed = parseWorkspacesLua(luaText);
    if (!parsed.hasRules)
        return { "rules": [], "hasRules": false, "prunedFallback": false };

    var rules = [];
    for (var id = 1; id <= parsed.maxWsId; id++) {
        var raw = parsed.rulesById[id];
        if (!raw) {
            rules.push(makeDefaultWorkspaceRule(id, "", false, ""));
            continue;
        }
        var resolved = _resolveMonitorTargetToKeyAndName(raw.monitor, monitors);
        var item = cloneObj(raw);
        item.monitor = resolved.monitor;
        item.monitorKey = resolved.monitorKey;
        if (item.monitor === "")
            item.isDefault = false;
        rules.push(item);
    }

    var prunedFallback = false;
    if (pruneLegacyFallback && hasRealMonitorIn(monitors) && rules.length >= 20) {
        var tail10 = rules.slice(rules.length - 10);
        if (_isAutoGeneratedFallbackBlock(tail10)) {
            rules = rules.slice(0, rules.length - 10);
            prunedFallback = true;
        }
    }

    rules = trimTrailingEmptyWorkspaceRules(rules);
    return { "rules": rules, "hasRules": true, "prunedFallback": prunedFallback };
}

function _buildSingleMonitorLuaLines(m, isConnected) {
    var lines = [];
    var targetOutput = (m.identifyByDescription && m.effectiveDescription)
        ? ("desc:" + m.effectiveDescription)
        : (m.name || m.lastPort || "");
    if (!targetOutput && m.profileKey && m.profileKey.indexOf("desc:") === 0)
        targetOutput = m.profileKey.split("@")[0];
    if (!targetOutput)
        return lines;

    var statusTag = isConnected ? "Activo" : "Guardado";
    var portLabel = m.name || m.lastPort || "";
    var descLabel = m.effectiveDescription || m.description || "";
    lines.push("-- [" + statusTag + "] " + portLabel + (descLabel ? (" | " + descLabel) : ""));
    if (!m.identifyByDescription && descLabel)
        lines.push("-- qs-identify: port");

    if (m.disabled) {
        lines.push("hl.monitor({");
        lines.push('    output   = "' + targetOutput + '",');
        lines.push("    disabled = true,");
        lines.push("})");
        return lines;
    }

    var mode = m.width + "x" + m.height + "@" + m.refresh;
    var pos = (typeof m.x === "number" ? m.x : 0) + "x" + (typeof m.y === "number" ? m.y : 0);
    lines.push("hl.monitor({");
    lines.push('    output    = "' + targetOutput + '",');
    lines.push('    mode      = "' + mode + '",');
    lines.push('    position  = "' + pos + '",');
    lines.push("    scale     = " + m.scale + ",");
    if (m.transform && m.transform !== "normal") {
        var t = TRANSFORM_CODES[m.transform] || 0;
        lines.push("    transform = " + t + ",");
    }
    if (m.mirror)
        lines.push('    mirror    = "' + m.mirror + '",');

    if (m.bitdepth === "10" || m.bitdepth === 10 || m.bitdepth === true)
        lines.push("    bitdepth  = 10,");
    else if (m.bitdepth === "8" || m.bitdepth === 8)
        lines.push("    bitdepth  = 8,");

    var vrrVal = (typeof m.vrrMode === "number") ? m.vrrMode : (m.vrr ? 1 : 0);
    if (vrrVal > 0)
        lines.push("    vrr       = " + vrrVal + ",");

    if (m.colorManagement)
        lines.push('    cm        = "' + m.colorManagement + '",');

    if (typeof m.sdrBrightness === "number" && Math.abs(m.sdrBrightness - 1.0) > 0.01)
        lines.push("    sdrbrightness = " + m.sdrBrightness + ",");

    if (typeof m.sdrSaturation === "number" && Math.abs(m.sdrSaturation - 1.0) > 0.01)
        lines.push("    sdrsaturation = " + m.sdrSaturation + ",");

    if (typeof m.sdrMinLuminance === "number" && Math.abs(m.sdrMinLuminance - 0.2) > 0.01)
        lines.push("    sdr_min_luminance = " + m.sdrMinLuminance + ",");

    if (typeof m.sdrMaxLuminance === "number" && m.sdrMaxLuminance !== 80)
        lines.push("    sdr_max_luminance = " + m.sdrMaxLuminance + ",");

    if (typeof m.minLuminance === "number" && m.minLuminance > 0)
        lines.push("    min_luminance = " + m.minLuminance + ",");

    if (typeof m.maxLuminance === "number" && m.maxLuminance > 0)
        lines.push("    max_luminance = " + m.maxLuminance + ",");

    if (typeof m.maxAvgLuminance === "number" && m.maxAvgLuminance > 0)
        lines.push("    max_avg_luminance = " + m.maxAvgLuminance + ",");

    lines.push("})");
    return lines;
}

function buildMonitorsLua(monitors, store, timestampStr) {
    var ts = timestampStr || new Date().toISOString().replace("T", " ").substring(0, 19);
    var lines = [
        "-- Generated by Quickshell Config (DisplaysManager) on " + ts + ".",
        "-- Per-monitor EDID profiles (desc:) + catch-all fallback."
    ];
    var hasReal = hasRealMonitorIn(monitors || []);
    var activeKeys = {};
    var activePorts = {};

    for (var i = 0; i < (monitors || []).length; i++) {
        var m = monitors[i];
        if (!m || !m.name || (hasReal && isVirtualMonitorName(m.name)))
            continue;
        activeKeys[m.profileKey || ("port:" + m.name)] = true;
        activePorts[m.name] = true;
        var blockLines = _buildSingleMonitorLuaLines(m, true);
        for (var j = 0; j < blockLines.length; j++)
            lines.push(blockLines[j]);
    }

    // Preservar perfiles guardados de monitores desconectados que usen desc: único
    // (nunca emitir bloques port-only desconectados para no pisar otro monitor en ese puerto)
    if (store && store.monitors) {
        var savedKeys = Object.keys(store.monitors).sort();
        for (var s = 0; s < savedKeys.length; s++) {
            var pk = savedKeys[s];
            if (activeKeys[pk])
                continue;
            var prof = store.monitors[pk];
            if (!prof || !prof.identifyByDescription)
                continue;
            if (pk.indexOf("desc:") !== 0 || pk.indexOf("@") >= 0)
                continue;
            var offlineCopy = cloneObj(prof);
            offlineCopy.x = 0;
            offlineCopy.y = 0;
            offlineCopy.disabled = false;
            offlineCopy.mirror = "";
            var offLines = _buildSingleMonitorLuaLines(offlineCopy, false);
            for (var oj = 0; oj < offLines.length; oj++)
                lines.push(offLines[oj]);
        }
    }

    lines.push("-- Fallback para monitores nuevos sin perfil guardado");
    lines.push("hl.monitor({");
    lines.push('    output   = "",');
    lines.push('    mode     = "preferred",');
    lines.push('    position = "auto",');
    lines.push("    scale    = 1,");
    lines.push("})");

    return lines.join("\n") + "\n";
}

function buildWorkspacesLua(workspaceRules, monitors, timestampStr) {
    var ts = timestampStr || new Date().toISOString().replace("T", " ").substring(0, 19);
    var lines = ["-- Generated by Quickshell Config (DisplaysManager) on " + ts + "."];
    var monByName = {};
    var monByKey = {};
    var monitorNames = [];
    for (var m = 0; m < (monitors || []).length; m++) {
        var mon = monitors[m];
        if (!mon || !mon.name)
            continue;
        monByName[mon.name] = mon;
        if (mon.profileKey)
            monByKey[mon.profileKey] = mon;
        monitorNames.push(mon.name);
    }

    var writtenCount = 0;
    for (var i = 0; i < (workspaceRules || []).length; i++) {
        var r = workspaceRules[i];
        if (!r)
            continue;
        var monStr = String(r.monitor || "").trim();
        var monKey = String(r.monitorKey || "").trim();
        if (!monStr)
            continue;

        var targetMonitor = monStr;
        if (monStr === "FALLBACK" || monKey === "FALLBACK") {
            targetMonitor = "FALLBACK";
        } else {
            var matched = monByKey[monKey] || monByName[monStr] || null;
            if (matched) {
                if (isVirtualMonitorName(matched.name) && monitorNames.indexOf(matched.name) < 0)
                    continue;
                targetMonitor = resolveLuaOutput(matched);
            } else if (isVirtualMonitorName(monStr) && monitorNames.indexOf(monStr) < 0) {
                continue;
            } else if (monKey && monKey.indexOf("desc:") === 0 && monKey.indexOf("@") < 0) {
                targetMonitor = monKey;
            }
        }

        var parts = [];
        parts.push('workspace = "' + r.id + '"');
        parts.push('monitor = "' + targetMonitor + '"');
        if (r.isDefault)
            parts.push("default = true");
        if (r.persistent)
            parts.push("persistent = true");
        if (r.onCreatedEmpty)
            parts.push('on_created_empty = "' + r.onCreatedEmpty + '"');
        if (r.defaultName)
            parts.push('default_name = "' + r.defaultName + '"');
        if (r.borderOverride === 2)
            parts.push("no_border = true");
        else if (r.borderOverride === 1)
            parts.push("no_border = false");
        if (typeof r.borderSize === "number" && r.borderSize >= 0)
            parts.push("border_size = " + r.borderSize);
        if (typeof r.gapsIn === "number" && r.gapsIn >= 0)
            parts.push("gaps_in = " + r.gapsIn);
        if (typeof r.gapsOut === "number" && r.gapsOut >= 0)
            parts.push("gaps_out = " + r.gapsOut);

        lines.push("hl.workspace_rule({ " + parts.join(", ") + " })");
        writtenCount++;
    }

    if (writtenCount === 0)
        lines.push("-- Sin reglas fijas de workspace; asignación dinámica de Hyprland.");

    return lines.join("\n") + "\n";
}

function stripGeneratedTimestamp(luaText) {
    if (!luaText)
        return "";
    return String(luaText).replace(/^--\s*Generated by Quickshell Config \(DisplaysManager\) on [^\n]*\n?/m, "");
}

function _normalizeSetupPositions(monitors) {
    var posMap = {};
    for (var i = 0; i < monitors.length; i++) {
        var m = monitors[i];
        if (!m || !m.profileKey)
            continue;
        posMap[m.profileKey] = {
            "x": typeof m.x === "number" ? m.x : 0,
            "y": typeof m.y === "number" ? m.y : 0,
            "disabled": !!m.disabled,
            "mirror": m.mirror || ""
        };
    }
    return posMap;
}

function _normalizeRulesForStorage(uiRules, monitors) {
    var trimmed = trimTrailingEmptyWorkspaceRules(uiRules || []);
    var monByName = {};
    for (var m = 0; m < (monitors || []).length; m++) {
        if (monitors[m] && monitors[m].name)
            monByName[monitors[m].name] = monitors[m];
    }
    var out = [];
    for (var i = 0; i < trimmed.length; i++) {
        var r = trimmed[i];
        var copy = cloneObj(r);
        var monName = String(copy.monitor || "");
        if (monName === "") {
            copy.monitorKey = "";
            copy.isDefault = false;
        } else if (monName === "FALLBACK") {
            copy.monitorKey = "FALLBACK";
        } else if (monByName[monName]) {
            copy.monitorKey = monByName[monName].profileKey;
        } else if (!copy.monitorKey) {
            copy.monitorKey = monName.indexOf("desc:") === 0 ? monName : ("port:" + monName);
        }
        out.push(copy);
    }
    return out;
}

function reconcile(params) {
    var monitors = parseMonitorsJson(params.monitorsJsonText || "[]");
    if (!monitors)
        return null;

    var monitorsLuaText = params.monitorsLuaText || "";
    var workspacesLuaText = params.workspacesLuaText || "";
    var monitorsLuaMissing = !monitorsLuaText || monitorsLuaText.trim() === "";
    var workspacesLuaMissing = !workspacesLuaText || workspacesLuaText.trim() === "";
    var timestampStr = params.timestampStr || new Date().toISOString().replace("T", " ").substring(0, 19);

    var parsedStore = parseStoreJson(params.profilesJsonText || "");
    var isFirstMigration = !parsedStore;
    var store = parsedStore || createEmptyStore();
    var activeSetupKey = computeSetupKey(monitors);
    var parsedLuaMons = parseMonitorsLua(monitorsLuaText);

    var luaModified = false;
    var needsReload = false;

    if (isFirstMigration) {
        // Importar bloques de monitors.local.lua (incluyendo perfiles desc: desconectados)
        for (var i = 0; i < parsedLuaMons.length; i++) {
            var entry = parsedLuaMons[i];
            var matchedMon = _matchLuaEntryToMonitor(entry, monitors);
            if (matchedMon) {
                _applyLuaEntryToMonitor(matchedMon, entry, true);
                if (!entry.isDesc && matchedMon.hasUniqueDescription && !entry.explicitPortIdentify)
                    luaModified = true; // Migrar port-only a desc:
            } else if (entry.isDesc && entry.descValue) {
                var offKey = "desc:" + entry.descValue;
                store.monitors[offKey] = {
                    "profileKey": offKey,
                    "lastPort": entry.portHint || "",
                    "description": entry.descValue,
                    "effectiveDescription": entry.descValue,
                    "make": "",
                    "model": "",
                    "serial": "",
                    "identifyByDescription": true,
                    "width": entry.width || 1920,
                    "height": entry.height || 1080,
                    "refresh": entry.refresh || 60,
                    "scale": entry.scale || 1,
                    "transform": entry.transform || "normal",
                    "vrrMode": entry.vrrMode || 0,
                    "vrr": !!entry.vrr,
                    "dpms": true,
                    "bitdepth": entry.bitdepth || "auto",
                    "colorManagement": entry.colorManagement || "",
                    "sdrBrightness": entry.sdrBrightness !== undefined ? entry.sdrBrightness : 1.0,
                    "sdrSaturation": entry.sdrSaturation !== undefined ? entry.sdrSaturation : 1.0,
                    "sdrMinLuminance": entry.sdrMinLuminance !== undefined ? entry.sdrMinLuminance : 0.2,
                    "sdrMaxLuminance": entry.sdrMaxLuminance !== undefined ? entry.sdrMaxLuminance : 80.0,
                    "minLuminance": entry.minLuminance !== undefined ? entry.minLuminance : 0.0,
                    "maxLuminance": entry.maxLuminance !== undefined ? entry.maxLuminance : 800.0,
                    "maxAvgLuminance": entry.maxAvgLuminance !== undefined ? entry.maxAvgLuminance : 500.0,
                    "updatedAt": timestampStr
                };
            }
        }

        // Registrar perfiles de todos los monitores actualmente conectados
        for (var m = 0; m < monitors.length; m++) {
            store.monitors[monitors[m].profileKey] = extractMonitorHardwareProfile(monitors[m], timestampStr);
        }

        var wsParsedMig = _extractWorkspaceRulesFromLua(workspacesLuaText, monitors, true);
        var uiWsRulesMig;
        if (wsParsedMig.hasRules) {
            uiWsRulesMig = wsParsedMig.rules;
            if (wsParsedMig.prunedFallback) {
                luaModified = true;
                needsReload = true;
            }
        } else if (workspacesLuaMissing && monitors.length > 0) {
            uiWsRulesMig = buildDefaultWorkspaceRulesForMonitors(monitors);
        } else {
            uiWsRulesMig = [];
        }

        if (activeSetupKey) {
            store.activeSetupKey = activeSetupKey;
            store.setups[activeSetupKey] = {
                "positions": _normalizeSetupPositions(monitors),
                "workspacesConfigured": true,
                "workspaceRules": _normalizeRulesForStorage(uiWsRulesMig, monitors)
            };
        }

        var migMonLua = (!monitorsLuaMissing) ? buildMonitorsLua(monitors, store, timestampStr) : monitorsLuaText;
        var migWsLua = (!workspacesLuaMissing) ? buildWorkspacesLua(uiWsRulesMig, monitors, timestampStr) : workspacesLuaText;
        var shouldWriteMig = !monitorsLuaMissing && !workspacesLuaMissing && (
            stripGeneratedTimestamp(migMonLua) !== stripGeneratedTimestamp(monitorsLuaText)
            || stripGeneratedTimestamp(migWsLua) !== stripGeneratedTimestamp(workspacesLuaText)
        );
        if (shouldWriteMig && stripGeneratedTimestamp(migWsLua) !== stripGeneratedTimestamp(workspacesLuaText))
            needsReload = true;

        return {
            "monitors": monitors,
            "workspaceRules": uiWsRulesMig,
            "store": store,
            "monitorsLua": migMonLua,
            "workspacesLua": migWsLua,
            "storeChanged": true,
            "writeLua": shouldWriteMig || luaModified,
            "needsReload": needsReload
        };
    }

    // Flujo normal con store existente
    var setupChanged = (activeSetupKey !== "" && activeSetupKey !== store.activeSetupKey);
    var uiWsRules = [];

    if (!setupChanged) {
        // Mismo setup activo: respetar estado live + overrides de Lua + workspaces.local.lua
        for (var li = 0; li < parsedLuaMons.length; li++) {
            var lEntry = parsedLuaMons[li];
            var lMon = _matchLuaEntryToMonitor(lEntry, monitors);
            if (lMon)
                _applyLuaEntryToMonitor(lMon, lEntry, false);
        }

        var storeUpdated = false;
        for (var cm = 0; cm < monitors.length; cm++) {
            var curMon = monitors[cm];
            var existingProf = store.monitors[curMon.profileKey];
            if (!existingProf) {
                store.monitors[curMon.profileKey] = extractMonitorHardwareProfile(curMon, timestampStr);
                storeUpdated = true;
            } else {
                // Mantener lastPort actualizado sin pisar configuración live
                if (existingProf.lastPort !== curMon.name) {
                    existingProf.lastPort = curMon.name;
                    storeUpdated = true;
                }
                if (typeof existingProf.identifyByDescription === "boolean")
                    curMon.identifyByDescription = existingProf.identifyByDescription && curMon.hasUniqueDescription;
            }
        }

        var existingSetup = activeSetupKey ? store.setups[activeSetupKey] : null;
        if (existingSetup && existingSetup.workspacesConfigured) {
            if (!workspacesLuaMissing) {
                var wsParsedSame = _extractWorkspaceRulesFromLua(workspacesLuaText, monitors, false);
                uiWsRules = wsParsedSame.hasRules ? wsParsedSame.rules : [];
            } else {
                uiWsRules = materializeWorkspaceRulesForUI(existingSetup.workspaceRules || [], monitors);
            }
        } else {
            var wsFallbackSame = _extractWorkspaceRulesFromLua(workspacesLuaText, monitors, false);
            if (wsFallbackSame.hasRules) {
                uiWsRules = wsFallbackSame.rules;
            } else if (workspacesLuaMissing) {
                uiWsRules = buildDefaultWorkspaceRulesForMonitors(monitors);
            } else {
                uiWsRules = [];
            }
            if (activeSetupKey) {
                store.setups[activeSetupKey] = {
                    "positions": _normalizeSetupPositions(monitors),
                    "workspacesConfigured": true,
                    "workspaceRules": _normalizeRulesForStorage(uiWsRules, monitors)
                };
                storeUpdated = true;
            }
        }

        var outMonLuaSame = buildMonitorsLua(monitors, store, timestampStr);
        var outWsLuaSame = buildWorkspacesLua(uiWsRules, monitors, timestampStr);
        var shouldRewriteSame = !monitorsLuaMissing && !workspacesLuaMissing
            && (stripGeneratedTimestamp(outMonLuaSame) !== stripGeneratedTimestamp(monitorsLuaText));

        return {
            "monitors": monitors,
            "workspaceRules": uiWsRules,
            "store": store,
            "monitorsLua": outMonLuaSame,
            "workspacesLua": outWsLuaSame,
            "storeChanged": storeUpdated,
            "writeLua": shouldRewriteSame,
            "needsReload": false
        };
    }

    // Setup cambió (nuevo monitor en el mismo puerto, o conexión/desconexión de pantalla)
    var savedSetup = store.setups[activeSetupKey] || null;
    for (var nm = 0; nm < monitors.length; nm++) {
        var liveM = monitors[nm];
        var savedM = store.monitors[liveM.profileKey] || null;
        var savedP = (savedSetup && savedSetup.positions) ? (savedSetup.positions[liveM.profileKey] || null) : null;
        if (savedM) {
            _applySavedProfileToLiveMonitor(liveM, savedM, savedP);
            savedM.lastPort = liveM.name;
            savedM.updatedAt = timestampStr;
        } else {
            // Monitor nuevo: conservar resolución/modo detectado por Hyprland sin heredar de otro monitor
            if (monitors.length === 1 && !liveM.disabled) {
                liveM.x = 0;
                liveM.y = 0;
            }
            store.monitors[liveM.profileKey] = extractMonitorHardwareProfile(liveM, timestampStr);
        }
    }

    if (monitors.length === 1 && (!savedSetup || !savedSetup.positions || !savedSetup.positions[monitors[0].profileKey])) {
        monitors[0].x = 0;
        monitors[0].y = 0;
    }

    if (savedSetup && savedSetup.workspacesConfigured) {
        uiWsRules = materializeWorkspaceRulesForUI(savedSetup.workspaceRules || [], monitors);
    } else {
        uiWsRules = buildDefaultWorkspaceRulesForMonitors(monitors);
        store.setups[activeSetupKey] = {
            "positions": _normalizeSetupPositions(monitors),
            "workspacesConfigured": true,
            "workspaceRules": _normalizeRulesForStorage(uiWsRules, monitors)
        };
    }

    store.activeSetupKey = activeSetupKey;
    var nextMonLua = buildMonitorsLua(monitors, store, timestampStr);
    var nextWsLua = buildWorkspacesLua(uiWsRules, monitors, timestampStr);
    var filesExist = !monitorsLuaMissing && !workspacesLuaMissing;
    var diffMon = stripGeneratedTimestamp(nextMonLua) !== stripGeneratedTimestamp(monitorsLuaText);
    var diffWs = stripGeneratedTimestamp(nextWsLua) !== stripGeneratedTimestamp(workspacesLuaText);

    return {
        "monitors": monitors,
        "workspaceRules": uiWsRules,
        "store": store,
        "monitorsLua": nextMonLua,
        "workspacesLua": nextWsLua,
        "storeChanged": true,
        "writeLua": filesExist && (diffMon || diffWs),
        "needsReload": filesExist && (diffMon || diffWs)
    };
}

function commitActiveSetup(store, monitors, uiWorkspaceRules, timestampStr) {
    var nextStore = normalizeStore(store) || createEmptyStore();
    var ts = timestampStr || new Date().toISOString().replace("T", " ").substring(0, 19);
    var activeSetupKey = computeSetupKey(monitors || []);

    for (var i = 0; i < (monitors || []).length; i++) {
        var m = monitors[i];
        if (!m || !m.profileKey)
            continue;
        nextStore.monitors[m.profileKey] = extractMonitorHardwareProfile(m, ts);
    }

    var normalizedWs = _normalizeRulesForStorage(uiWorkspaceRules || [], monitors || []);
    if (activeSetupKey) {
        nextStore.activeSetupKey = activeSetupKey;
        nextStore.setups[activeSetupKey] = {
            "positions": _normalizeSetupPositions(monitors || []),
            "workspacesConfigured": true,
            "workspaceRules": normalizedWs
        };
    }

    var cleanUiWs = materializeWorkspaceRulesForUI(normalizedWs, monitors || []);
    return {
        "store": nextStore,
        "workspaceRules": cleanUiWs,
        "monitorsLua": buildMonitorsLua(monitors || [], nextStore, ts),
        "workspacesLua": buildWorkspacesLua(cleanUiWs, monitors || [], ts)
    };
}

function getDisconnectedProfiles(store, activeMonitors) {
    if (!store || !store.monitors)
        return [];
    var activeKeys = {};
    for (var i = 0; i < (activeMonitors || []).length; i++) {
        var am = activeMonitors[i];
        if (am && am.profileKey)
            activeKeys[am.profileKey] = true;
    }
    var out = [];
    var keys = Object.keys(store.monitors).sort();
    for (var j = 0; j < keys.length; j++) {
        var pk = keys[j];
        if (activeKeys[pk])
            continue;
        var p = store.monitors[pk];
        if (!p)
            continue;
        out.push(cloneObj(p));
    }
    return out;
}

function forgetMonitorProfile(store, profileKey, activeMonitors, timestampStr) {
    var nextStore = normalizeStore(store) || createEmptyStore();
    if (profileKey && nextStore.monitors && Object.prototype.hasOwnProperty.call(nextStore.monitors, profileKey)) {
        delete nextStore.monitors[profileKey];
    }
    if (nextStore.setups) {
        for (var sk in nextStore.setups) {
            if (!Object.prototype.hasOwnProperty.call(nextStore.setups, sk))
                continue;
            var parts = sk.split("|");
            if (parts.indexOf(profileKey) >= 0 && sk !== nextStore.activeSetupKey) {
                delete nextStore.setups[sk];
            }
        }
    }
    var ts = timestampStr || new Date().toISOString().replace("T", " ").substring(0, 19);
    return {
        "store": nextStore,
        "monitorsLua": buildMonitorsLua(activeMonitors || [], nextStore, ts)
    };
}

function formatMonitorTargetLabel(monitorKey, monitors, store) {
    var k = String(monitorKey || "");
    if (!k)
        return "";
    if (k === "FALLBACK")
        return "Fallback";
    for (var i = 0; i < (monitors || []).length; i++) {
        var m = monitors[i];
        if (m.name === k || m.profileKey === k)
            return m.name;
    }
    if (store && store.monitors && store.monitors[k]) {
        var p = store.monitors[k];
        var label = p.effectiveDescription || p.description || k;
        if (p.lastPort)
            return p.lastPort + " (" + label + ")";
        return label;
    }
    if (k.indexOf("desc:") === 0)
        return k.substring(5).trim();
    if (k.indexOf("port:") === 0)
        return k.substring(5).trim();
    return k;
}
