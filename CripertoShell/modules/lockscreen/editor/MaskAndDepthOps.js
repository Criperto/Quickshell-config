.pragma library

function getAvailableMaskTargets(objects, maskObjId, isAncestorGroupFn) {
    var res = []
    for (var i = 0; i < objects.length; i++) {
        var o = objects[i]
        if (o.id !== maskObjId && !o.isMask) {
            if (o.type === "group" && isAncestorGroupFn(o.id, maskObjId)) {
                continue
            }
            res.push(o)
        }
    }
    return res
}

function getAvailableMasks(objects) {
    var masks = []
    for (var i = 0; i < objects.length; i++) {
        if (objects[i].isMask) masks.push(objects[i])
    }
    return masks
}

function computeObjectMask(objects, objId, enabled, isAncestorGroupFn, getObjectByIdFn) {
    var newArr = objects.slice()
    var idx = -1
    for (var i = 0; i < newArr.length; i++) {
        if (newArr[i].id === objId) { idx = i; break }
    }
    if (idx === -1) return null

    var obj = Object.assign({}, newArr[idx])
    obj.isMask = enabled
    if (enabled) {
        var currentTargets = obj.maskTargetIds ? obj.maskTargetIds.slice() : (obj.maskTargetId ? [obj.maskTargetId] : [])
        if (currentTargets.length === 0) {
            var candidates = []
            for (var j = 0; j < newArr.length; j++) {
                if (j !== idx && !newArr[j].isMask) {
                    if (newArr[j].type === "group" && isAncestorGroupFn(newArr[j].id, objId)) {
                        continue
                    }
                    candidates.push({
                        id: newArr[j].id,
                        index: j,
                        z: (newArr[j].zIndex !== undefined && newArr[j].zIndex !== null) ? newArr[j].zIndex : (j + 1)
                    })
                }
            }
            var objEffectiveZ = (obj.zIndex !== undefined && obj.zIndex !== null) ? obj.zIndex : (idx + 1)
            var belowCandidates = candidates.filter(function(c) {
                return c.z < objEffectiveZ || (c.z === objEffectiveZ && c.index < idx)
            })
            var selectedTargetId = null
            if (belowCandidates.length > 0) {
                belowCandidates.sort(function(a, b) {
                    if (b.z !== a.z) return b.z - a.z
                    return b.index - a.index
                })
                selectedTargetId = belowCandidates[0].id
            } else if (candidates.length > 0) {
                candidates.sort(function(a, b) {
                    if (a.z !== b.z) return a.z - b.z
                    return a.index - b.index
                })
                selectedTargetId = candidates[0].id
            }
            if (selectedTargetId) {
                currentTargets = [selectedTargetId]
            }
        }
        obj.maskTargetIds = currentTargets
        obj.maskTargetId = currentTargets.length > 0 ? currentTargets[0] : null
        obj.maskMode = obj.maskMode || "cutout"

        var maxTargetZ = 0
        for (var t = 0; t < currentTargets.length; t++) {
            var target = getObjectByIdFn(currentTargets[t])
            if (target) {
                var tZ = target.zIndex ?? 1
                if (tZ > maxTargetZ) maxTargetZ = tZ
            }
        }
        var oZ = obj.zIndex ?? (idx + 1)
        if (maxTargetZ > 0 && oZ <= maxTargetZ) {
            obj.zIndex = maxTargetZ + 1
        }
    } else {
        obj.maskTargetIds = []
        obj.maskTargetId = null
    }
    newArr[idx] = obj
    return newArr
}

