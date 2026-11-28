.pragma library

// SidePanelQuickSettingsLogic.js — Lógica pura para la grilla automática de Ajustes Rápidos,
// invariante mínimo de 1 botón/acción y evaluación de scripts personalizados.

var MAX_ROWS = 5;
var MAX_TILES_PER_ROW = 4;
var TOTAL_GRID_COLS = 12;
var MIN_TILE_SPAN = 3;
var RESIZE_STOPS = [3, 4, 6, 8, 9, 12];
var ALLOWED_EVAL_MODES = ["auto", "exit_code", "stdout_text", "json"];
var SLIDER_ROW_TYPES = { "volume": true, "brightness": true };
var ALLOWED_ICON_EXT_RE = /\.(svg|png|webp|jpg|jpeg|ico|xpm)$/i;
var PATH_TRAVERSAL_RE = /(^|[\\/])\.\.($|[\\/])/;

function isSliderRowType(t) {
    return !!(t && SLIDER_ROW_TYPES[String(t)]);
}

function defaultSpansForCount(count) {
    if (count <= 0) return [];
    if (count === 1) return [12];
    if (count === 2) return [6, 6];
    if (count === 3) return [4, 4, 4];
    return [3, 3, 3, 3];
}

function normalizeRowSpans(itemCount, rawSpans, rawSpanScale) {
    var n = Math.max(0, Math.min(MAX_TILES_PER_ROW, parseInt(itemCount, 10) || 0));
    if (n === 0) return [];
    var src = asArray(rawSpans);
    if (src.length !== n) {
        return defaultSpansForCount(n);
    }

    var parsed = [];
    var legacySum = 0;
    var allLegacyInts = (parseInt(rawSpanScale, 10) !== TOTAL_GRID_COLS);
    for (var k = 0; k < n; k++) {
        var pv = parseInt(src[k], 10);
        parsed.push(pv);
        if (isNaN(pv) || pv < 1 || pv > MAX_TILES_PER_ROW) {
            allLegacyInts = false;
        } else {
            legacySum += pv;
        }
    }
    var scaleFactor = (allLegacyInts && legacySum <= MAX_TILES_PER_ROW) ? 3 : 1;

    var spans = [];
    var sum = 0;
    var maxAllowedSingle = TOTAL_GRID_COLS - MIN_TILE_SPAN * (n - 1);
    for (var i = 0; i < n; i++) {
        var v = parsed[i];
        v = isNaN(v) ? MIN_TILE_SPAN : (v * scaleFactor);
        if (v < MIN_TILE_SPAN) v = MIN_TILE_SPAN;
        if (v > maxAllowedSingle) v = maxAllowedSingle;
        spans.push(v);
        sum += v;
    }
    while (sum > TOTAL_GRID_COLS) {
        var reduced = false;
        for (var j = n - 1; j >= 0; j--) {
            if (spans[j] > MIN_TILE_SPAN) {
                spans[j] -= 1;
                sum -= 1;
                reduced = true;
                break;
            }
        }
        if (!reduced) break;
    }
    return spans;
}

function snapResizeSpan(rawUnits, currentSpan, minSpan, maxSpan) {
    var lo = Math.max(MIN_TILE_SPAN, parseInt(minSpan, 10) || MIN_TILE_SPAN);
    var hi = Math.min(TOTAL_GRID_COLS, parseInt(maxSpan, 10) || TOTAL_GRID_COLS);
    if (hi < lo) hi = lo;

    var stops = [];
    for (var i = 0; i < RESIZE_STOPS.length; i++) {
        var s = RESIZE_STOPS[i];
        if (s >= lo && s <= hi) stops.push(s);
    }
    if (stops.length === 0) stops.push(lo);
    if (stops[0] > lo) stops.unshift(lo);
    if (stops[stops.length - 1] < hi) stops.push(hi);

    var cur = Math.max(lo, Math.min(hi, parseInt(currentSpan, 10) || stops[0]));
    var idx = 0;
    var bestDist = 999;
    for (var k = 0; k < stops.length; k++) {
        var d = Math.abs(stops[k] - cur);
        if (d < bestDist) {
            bestDist = d;
            idx = k;
        }
    }

    var hysteresis = 0.14;
    while (idx + 1 < stops.length) {
        var upMid = (stops[idx] + stops[idx + 1]) * 0.5 + hysteresis;
        if (rawUnits >= upMid) idx += 1;
        else break;
    }
    while (idx - 1 >= 0) {
        var downMid = (stops[idx] + stops[idx - 1]) * 0.5 - hysteresis;
        if (rawUnits <= downMid) idx -= 1;
        else break;
    }
    return stops[idx];
}

