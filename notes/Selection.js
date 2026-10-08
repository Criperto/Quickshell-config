.pragma library

// Selection.js — Helpers puros para selección múltiple de bloques (Notion-style)

function count(selectedBids) {
    if (!selectedBids || typeof selectedBids !== "object") return 0;
    var n = 0;
    for (var k in selectedBids) {
        if (selectedBids[k] === true) n++;
    }
    return n;
}

function toMap(bids) {
    var m = {};
    if (Array.isArray(bids)) {
        for (var i = 0; i < bids.length; i++) {
            var b = bids[i];
            if (b !== undefined && b !== null && b !== -1) {
                m[b] = true;
            }
        }
    }
    return m;
}

function rangeBids(blocks, fromBid, toBid) {
    if (!Array.isArray(blocks) || blocks.length === 0) return [];
    var idx1 = -1;
    var idx2 = -1;
    for (var i = 0; i < blocks.length; i++) {
        var b = blocks[i];
        var bid = (b && typeof b === "object") ? b.bid : b;
        if (bid === fromBid) idx1 = i;
        if (bid === toBid) idx2 = i;
    }
    if (idx1 === -1 && idx2 === -1) return [];
    if (idx1 === -1) return [toBid];
    if (idx2 === -1) return [fromBid];
    var start = Math.min(idx1, idx2);
    var end = Math.max(idx1, idx2);
    var res = [];
    for (var k = start; k <= end; k++) {
        var item = blocks[k];
        res.push((item && typeof item === "object") ? item.bid : item);
    }
    return res;
}

function selectedMarkdown(blocks, selectedBids) {
    if (!Array.isArray(blocks) || !selectedBids) return "";
    var selected = [];
    for (var i = 0; i < blocks.length; i++) {
        var b = blocks[i];
        if (b && selectedBids[b.bid] === true) {
            selected.push(b);
        }
    }
    if (selected.length === 0) return "";
    var out = "";
    for (var j = 0; j < selected.length; j++) {
        var item = selected[j];
        out += (item.raw || "");
        if (j < selected.length - 1) {
            out += (item.sep !== undefined ? item.sep : "\n\n");
        }
    }
    return out;
}

function removeSelected(blocks, selectedBids, createFallbackBlock) {
    if (!Array.isArray(blocks)) return { blocks: [], focusIndex: -1 };
    var remaining = [];
    var firstRemovedIdx = -1;
    for (var i = 0; i < blocks.length; i++) {
        var b = blocks[i];
        if (b && selectedBids && selectedBids[b.bid] === true) {
            if (firstRemovedIdx === -1) firstRemovedIdx = i;
        } else {
            remaining.push(b);
        }
    }
    if (remaining.length === 0) {
        var fallback = (typeof createFallbackBlock === "function")
            ? createFallbackBlock()
            : { bid: 1, type: "paragraph", raw: "", sep: "\n\n" };
        remaining.push(fallback);
        return { blocks: remaining, focusIndex: 0 };
    }
    var focusIdx = (firstRemovedIdx !== -1) ? Math.min(firstRemovedIdx, remaining.length - 1) : 0;
    return { blocks: remaining, focusIndex: focusIdx };
}
