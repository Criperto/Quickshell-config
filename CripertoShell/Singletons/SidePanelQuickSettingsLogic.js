.pragma library

// SidePanelQuickSettingsLogic.js — Lógica pura para la grilla automática de Ajustes Rápidos,
// invariante mínimo de 1 botón/acción y evaluación de scripts personalizados.

var MAX_ROWS = 5;
var MAX_TILES_PER_ROW = 4;
var ALLOWED_EVAL_MODES = ["auto", "exit_code", "stdout_text", "json"];
var SLIDER_ROW_TYPES = { "volume": true, "brightness": true };

function isSliderRowType(t) {
    return !!(t && SLIDER_ROW_TYPES[String(t)]);
}

var BUILTIN_IDS = [
    "wifi",
    "bluetooth",
    "nightlight",
    "recording",
    "tray",
    "dnd",
    "gamemode",
    "caffeine",
    "powerprofile",
    "wallpapers",
    "calendar",
    "settings",
    "lock",
    "powermenu"
];

function defaultRows() {
    return [
        { type: "tiles", columns: 2, items: ["wifi", "bluetooth"] },
        { type: "tiles", columns: 2, items: ["nightlight", "recording"] },
        { type: "volume" }
    ];
}

function clampIntervalSec(sec) {
    var n = parseInt(sec, 10);
    if (isNaN(n) || n < 0) return 0;
    if (n > 300) return 300;
    return n;
}

function sanitizeEvalMode(mode) {
    var m = (mode || "").toString().trim().toLowerCase();
    for (var i = 0; i < ALLOWED_EVAL_MODES.length; i++) {
        if (ALLOWED_EVAL_MODES[i] === m) return m;
    }
    return "auto";
}

// Convierte arreglos JS nativos y secuencias QML/Qt (V4Sequence, QVariantList) en Array JS estándar.
function asArray(val) {
    if (!val) return [];
    if (Array.isArray(val)) return val.slice();
    if (typeof val === "object" && typeof val.length === "number") {
        var out = [];
        for (var i = 0; i < val.length; i++) {
            out.push(val[i]);
        }
        return out;
    }
    return [];
}

function _cloneRows(rows) {
    var out = [];
    var list = asArray(rows);
    for (var i = 0; i < list.length; i++) {
        var r = list[i];
        if (!r || typeof r !== "object") continue;
        if (isSliderRowType(r.type)) {
            out.push({ type: String(r.type) });
        } else {
            var items = asArray(r.items);
            out.push({ type: "tiles", columns: items.length, items: items });
        }
    }
    return out;
}

function _slugifyId(text) {
    var base = (text || "btn").toString().toLowerCase().trim()
        .replace(/[^a-z0-9]+/g, "_")
        .replace(/^_+|_+$/g, "");
    if (!base) base = "btn";
    return "custom_" + base;
}

function normalizeCustomButton(raw, fallbackIdx) {
    var obj = (raw && typeof raw === "object") ? raw : {};
    var label = (obj.label !== undefined && obj.label !== null) ? String(obj.label).trim() : "";
    if (!label) label = "Custom " + ((fallbackIdx || 0) + 1);

    var id = (obj.id !== undefined && obj.id !== null) ? String(obj.id).trim() : "";
    if (!id) id = _slugifyId(label);
    if (id.indexOf("custom_") !== 0) id = "custom_" + id.replace(/^_+/, "");

    var icon = (obj.icon !== undefined && obj.icon !== null) ? String(obj.icon).trim() : "";
    if (!icon) icon = "terminal.svg";

    var intervalVal = (obj.statusIntervalSec !== undefined && obj.statusIntervalSec !== null)
        ? clampIntervalSec(obj.statusIntervalSec)
        : 5;

    return {
        id: id,
        label: label,
        icon: icon,
        colorizeIcon: obj.colorizeIcon !== false,
        onClickCommand: (obj.onClickCommand !== undefined && obj.onClickCommand !== null) ? String(obj.onClickCommand) : "",
        onRightClickCommand: (obj.onRightClickCommand !== undefined && obj.onRightClickCommand !== null) ? String(obj.onRightClickCommand) : "",
        statusCommand: (obj.statusCommand !== undefined && obj.statusCommand !== null) ? String(obj.statusCommand) : "",
        statusEvalMode: sanitizeEvalMode(obj.statusEvalMode),
        statusIntervalSec: intervalVal
    };
}