function computeClippingMask(objects, selectedObjectIds, primaryId, getObjectByIdFn) {
    if (!primaryId) return null
    var selIds = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds.slice() : [primaryId]
    var newArr = objects.slice()

    if (selIds.length >= 2) {
        var selObjs = []
        for (var i = 0; i < selIds.length; i++) {
            var o = getObjectByIdFn(selIds[i])
            if (o && o.type !== "group") selObjs.push(o)
        }
        if (selObjs.length < 2) return null

        selObjs.sort(function(a, b) {
            var za = (a.zIndex !== undefined && a.zIndex !== null) ? a.zIndex : 0
            var zb = (b.zIndex !== undefined && b.zIndex !== null) ? b.zIndex : 0
            return zb - za
        })

        var maskObj = selObjs[0]
        var targetIds = []
        for (var j = 1; j < selObjs.length; j++) {
            targetIds.push(selObjs[j].id)
        }

        var maskIdx = -1
        for (var m = 0; m < newArr.length; m++) {
            if (newArr[m].id === maskObj.id) { maskIdx = m; break }
        }
        if (maskIdx === -1) return null

        var updatedMask = Object.assign({}, newArr[maskIdx])
        updatedMask.isMask = true
        updatedMask.maskMode = updatedMask.maskMode || "cutout"
        updatedMask.maskTargetIds = targetIds
        updatedMask.maskTargetId = targetIds[0]
        newArr[maskIdx] = updatedMask
        return newArr
    }

    var idx = -1
    for (var k = 0; k < newArr.length; k++) {
        if (newArr[k].id === primaryId) { idx = k; break }
    }
    if (idx === -1) return null
    var curObj = newArr[idx]
    if (curObj.type === "group") return null

    var candidates = []
    for (var c = 0; c < newArr.length; c++) {
        var cand = newArr[c]
        if (cand.id !== primaryId && !cand.isMask && cand.type !== "group") {
            if (curObj.groupId) {
                if (cand.groupId === curObj.groupId) {
                    candidates.push({ id: cand.id, index: c, z: cand.zIndex ?? (c + 1), inSameGroup: true })
                }
            } else if (!cand.groupId) {
                candidates.push({ id: cand.id, index: c, z: cand.zIndex ?? (c + 1), inSameGroup: false })
            }
        }
    }

    var objEffectiveZ = curObj.zIndex ?? (idx + 1)
    var belowCandidates = candidates.filter(function(cand) {
        return cand.z < objEffectiveZ || (cand.z === objEffectiveZ && cand.index < idx)
    })

    var targetId = null
    if (belowCandidates.length > 0) {
        belowCandidates.sort(function(a, b) {
            if (a.inSameGroup !== b.inSameGroup) return a.inSameGroup ? -1 : 1
            if (b.z !== a.z) return b.z - a.z
            return b.index - a.index
        })
        targetId = belowCandidates[0].id
    } else if (candidates.length > 0) {
        candidates.sort(function(a, b) {
            if (a.inSameGroup !== b.inSameGroup) return a.inSameGroup ? -1 : 1
            return b.z - a.z
        })
        targetId = candidates[0].id
    }

    var updatedObj = Object.assign({}, curObj)
    updatedObj.isMask = true
    updatedObj.maskMode = updatedObj.maskMode || "cutout"
    updatedObj.maskTargetIds = targetId ? [targetId] : []
    updatedObj.maskTargetId = targetId || null
    newArr[idx] = updatedObj
    return newArr
}

function computeReleaseClippingMask(objects, id) {
    if (!id) return null
    var newArr = objects.slice()
    var idx = -1
    for (var i = 0; i < newArr.length; i++) {
        if (newArr[i].id === id) { idx = i; break }
    }
    if (idx === -1) return null

    var obj = Object.assign({}, newArr[idx])
    obj.isMask = false
    obj.maskMode = "cutout"
    obj.maskTargetIds = []
    obj.maskTargetId = null
    newArr[idx] = obj
    return newArr
}

function computeMaskMode(objects, id, mode) {
    if (!id || (mode !== "clipping" && mode !== "cutout")) return null
    var newArr = objects.slice()
    var idx = -1
    for (var i = 0; i < newArr.length; i++) {
        if (newArr[i].id === id) { idx = i; break }
    }
    if (idx === -1) return null

    var obj = Object.assign({}, newArr[idx])
    obj.maskMode = mode
    newArr[idx] = obj
    return newArr
}

function computeSetMaskTarget(objects, objId, targetId, getObjectByIdFn) {
    var newArr = objects.slice()
    var idx = -1
    for (var i = 0; i < newArr.length; i++) {
        if (newArr[i].id === objId) { idx = i; break }
    }
    if (idx === -1) return null

    var obj = Object.assign({}, newArr[idx])
    obj.maskTargetIds = targetId ? [targetId] : []
    obj.maskTargetId = targetId || null
    if (targetId) {
        var target = getObjectByIdFn(targetId)
        if (target) {
            var tZ = target.zIndex ?? 1
            var oZ = obj.zIndex ?? (idx + 1)
            if (oZ <= tZ) obj.zIndex = tZ + 1
        }
    }
    newArr[idx] = obj
    return newArr
}