function resolveIconUrl(iconStr, iconsPath, resolvePathFn) {
    var baseIcons = (iconsPath || "").toString();
    var fallback = baseIcons + "terminal.svg";
    var raw = (iconStr !== undefined && iconStr !== null) ? String(iconStr).trim() : "";
    if (raw === "") return fallback;
    if (PATH_TRAVERSAL_RE.test(raw)) {
        console.warn("[SidePanelQuickSettingsLogic] Rejected traversal icon path:", raw);
        return fallback;
    }
    // Rechazar esquemas remotos / arbitrarios (solo locales file://, qrc:// o rutas locales)
    if (/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(raw) && raw.indexOf("file://") !== 0 && raw.indexOf("qrc://") !== 0) {
        console.warn("[SidePanelQuickSettingsLogic] Rejected non-local icon URI:", raw);
        return fallback;
    }
    if (raw.indexOf("file://") === 0 || raw.indexOf("qrc://") === 0) {
        var cleanUri = raw.split(/[?#]/)[0];
        return ALLOWED_ICON_EXT_RE.test(cleanUri) ? raw : fallback;
    }
    if (raw.charAt(0) === "/" || raw.indexOf("~/") === 0 || raw.charAt(0) === "$") {
        var resolved = (typeof resolvePathFn === "function") ? resolvePathFn(raw) : raw;
        if (!resolved || PATH_TRAVERSAL_RE.test(resolved) || !ALLOWED_ICON_EXT_RE.test(resolved)) {
            return fallback;
        }
        return "file://" + resolved;
    }
    if (!ALLOWED_ICON_EXT_RE.test(raw)) return fallback;
    return baseIcons + raw;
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
        { type: "tiles", columns: 2, spanScale: TOTAL_GRID_COLS, items: ["wifi", "bluetooth"], spans: [6, 6] },
        { type: "tiles", columns: 2, spanScale: TOTAL_GRID_COLS, items: ["nightlight", "recording"], spans: [6, 6] },
        { type: "volume" }
    ];
}

function defaultRowsNoWireless() {
    return [
        { type: "tiles", columns: 2, spanScale: TOTAL_GRID_COLS, items: ["nightlight", "recording"], spans: [6, 6] },
        { type: "tiles", columns: 3, spanScale: TOTAL_GRID_COLS, items: ["tray", "dnd", "gamemode"], spans: [4, 4, 4] },
        { type: "volume" }
    ];
}

function isStandardDefaultRows(rowsInput) {
    var rows = asArray(rowsInput);
    if (rows.length !== 3) return false;
    var r0 = rows[0], r1 = rows[1], r2 = rows[2];
    if (!r0 || !r1 || !r2) return false;
    var i0 = asArray(r0.items);
    var i1 = asArray(r1.items);
    return (
        String(r0.type || "tiles") === "tiles" &&
        i0.length === 2 && String(i0[0]) === "wifi" && String(i0[1]) === "bluetooth" &&
        String(r1.type || "tiles") === "tiles" &&
        i1.length === 2 && String(i1[0]) === "nightlight" && String(i1[1]) === "recording" &&
        String(r2.type || "") === "volume"
    );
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
            var cloned = { type: "tiles", columns: items.length, items: items };
            if (r.spanScale !== undefined && r.spanScale !== null) {
                cloned.spanScale = r.spanScale;
            }
            if (r.spans !== undefined && r.spans !== null) {
                cloned.spans = asArray(r.spans);
            }
            out.push(cloned);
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
    if (!icon || PATH_TRAVERSAL_RE.test(icon) || (/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(icon) && icon.indexOf("file://") !== 0 && icon.indexOf("qrc://") !== 0)) {
        icon = "terminal.svg";
    }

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
            console.warn("[SidePanelQuickSettingsLogic] Invalid customQuickButtonsJson:", e);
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
            console.warn("[SidePanelQuickSettingsLogic] Invalid quickSettingsRowsJson:", e);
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
        var srcSpans = asArray(r.spans);
        var hasMatchingSpans = (srcSpans.length === srcItems.length);
        var items = [];
        var keptSpans = [];
        for (var c = 0; c < srcItems.length && items.length < MAX_TILES_PER_ROW; c++) {
            var rawId = (srcItems[c] !== null && srcItems[c] !== undefined)
                ? String(srcItems[c]).trim()
                : "";
            if (rawId !== "" && !isSliderRowType(rawId) && idMap[rawId] && !usedTiles[rawId]) {
                usedTiles[rawId] = true;
                items.push(rawId);
                if (hasMatchingSpans) {
                    keptSpans.push(srcSpans[c]);
                }
            }
        }
        if (items.length > 0) {
            var normSpans = (keptSpans.length === items.length)
                ? normalizeRowSpans(items.length, keptSpans, r.spanScale)
                : defaultSpansForCount(items.length);
            out.push({
                type: "tiles",
                columns: items.length,
                spanScale: TOTAL_GRID_COLS,
                items: items,
                spans: normSpans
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

function _insertIntoTileRow(row, slotIdx, cleanId, preferredSpan) {
    var curSpans = normalizeRowSpans(row.items.length, row.spans, row.spanScale);
    var idx = Math.max(0, Math.min(row.items.length, slotIdx));
    var used = 0;
    for (var s = 0; s < curSpans.length; s++) used += curSpans[s];
    var free = Math.max(0, TOTAL_GRID_COLS - used);
    var pref = (preferredSpan && preferredSpan >= MIN_TILE_SPAN) ? Math.round(preferredSpan) : 0;

    // Transiciones naturales en proporción exacta cuando el usuario agrega desde el pool
    if (row.items.length === 1 && curSpans[0] === 12 && (!pref || pref >= 6)) {
        curSpans = [6];
        free = 6;
        pref = 6;
    } else if (row.items.length === 2 && curSpans[0] === 6 && curSpans[1] === 6 && (!pref || pref <= 4)) {
        row.items.splice(idx, 0, cleanId);
        row.spans = [4, 4, 4];
        row.spanScale = TOTAL_GRID_COLS;
        row.columns = row.items.length;
        return;
    }

    var newSpan = MIN_TILE_SPAN;
    if (free >= MIN_TILE_SPAN) {
        if (pref >= MIN_TILE_SPAN) {
            newSpan = Math.min(free, pref);
        } else if (row.items.length === 0) {
            newSpan = TOTAL_GRID_COLS;
        } else if (row.items.length === 1 && curSpans[0] === 6) {
            newSpan = 6;
        } else if (row.items.length === 2 && curSpans[0] === 4 && curSpans[1] === 4) {
            newSpan = 4;
        } else {
            newSpan = MIN_TILE_SPAN;
        }
    } else {
        newSpan = MIN_TILE_SPAN;
        var need = MIN_TILE_SPAN - free;
        // Ceder columnas (1 a 1 del hermano más ancho > MIN_TILE_SPAN) hasta liberar MIN_TILE_SPAN
        while (need > 0) {
            var bestIdx = -1;
            var bestSpan = MIN_TILE_SPAN;
            for (var k = 0; k < curSpans.length; k++) {
                if (curSpans[k] > bestSpan || (curSpans[k] === bestSpan && curSpans[k] > MIN_TILE_SPAN && k >= idx)) {
                    bestSpan = curSpans[k];
                    bestIdx = k;
                }
            }
            if (bestIdx < 0) break;
            curSpans[bestIdx] -= 1;
            need -= 1;
        }
    }
    row.items.splice(idx, 0, cleanId);
    curSpans.splice(idx, 0, newSpan);
    row.spans = curSpans;
    row.spanScale = TOTAL_GRID_COLS;
    row.columns = row.items.length;
}

function computeResizedRowSpans(items, rawSpans, tileIdx, desiredSpan, rawSpanScale) {
    var n = asArray(items).length;
    if (n <= 0 || tileIdx < 0 || tileIdx >= n) return [];
    var spans = normalizeRowSpans(n, rawSpans, rawSpanScale);
    var oldSpan = spans[tileIdx];
    var maxPossible = TOTAL_GRID_COLS - MIN_TILE_SPAN * (n - 1);
    var target = Math.max(MIN_TILE_SPAN, Math.min(maxPossible, Math.round(desiredSpan)));
    if (target === oldSpan) return spans;

    if (target < oldSpan) {
        spans[tileIdx] = target;
        return spans;
    }

    var need = target - oldSpan;
    var sum = 0;
    for (var i = 0; i < n; i++) sum += spans[i];
    var free = Math.max(0, TOTAL_GRID_COLS - sum);
    var takeFree = Math.min(need, free);
    spans[tileIdx] += takeFree;
    need -= takeFree;

    // Al expandir sin espacio libre, comprimir vecinos > MIN_TILE_SPAN equilibradamente
    while (need > 0) {
        var borrowed = false;
        for (var r = tileIdx + 1; r < n && need > 0; r++) {
            if (spans[r] > MIN_TILE_SPAN) {
                spans[r] -= 1;
                spans[tileIdx] += 1;
                need -= 1;
                borrowed = true;
            }
        }
        if (need > 0) {
            for (var l = tileIdx - 1; l >= 0 && need > 0; l--) {
                if (spans[l] > MIN_TILE_SPAN) {
                    spans[l] -= 1;
                    spans[tileIdx] += 1;
                    need -= 1;
                    borrowed = true;
                }
            }
        }
        if (!borrowed) break;
    }
    return spans;
}

function setRowSpans(rows, rowIdx, nextSpans, validIdMap) {
    var idMap = validIdMap || buildValidTileIdMap([]);
    var next = _cloneRows(rows);
    if (rowIdx < 0 || rowIdx >= next.length) return normalizeRows(next, idMap);
    var r = next[rowIdx];
    if (!r || r.type !== "tiles") return normalizeRows(next, idMap);
    r.spans = normalizeRowSpans(r.items.length, nextSpans, TOTAL_GRID_COLS);
    r.spanScale = TOTAL_GRID_COLS;
    return normalizeRows(next, idMap);
}

function insertTileAt(rows, targetRowIdx, targetSlotIdx, tileId, validIdMap, preferredSpan) {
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
    _insertIntoTileRow(row, targetSlotIdx, cleanId, preferredSpan);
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
    next.splice(idx, 0, { type: "tiles", columns: 1, spanScale: TOTAL_GRID_COLS, items: [cleanId], spans: [TOTAL_GRID_COLS] });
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

    for (var i = next.length - 1; i >= 0; i--) {
        if (next[i] && next[i].type === "tiles" && next[i].items.length < MAX_TILES_PER_ROW) {
            _insertIntoTileRow(next[i], next[i].items.length, cleanId, 0);
            return normalizeRows(next, idMap);
        }
    }

    if (next.length < MAX_ROWS) {
        var insertAt = next.length;
        while (insertAt > 0 && next[insertAt - 1] && isSliderRowType(next[insertAt - 1].type)) {
            insertAt--;
        }
        next.splice(insertAt, 0, { type: "tiles", columns: 1, spanScale: TOTAL_GRID_COLS, items: [cleanId], spans: [TOTAL_GRID_COLS] });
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

    var srcSpans = normalizeRowSpans(srcRow.items.length, srcRow.spans, srcRow.spanScale);
    var movingId = srcRow.items[fromIdx];
    var movingSpan = srcSpans[fromIdx] || MIN_TILE_SPAN;

    if (asNewRow) {
        var willDropSrcRow = (srcRow.items.length === 1);
        var projectedLen = willDropSrcRow ? next.length : (next.length + 1);
        if (projectedLen > MAX_ROWS) return normalizeRows(rows, idMap);

        srcRow.items.splice(fromIdx, 1);
        srcSpans.splice(fromIdx, 1);
        srcRow.spans = srcSpans;
        srcRow.spanScale = TOTAL_GRID_COLS;
        var adjToRow = toRow;
        if (srcRow.items.length === 0) {
            next.splice(fromRow, 1);
            if (fromRow < adjToRow) adjToRow--;
        } else {
            srcRow.columns = srcRow.items.length;
        }
        var clampedRow = Math.max(0, Math.min(next.length, adjToRow));
        next.splice(clampedRow, 0, { type: "tiles", columns: 1, spanScale: TOTAL_GRID_COLS, items: [movingId], spans: [movingSpan] });
        return normalizeRows(next, idMap);
    }

    if (toRow < 0 || toRow >= next.length) return normalizeRows(rows, idMap);
    var dstRow = next[toRow];
    if (!dstRow || dstRow.type !== "tiles") return normalizeRows(rows, idMap);

    if (fromRow === toRow) {
        var clampedIdx = Math.max(0, Math.min(srcRow.items.length - 1, toIdx));
        if (clampedIdx === fromIdx) return normalizeRows(rows, idMap);
        srcRow.items.splice(fromIdx, 1);
        srcSpans.splice(fromIdx, 1);
        srcRow.items.splice(clampedIdx, 0, movingId);
        srcSpans.splice(clampedIdx, 0, movingSpan);
        srcRow.spans = srcSpans;
        srcRow.spanScale = TOTAL_GRID_COLS;
        srcRow.columns = srcRow.items.length;
        return normalizeRows(next, idMap);
    }

    if (dstRow.items.length >= MAX_TILES_PER_ROW) {
        return normalizeRows(rows, idMap);
    }

    srcRow.items.splice(fromIdx, 1);
    srcSpans.splice(fromIdx, 1);
    srcRow.spans = srcSpans;
    srcRow.spanScale = TOTAL_GRID_COLS;
    var insertPos = Math.max(0, Math.min(dstRow.items.length, toIdx));
    _insertIntoTileRow(dstRow, insertPos, movingId, movingSpan);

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
    var spans = normalizeRowSpans(r.items.length, r.spans, r.spanScale);
    r.items.splice(itemIdx, 1);
    spans.splice(itemIdx, 1);
    r.spans = spans;
    r.spanScale = TOTAL_GRID_COLS;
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
        var spans = normalizeRowSpans(items.length, r.spans, r.spanScale);
        for (var c = items.length - 1; c >= 0; c--) {
            if (items[c] === tileId) {
                items.splice(c, 1);
                spans.splice(c, 1);
            }
        }
        r.items = items;
        r.spans = spans;
        r.spanScale = TOTAL_GRID_COLS;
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
            console.warn("[SidePanelQuickSettingsLogic] Auto JSON parse fallback for status output:", e);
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