function normalizeCustomButtons(rawInput) {
    var arr = rawInput;
    if (typeof rawInput === "string") {
        var trimmed = rawInput.trim();
        if (trimmed === "") return [];
        try {
            arr = JSON.parse(trimmed);
        } catch (e) {
            return [];
        }
    }
    var list = asArray(arr);
    if (list.length === 0) return [];

    var out = [];
    var seen = {};
    for (var i = 0; i < list.length; i++) {
        if (!list[i] || typeof list[i] !== "object") continue;
        var norm = normalizeCustomButton(list[i], out.length);
        var uniqueId = norm.id;
        var suffix = 2;
        while (seen[uniqueId]) {
            uniqueId = norm.id + "_" + suffix;
            suffix++;
        }
        norm.id = uniqueId;
        seen[uniqueId] = true;
        out.push(norm);
    }
    return out;
}

function buildValidTileIdMap(customButtons) {
    var map = {};
    for (var i = 0; i < BUILTIN_IDS.length; i++) {
        map[BUILTIN_IDS[i]] = true;
    }
    var customList = asArray(customButtons);
    for (var j = 0; j < customList.length; j++) {
        var b = customList[j];
        if (b && b.id) map[b.id] = true;
    }
    return map;
}

function countActiveItems(rows) {
    var list = asArray(rows);
    var count = 0;
    for (var i = 0; i < list.length; i++) {
        var r = list[i];
        if (!r || typeof r !== "object") continue;
        if (isSliderRowType(r.type)) {
            count += 1;
        } else {
            var items = asArray(r.items);
            for (var c = 0; c < items.length; c++) {
                if (items[c]) count += 1;
            }
        }
    }
    return count;
}

// Normaliza filas en modo automático:
// - Cero casillas vacías (filtra nulls/inválidos).
// - Cada fila "tiles" tiene de 1 a 4 botones; filas vacías se eliminan.
// - Máximo 5 filas y como máximo 1 fila de cada slider ("volume" / "brightness").
// - Garantiza invariante mínimo de >= 1 botón/acción y fallback al default base si está vacía.
function normalizeRows(rawInput, validIdMap) {
    var arr = rawInput;
    if (typeof rawInput === "string") {
        var trimmed = rawInput.trim();
        if (trimmed === "") return defaultRows();
        try {
            arr = JSON.parse(trimmed);
        } catch (e) {
            return defaultRows();
        }
    }
    var rowsArr = asArray(arr);
    if (rowsArr.length === 0) return defaultRows();

    var idMap = validIdMap || buildValidTileIdMap([]);
    var out = [];
    var seenSliders = {};
    var usedTiles = {};

    for (var i = 0; i < rowsArr.length && out.length < MAX_ROWS; i++) {
        var r = rowsArr[i];
        if (!r || typeof r !== "object") continue;
        if (isSliderRowType(r.type)) {
            var sType = String(r.type);
            if (!seenSliders[sType]) {
                seenSliders[sType] = true;
                out.push({ type: sType });
            }
            continue;
        }

        var srcItems = asArray(r.items);
        var items = [];
        for (var c = 0; c < srcItems.length && items.length < MAX_TILES_PER_ROW; c++) {
            var rawId = (srcItems[c] !== null && srcItems[c] !== undefined)
                ? String(srcItems[c]).trim()
                : "";
            if (rawId !== "" && !isSliderRowType(rawId) && idMap[rawId] && !usedTiles[rawId]) {
                usedTiles[rawId] = true;
                items.push(rawId);
            }
        }
        if (items.length > 0) {
            out.push({
                type: "tiles",
                columns: items.length,
                items: items
            });
        }
    }

    if (countActiveItems(out) === 0) {
        return defaultRows();
    }
    return out;
}

function hasSliderRow(rows, sliderType) {
    if (!isSliderRowType(sliderType)) return false;
    var list = asArray(rows);
    for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].type === sliderType) return true;
    }
    return false;
}

function hasVolumeRow(rows) {
    return hasSliderRow(rows, "volume");
}

function hasBrightnessRow(rows) {
    return hasSliderRow(rows, "brightness");
}

