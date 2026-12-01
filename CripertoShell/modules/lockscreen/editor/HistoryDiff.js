.pragma library

/**
 * HistoryDiff.js
 * Motor puro de diferencias y parches (Undo/Redo basado en deltas de objetos y orden)
 * evitando clonar snapshots JSON completos en cada operación del historial.
 */

function _clone(val) {
    if (val === null || val === undefined || typeof val !== "object") return val;
    if (Array.isArray(val)) {
        var arr = new Array(val.length);
        for (var i = 0; i < val.length; i++) arr[i] = _clone(val[i]);
        return arr;
    }
    var out = {};
    var keys = Object.keys(val);
    for (var j = 0; j < keys.length; j++) {
        var k = keys[j];
        out[k] = _clone(val[k]);
    }
    return out;
}

function _deepEqual(a, b) {
    if (a === b) return true;
    if (a === null || b === null || a === undefined || b === undefined) return a === b;
    if (typeof a !== typeof b) return false;
    if (typeof a !== "object") {
        return (typeof a === "number" && isNaN(a) && typeof b === "number" && isNaN(b));
    }
    var isArrA = Array.isArray(a);
    var isArrB = Array.isArray(b);
    if (isArrA !== isArrB) return false;
    if (isArrA) {
        if (a.length !== b.length) return false;
        for (var i = 0; i < a.length; i++) {
            if (!_deepEqual(a[i], b[i])) return false;
        }
        return true;
    }
    var ka = Object.keys(a);
    var kb = Object.keys(b);
    if (ka.length !== kb.length) return false;
    for (var j = 0; j < ka.length; j++) {
        var k = ka[j];
        if (!Object.prototype.hasOwnProperty.call(b, k)) return false;
        if (!_deepEqual(a[k], b[k])) return false;
    }
    return true;
}

function computeDiff(beforeArr, afterArr) {
    var bList = Array.isArray(beforeArr) ? beforeArr : [];
    var aList = Array.isArray(afterArr) ? afterArr : [];

    var bMap = {};
    var bOrder = [];
    for (var i = 0; i < bList.length; i++) {
        var bo = bList[i];
        if (bo && bo.id) {
            bMap[bo.id] = bo;
            bOrder.push(bo.id);
        }
    }

    var aMap = {};
    var aOrder = [];
    for (var j = 0; j < aList.length; j++) {
        var ao = aList[j];
        if (ao && ao.id) {
            aMap[ao.id] = ao;
            aOrder.push(ao.id);
        }
    }

    var removed = [];
    var added = [];
    var modified = [];

    for (var bi = 0; bi < bList.length; bi++) {
        var objB = bList[bi];
        if (!objB || !objB.id) continue;
        if (!Object.prototype.hasOwnProperty.call(aMap, objB.id)) {
            removed.push({ id: objB.id, obj: _clone(objB) });
        }
    }

    for (var ai = 0; ai < aList.length; ai++) {
        var objA = aList[ai];
        if (!objA || !objA.id) continue;
        var prevObj = Object.prototype.hasOwnProperty.call(bMap, objA.id) ? bMap[objA.id] : null;
        if (!prevObj) {
            added.push({ id: objA.id, obj: _clone(objA) });
            continue;
        }
        var bf = {};
        var af = {};
        var hasDelta = false;
        var seen = {};
        var keysA = Object.keys(objA);
        for (var ka = 0; ka < keysA.length; ka++) {
            var k = keysA[ka];
            seen[k] = true;
            if (!Object.prototype.hasOwnProperty.call(prevObj, k)) {
                bf[k] = undefined;
                af[k] = _clone(objA[k]);
                hasDelta = true;
            } else if (!_deepEqual(prevObj[k], objA[k])) {
                bf[k] = _clone(prevObj[k]);
                af[k] = _clone(objA[k]);
                hasDelta = true;
            }
        }
        var keysB = Object.keys(prevObj);
        for (var kb = 0; kb < keysB.length; kb++) {
            var k2 = keysB[kb];
            if (!seen[k2]) {
                bf[k2] = _clone(prevObj[k2]);
                af[k2] = undefined;
                hasDelta = true;
            }
        }
        if (hasDelta) {
            modified.push({ id: objA.id, beforeFields: bf, afterFields: af });
        }
    }

    var orderChanged = !_deepEqual(bOrder, aOrder);
    var isEmpty = removed.length === 0 && added.length === 0 && modified.length === 0 && !orderChanged;

    return {
        isEmpty: isEmpty,
        removed: removed,
        added: added,
        modified: modified,
        orderBefore: orderChanged ? bOrder : null,
        orderAfter: orderChanged ? aOrder : null
    };
}

function applyDiff(curArr, diff, forward) {
    if (!diff || diff.isEmpty) return Array.isArray(curArr) ? _clone(curArr) : [];
    var list = Array.isArray(curArr) ? curArr : [];
    var map = {};
    var defaultOrder = [];
    for (var i = 0; i < list.length; i++) {
        var o = list[i];
        if (o && o.id) {
            map[o.id] = _clone(o);
            defaultOrder.push(o.id);
        }
    }

    var toRemove = forward ? diff.removed : diff.added;
    for (var r = 0; r < toRemove.length; r++) {
        delete map[toRemove[r].id];
    }

    var toAdd = forward ? diff.added : diff.removed;
    for (var a = 0; a < toAdd.length; a++) {
        var entry = toAdd[a];
        map[entry.id] = _clone(entry.obj);
    }

    var mods = diff.modified || [];
    for (var m = 0; m < mods.length; m++) {
        var md = mods[m];
        var target = map[md.id];
        if (!target) continue;
        var fields = forward ? md.afterFields : md.beforeFields;
        var fKeys = Object.keys(fields);
        for (var fk = 0; fk < fKeys.length; fk++) {
            var key = fKeys[fk];
            if (fields[key] === undefined) {
                delete target[key];
            } else {
                target[key] = _clone(fields[key]);
            }
        }
    }

    var targetOrder = (forward ? diff.orderAfter : diff.orderBefore);
    var out = [];
    if (Array.isArray(targetOrder)) {
        for (var oi = 0; oi < targetOrder.length; oi++) {
            var oid = targetOrder[oi];
            if (map[oid]) {
                out.push(map[oid]);
                delete map[oid];
            }
        }
        var leftovers = Object.keys(map);
        for (var li = 0; li < leftovers.length; li++) {
            out.push(map[leftovers[li]]);
        }
        return out;
    }

    for (var di = 0; di < defaultOrder.length; di++) {
        var did = defaultOrder[di];
        if (map[did]) {
            out.push(map[did]);
            delete map[did];
        }
    }
    for (var ai2 = 0; ai2 < toAdd.length; ai2++) {
        var aid = toAdd[ai2].id;
        if (map[aid]) {
            out.push(map[aid]);
            delete map[aid];
        }
    }
    return out;
}
