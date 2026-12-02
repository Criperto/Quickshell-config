.pragma library

function buildClipboardPayload(objects, selectedObjectId, selectedObjectIds, isAncestorGroupFn) {
    var targets = (selectedObjectIds && selectedObjectIds.length > 0)
        ? selectedObjectIds.slice()
        : (selectedObjectId ? [selectedObjectId] : [])
    if (targets.length === 0) return []

    var toCopy = []
    for (var i = 0; i < objects.length; i++) {
        var o = objects[i]
        if (targets.indexOf(o.id) !== -1) {
            toCopy.push(JSON.parse(JSON.stringify(o)))
            if (o.type === "group") {
                for (var j = 0; j < objects.length; j++) {
                    if (isAncestorGroupFn(o.id, objects[j].id) && targets.indexOf(objects[j].id) === -1) {
                        toCopy.push(JSON.parse(JSON.stringify(objects[j])))
                    }
                }
            }
        }
    }
    return toCopy
}

function computePastePlan(clipboardObjects, objects, canAddObjectTypeFn, isArrayLikeFn) {
    if (!clipboardObjects || clipboardObjects.length === 0) {
        return { addedCount: 0 }
    }

    var idMap = {}
    var now = Date.now()
    for (var i = 0; i < clipboardObjects.length; i++) {
        var oldItem = clipboardObjects[i]
        idMap[oldItem.id] = oldItem.type + "_" + now + "_" + i
    }

    var newObjects = objects.slice()
    var newSelectedIds = []
    var primarySelectedId = ""
    var addedCount = 0

    for (var k = 0; k < clipboardObjects.length; k++) {
        var item = JSON.parse(JSON.stringify(clipboardObjects[k]))
        if (!canAddObjectTypeFn(item.type)) continue
        item.id = idMap[item.id]
        item.name = (item.name || item.type) + " (Copia)"
        item.zIndex = newObjects.length + 1

        if (item.groupId && idMap[item.groupId]) {
            item.groupId = idMap[item.groupId]
        } else if (item.groupId) {
            item.groupOffsetX = (item.groupOffsetX ?? 0) + 30
            item.groupOffsetY = (item.groupOffsetY ?? 0) + 30
            for (var gIdx = 0; gIdx < newObjects.length; gIdx++) {
                if (newObjects[gIdx].id === item.groupId) {
                    newObjects[gIdx] = Object.assign({}, newObjects[gIdx])
                    var cIds = newObjects[gIdx].childrenIds ? newObjects[gIdx].childrenIds.slice() : []
                    cIds.push(item.id)
                    newObjects[gIdx].childrenIds = cIds
                    break
                }
            }
        } else {
            item.posX_ratio = Math.min(0.95, (item.posX_ratio ?? 0.5) + 0.03)
            item.posY_ratio = Math.min(0.95, (item.posY_ratio ?? 0.5) + 0.03)
            if (item.positionMode === "anchor") {
                item.anchorOffsetX = Number(((item.anchorOffsetX ?? 0) + 24).toFixed(1))
                item.anchorOffsetY = Number(((item.anchorOffsetY ?? 0) + 24).toFixed(1))
            }
        }

        if (item.type === "group" && item.childrenIds) {
            item.childrenIds = item.childrenIds.map(function(cid) {
                return idMap[cid] || cid
            })
        }

        if (item.isMask) {
            if (item.maskTargetIds && isArrayLikeFn(item.maskTargetIds)) {
                item.maskTargetIds = item.maskTargetIds.map(function(tid) {
                    return idMap[tid] ? idMap[tid] : tid
                })
                item.maskTargetId = item.maskTargetIds.length > 0 ? item.maskTargetIds[0] : null
            } else if (item.maskTargetId && idMap[item.maskTargetId]) {
                item.maskTargetId = idMap[item.maskTargetId]
                item.maskTargetIds = [item.maskTargetId]
            }
        }

        newObjects.push(item)
        addedCount++

        if (!item.groupId || !idMap[item.groupId]) {
            newSelectedIds.push(item.id)
            if (primarySelectedId === "") primarySelectedId = item.id
        }
    }

    if (addedCount === 0) {
        return { addedCount: 0 }
    }

    for (var z = 0; z < newObjects.length; z++) {
        newObjects[z] = Object.assign({}, newObjects[z])
        newObjects[z].zIndex = z + 1
    }

    var touchedGroupIds = []
    for (var n = 0; n < clipboardObjects.length; n++) {
        var orig = clipboardObjects[n]
        if (orig.groupId && !idMap[orig.groupId]) {
            touchedGroupIds.push(orig.groupId)
        } else if (orig.type === "group" && idMap[orig.id]) {
            touchedGroupIds.push(idMap[orig.id])
        }
    }

    return {
        addedCount: addedCount,
        newObjects: newObjects,
        newSelectedIds: newSelectedIds,
        primarySelectedId: primarySelectedId,
        touchedGroupIds: touchedGroupIds
    }
}