function hasTile(rows, tileId) {
    var clean = tileId ? String(tileId).trim() : "";
    if (!clean) return false;
    return !!getUsedTileIdMap(rows)[clean];
}

function getUsedTileIdMap(rows) {
    var used = {};
    var list = asArray(rows);
    for (var i = 0; i < list.length; i++) {
        var r = list[i];
        if (!r || r.type !== "tiles") continue;
        var items = asArray(r.items);
        for (var c = 0; c < items.length; c++) {
            if (items[c]) used[items[c]] = true;
        }
    }
    return used;
}

function getAvailableTileIds(rows, allIds) {
    var used = getUsedTileIdMap(rows);
    var out = [];
    var src = (allIds !== undefined && allIds !== null) ? asArray(allIds) : BUILTIN_IDS;
    for (var i = 0; i < src.length; i++) {
        var id = src[i];
        if (id && !used[id]) out.push(id);
    }
    return out;
}

function insertTileAt(rows, targetRowIdx, targetSlotIdx, tileId, validIdMap) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    var cleanId = tileId ? String(tileId).trim() : "";
    if (!cleanId || isSliderRowType(cleanId) || !idMap[cleanId]) {
        return normalizeRows(rows, idMap);
    }
    var next = removeTileIdEverywhere(rows, cleanId, idMap, true);
    if (targetRowIdx < 0 || targetRowIdx >= next.length) {
        return appendTileSmart(next, cleanId, idMap);
    }
    var row = next[targetRowIdx];
    if (!row || row.type !== "tiles" || row.items.length >= MAX_TILES_PER_ROW) {
        return normalizeRows(rows, idMap);
    }
    var idx = Math.max(0, Math.min(row.items.length, targetSlotIdx));
    row.items.splice(idx, 0, cleanId);
    row.columns = row.items.length;
    return normalizeRows(next, idMap);
}

function insertNewRowWithTile(rows, atRowIdx, tileId, validIdMap) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    var cleanId = tileId ? String(tileId).trim() : "";
    if (!cleanId || isSliderRowType(cleanId) || !idMap[cleanId]) {
        return normalizeRows(rows, idMap);
    }
    var next = removeTileIdEverywhere(rows, cleanId, idMap, true);
    if (next.length >= MAX_ROWS) {
        return normalizeRows(rows, idMap);
    }
    var idx = (typeof atRowIdx === "number" && !isNaN(atRowIdx))
        ? Math.max(0, Math.min(next.length, Math.round(atRowIdx)))
        : next.length;
    next.splice(idx, 0, { type: "tiles", columns: 1, items: [cleanId] });
    return normalizeRows(next, idMap);
}

function appendTileSmart(rows, tileId, validIdMap) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    var cleanId = tileId ? String(tileId).trim() : "";
    if (!cleanId || isSliderRowType(cleanId) || !idMap[cleanId]) {
        return normalizeRows(rows, idMap);
    }
    var next = _cloneRows(rows);
    if (getUsedTileIdMap(next)[cleanId]) {
        return normalizeRows(next, idMap);
    }

    // Buscar la última fila "tiles" con espacio (< 4)
    for (var i = next.length - 1; i >= 0; i--) {
        if (next[i] && next[i].type === "tiles" && next[i].items.length < MAX_TILES_PER_ROW) {
            next[i].items.push(cleanId);
            next[i].columns = next[i].items.length;
            return normalizeRows(next, idMap);
        }
    }

    // Si todas las filas están llenas (o solo existen sliders) y hay espacio para nueva fila
    if (next.length < MAX_ROWS) {
        // Insertar antes de los sliders finales para mantener ergonomía
        var insertAt = next.length;
        while (insertAt > 0 && next[insertAt - 1] && isSliderRowType(next[insertAt - 1].type)) {
            insertAt--;
        }
        next.splice(insertAt, 0, { type: "tiles", columns: 1, items: [cleanId] });
    }
    return normalizeRows(next, idMap);
}