function computeAddMaskTarget(objects, maskId, targetId, getObjectByIdFn) {
    var newArr = objects.slice()
    var idx = -1
    for (var i = 0; i < newArr.length; i++) {
        if (newArr[i].id === maskId) { idx = i; break }
    }
    if (idx === -1) return null

    var obj = Object.assign({}, newArr[idx])
    var targets = obj.maskTargetIds ? obj.maskTargetIds.slice() : (obj.maskTargetId ? [obj.maskTargetId] : [])
    if (targets.indexOf(targetId) === -1) {
        targets.push(targetId)
        obj.maskTargetIds = targets
        obj.maskTargetId = targets[0]
        var target = getObjectByIdFn(targetId)
        if (target) {
            var tZ = target.zIndex ?? 1
            var oZ = obj.zIndex ?? (idx + 1)
            if (oZ <= tZ) obj.zIndex = tZ + 1
        }
    }
    newArr[idx] = obj
    return newArr
}

function computeRemoveMaskTarget(objects, maskId, targetId) {
    var newArr = objects.slice()
    var idx = -1
    for (var i = 0; i < newArr.length; i++) {
        if (newArr[i].id === maskId) { idx = i; break }
    }
    if (idx === -1) return null

    var obj = Object.assign({}, newArr[idx])
    var targets = obj.maskTargetIds ? obj.maskTargetIds.filter(function(tid) { return tid !== targetId }) : []
    obj.maskTargetIds = targets
    obj.maskTargetId = targets.length > 0 ? targets[0] : null
    newArr[idx] = obj
    return newArr
}

function computeDepthCutoutProp(objects, objId, propKey, val) {
    var newArr = objects.slice()
    var isGrp = false
    for (var i = 0; i < newArr.length; i++) {
        if (newArr[i].id === objId) {
            var o = Object.assign({}, newArr[i])
            o[propKey] = val
            newArr[i] = o
            isGrp = (o.type === "group")
            break
        }
    }
    if (isGrp) {
        for (var j = 0; j < newArr.length; j++) {
            if (newArr[j].groupId === objId) {
                var child = Object.assign({}, newArr[j])
                child[propKey] = val
                newArr[j] = child
            }
        }
    }
    return newArr
}

function isWallpaperMaskTarget(objects, myId, getObjectByIdFn) {
    if (!myId || !objects) return false
    var cur = getObjectByIdFn(myId)
    if (!cur || cur.type === "wallpaper_mask") return false

    var ancestorIds = {}
    var curGid = cur.groupId
    var guard = 0
    while (curGid && guard++ < 64) {
        ancestorIds[curGid] = true
        var g = getObjectByIdFn(curGid)
        curGid = g ? g.groupId : null
    }
    for (var i = 0; i < objects.length; i++) {
        var o = objects[i]
        if (o.type === "wallpaper_mask" && o.visible !== false) {
            var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
            if (targets.indexOf(myId) !== -1) return true
            for (var t = 0; t < targets.length; t++) {
                if (ancestorIds[targets[t]]) return true
            }
        }
    }
    return false
}

function getWallpaperMaskForObject(objects, objId, activeScreenName, getObjectByIdFn) {
    if (!objId || !objects) return null
    var cur = getObjectByIdFn(objId)
    if (!cur) return null

    var ancestorIds = {}
    var curGid = cur.groupId
    var guard = 0
    while (curGid && guard++ < 64) {
        ancestorIds[curGid] = true
        var g = getObjectByIdFn(curGid)
        curGid = g ? g.groupId : null
    }
    var targetScreen = cur.targetScreen || activeScreenName || ""
    var candidateFallback = null

    for (var i = 0; i < objects.length; i++) {
        var o = objects[i]
        if (o.type === "wallpaper_mask" && o.visible !== false) {
            var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
            var matched = (targets.indexOf(objId) !== -1)
            if (!matched) {
                for (var t = 0; t < targets.length; t++) {
                    if (ancestorIds[targets[t]]) {
                        matched = true
                        break
                    }
                }
            }
            if (matched) {
                if (targetScreen && o.targetScreen === targetScreen) return o
                if (!candidateFallback) candidateFallback = o
            }
        }
    }
    return candidateFallback
}