function moveGridTile(rows, fromRow, fromIdx, toRow, toIdx, asNewRow, validIdMap) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    var next = _cloneRows(rows);
    if (fromRow < 0 || fromRow >= next.length) return normalizeRows(rows, idMap);
    var srcRow = next[fromRow];
    if (!srcRow || srcRow.type !== "tiles" || fromIdx < 0 || fromIdx >= srcRow.items.length) {
        return normalizeRows(rows, idMap);
    }

    var movingId = srcRow.items[fromIdx];

    if (asNewRow) {
        var willDropSrcRow = (srcRow.items.length === 1);
        var projectedLen = willDropSrcRow ? next.length : (next.length + 1);
        if (projectedLen > MAX_ROWS) return normalizeRows(rows, idMap);

        srcRow.items.splice(fromIdx, 1);
        var adjToRow = toRow;
        if (srcRow.items.length === 0) {
            next.splice(fromRow, 1);
            if (fromRow < adjToRow) adjToRow--;
        } else {
            srcRow.columns = srcRow.items.length;
        }
        var clampedRow = Math.max(0, Math.min(next.length, adjToRow));
        next.splice(clampedRow, 0, { type: "tiles", columns: 1, items: [movingId] });
        return normalizeRows(next, idMap);
    }

    if (toRow < 0 || toRow >= next.length) return normalizeRows(rows, idMap);
    var dstRow = next[toRow];
    if (!dstRow || dstRow.type !== "tiles") return normalizeRows(rows, idMap);

    if (fromRow === toRow) {
        var clampedIdx = Math.max(0, Math.min(srcRow.items.length - 1, toIdx));
        if (clampedIdx === fromIdx) return normalizeRows(rows, idMap);
        srcRow.items.splice(fromIdx, 1);
        srcRow.items.splice(clampedIdx, 0, movingId);
        srcRow.columns = srcRow.items.length;
        return normalizeRows(next, idMap);
    }

    if (dstRow.items.length >= MAX_TILES_PER_ROW) {
        return normalizeRows(rows, idMap);
    }

    srcRow.items.splice(fromIdx, 1);
    var insertPos = Math.max(0, Math.min(dstRow.items.length, toIdx));
    dstRow.items.splice(insertPos, 0, movingId);
    dstRow.columns = dstRow.items.length;

    if (srcRow.items.length === 0) {
        next.splice(fromRow, 1);
    } else {
        srcRow.columns = srcRow.items.length;
    }
    return normalizeRows(next, idMap);
}

function removeGridTile(rows, rowIdx, itemIdx, validIdMap) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    if (countActiveItems(rows) <= 1) return normalizeRows(rows, idMap);
    var next = _cloneRows(rows);
    if (rowIdx < 0 || rowIdx >= next.length) return normalizeRows(rows, idMap);
    var r = next[rowIdx];
    if (!r || r.type !== "tiles" || itemIdx < 0 || itemIdx >= r.items.length) {
        return normalizeRows(rows, idMap);
    }
    r.items.splice(itemIdx, 1);
    if (r.items.length === 0) {
        next.splice(rowIdx, 1);
    } else {
        r.columns = r.items.length;
    }
    return normalizeRows(next, idMap);
}

function addSliderRow(rows, sliderType, atIndex, validIdMap) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    if (!isSliderRowType(sliderType)) return normalizeRows(rows, idMap);
    var next = _cloneRows(rows);
    if (hasSliderRow(next, sliderType) || next.length >= MAX_ROWS) {
        return normalizeRows(next, idMap);
    }
    var idx = (typeof atIndex === "number" && !isNaN(atIndex))
        ? Math.max(0, Math.min(next.length, Math.round(atIndex)))
        : next.length;
    next.splice(idx, 0, { type: sliderType });
    return normalizeRows(next, idMap);
}

function removeSliderRow(rows, sliderType, validIdMap) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    if (!isSliderRowType(sliderType) || countActiveItems(rows) <= 1) {
        return normalizeRows(rows, idMap);
    }
    var next = _cloneRows(rows);
    for (var i = 0; i < next.length; i++) {
        if (next[i] && next[i].type === sliderType) {
            next.splice(i, 1);
            break;
        }
    }
    return normalizeRows(next, idMap);
}

function addVolumeRow(rows, atIndex, validIdMap) {
    return addSliderRow(rows, "volume", atIndex, validIdMap);
}

function removeVolumeRow(rows, validIdMap) {
    return removeSliderRow(rows, "volume", validIdMap);
}

function addBrightnessRow(rows, atIndex, validIdMap) {
    return addSliderRow(rows, "brightness", atIndex, validIdMap);
}

function removeBrightnessRow(rows, validIdMap) {
    return removeSliderRow(rows, "brightness", validIdMap);
}

function moveRow(rows, fromIdx, toIdx, validIdMap) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    var next = _cloneRows(rows);
    if (fromIdx < 0 || fromIdx >= next.length) return normalizeRows(next, idMap);
    var clampedTo = Math.max(0, Math.min(next.length - 1, toIdx));
    if (fromIdx === clampedTo) return normalizeRows(next, idMap);
    var moved = next.splice(fromIdx, 1)[0];
    next.splice(clampedTo, 0, moved);
    return normalizeRows(next, idMap);
}

function removeTileIdEverywhere(rows, tileId, validIdMap, skipMinGuard) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    if (!skipMinGuard && countActiveItems(rows) <= 1) {
        return normalizeRows(rows, idMap);
    }
    var next = _cloneRows(rows);
    for (var i = next.length - 1; i >= 0; i--) {
        var r = next[i];
        if (!r || r.type !== "tiles") continue;
        var items = asArray(r.items);
        for (var c = items.length - 1; c >= 0; c--) {
            if (items[c] === tileId) items.splice(c, 1);
        }
        r.items = items;
        if (r.items.length === 0) {
            next.splice(i, 1);
        } else {
            r.columns = r.items.length;
        }
    }
    return skipMinGuard ? next : normalizeRows(next, idMap);
}

function _parseBoolToken(token) {
    var low = (token || "").toString().trim().toLowerCase();
    if (low === "1" || low === "true" || low === "on" || low === "active" || low === "enabled" || low === "yes" || low === "si" || low === "sí") {
        return true;
    }
    if (low === "0" || low === "false" || low === "off" || low === "inactive" || low === "disabled" || low === "no") {
        return false;
    }
    return null;
}

function parseStatusOutput(evalMode, exitCode, stdoutText) {
    var mode = sanitizeEvalMode(evalMode);
    var raw = (stdoutText !== undefined && stdoutText !== null) ? String(stdoutText).trim() : "";
    var codeOk = (exitCode === 0);

    if (mode === "exit_code") {
        return {
            active: codeOk,
            text: "",
            subtitle: "",
            icon: "",
            valid: true,
            error: ""
        };
    }

    if (mode === "json" || (mode === "auto" && raw.charAt(0) === "{")) {
        try {
            var parsed = JSON.parse(raw);
            if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                var activeVal = codeOk;
                if (parsed.active !== undefined) {
                    activeVal = !!parsed.active;
                } else if (parsed.state !== undefined) {
                    var st = _parseBoolToken(parsed.state);
                    activeVal = (st !== null) ? st : codeOk;
                }
                return {
                    active: activeVal,
                    text: parsed.text ? String(parsed.text) : "",
                    subtitle: parsed.subtitle ? String(parsed.subtitle) : "",
                    icon: parsed.icon ? String(parsed.icon) : "",
                    valid: true,
                    error: ""
                };
            }
            if (mode === "json") {
                return { active: false, text: "", subtitle: "", icon: "", valid: false, error: "JSON must be an object" };
            }
        } catch (e) {
            if (mode === "json") {
                return { active: false, text: "", subtitle: "", icon: "", valid: false, error: String(e) };
            }
        }
    }

    if (raw === "") {
        return {
            active: (mode === "stdout_text") ? false : codeOk,
            text: "",
            subtitle: "",
            icon: "",
            valid: true,
            error: ""
        };
    }

    var lines = raw.split(/\r?\n/);
    var first = (lines[0] || "").trim();
    var second = lines.length > 1 ? (lines[1] || "").trim() : "";
    var boolToken = _parseBoolToken(first);

    if (boolToken !== null) {
        return {
            active: boolToken,
            text: "",
            subtitle: second.length <= 48 ? second : second.slice(0, 48),
            icon: "",
            valid: true,
            error: ""
        };
    }

    if (mode === "stdout_text") {
        return {
            active: codeOk && first !== "",
            text: "",
            subtitle: first.length <= 48 ? first : first.slice(0, 48),
            icon: "",
            valid: true,
            error: ""
        };
    }

    return {
        active: codeOk,
        text: "",
        subtitle: first.length <= 48 ? first : first.slice(0, 48),
        icon: "",
        valid: true,
        error: ""
    };
}
