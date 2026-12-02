.pragma library

function getObjectById(objects, id) {
    if (!id || !objects) return null
    for (var i = 0; i < objects.length; i++) {
        if (objects[i].id === id) return objects[i]
    }
    return null
}

function getObjectWorldCenter(objects, obj, sW, sH, stateRef, LockGeometry) {
    if (!obj) return { x: Math.round(sW * 0.5), y: Math.round(sH * 0.5), rot: 0.0, scaleX: 1.0, scaleY: 1.0, monScale: 1.0 }
    if (obj.groupId) {
        var p = getObjectById(objects, obj.groupId)
        if (p) {
            var pPos = getObjectWorldCenter(objects, p, sW, sH, stateRef, LockGeometry)
            var pMonScale = (pPos.monScale !== undefined) ? pPos.monScale : 1.0
            var offX = (obj.groupOffsetX ?? 0) * pPos.scaleX * pMonScale
            var offY = (obj.groupOffsetY ?? 0) * pPos.scaleY * pMonScale
            var rad = pPos.rot * (Math.PI / 180.0)
            var wx = pPos.x + Math.round(offX * Math.cos(rad) - offY * Math.sin(rad))
            var wy = pPos.y + Math.round(offX * Math.sin(rad) + offY * Math.cos(rad))
            var myRot = pPos.rot + (obj.rotation ?? 0.0)
            var mySx = pPos.scaleX * ((obj.scaleX ?? 1.0) * (obj.uniformScale ?? 1.0))
            var mySy = pPos.scaleY * ((obj.scaleY ?? 1.0) * (obj.uniformScale ?? 1.0))
            return { x: wx, y: wy, rot: myRot, scaleX: mySx, scaleY: mySy, monScale: pMonScale }
        }
    }
    var monScale = LockGeometry ? LockGeometry.getEffectiveMonitorScale(obj, null, sW, sH, stateRef) : 1.0
    var posMode = obj.positionMode ?? "ratio"
    var gx, gy
    if (posMode === "anchor") {
        gx = Math.round((obj.anchorX ?? 0.5) * sW + (obj.anchorOffsetX ?? 0.0) * monScale)
        gy = Math.round((obj.anchorY ?? 0.5) * sH + (obj.anchorOffsetY ?? 0.0) * monScale)
    } else {
        var rx = obj.posX_ratio ?? 0.5
        var ry = obj.posY_ratio ?? 0.5
        gx = Math.round(rx * sW)
        gy = Math.round(ry * sH)
    }
    var rot = obj.rotation ?? 0.0
    var sx = (obj.scaleX ?? 1.0) * (obj.uniformScale ?? 1.0)
    var sy = (obj.scaleY ?? 1.0) * (obj.uniformScale ?? 1.0)
    return { x: gx, y: gy, rot: rot, scaleX: sx, scaleY: sy, monScale: monScale }
}

function recalculateGroupBounds(objects, groupId, sW, sH, selectedObjectId, LockGeometry, stateRef) {
    if (!groupId) return null
    var grp = null
    var children = []
    for (var i = 0; i < objects.length; i++) {
        if (objects[i].id === groupId) grp = objects[i]
        if (objects[i].groupId === groupId) children.push(objects[i])
    }
    if (!grp || children.length === 0) return null

    var minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity
    for (var c = 0; c < children.length; c++) {
        var ch = children[c]
        var offX = ch.groupOffsetX ?? 0
        var offY = ch.groupOffsetY ?? 0
        var fallbackW = ch.type === "group" ? (ch.groupWidth || 100) : 200
        var fallbackH = ch.type === "group" ? (ch.groupHeight || 60) : 100
        var w = (ch.activeContentWidth > 0 ? ch.activeContentWidth : (ch.baseWidth ?? fallbackW)) * (ch.scaleX ?? 1.0) * (ch.uniformScale ?? 1.0)
        var h = (ch.activeContentHeight > 0 ? ch.activeContentHeight : (ch.baseHeight ?? fallbackH)) * (ch.scaleY ?? 1.0) * (ch.uniformScale ?? 1.0)
        var chCenter = LockGeometry.anchorToVisualCenter(offX, offY, ch.pivotX ?? 0.5, ch.pivotY ?? 0.5, w, h, ch.rotation ?? 0.0)
        if (chCenter.x - w / 2 < minX) minX = chCenter.x - w / 2
        if (chCenter.x + w / 2 > maxX) maxX = chCenter.x + w / 2
        if (chCenter.y - h / 2 < minY) minY = chCenter.y - h / 2
        if (chCenter.y + h / 2 > maxY) maxY = chCenter.y + h / 2
    }

    var statePatch = {}
    var driftX = Math.round((minX + maxX) / 2)
    var driftY = Math.round((minY + maxY) / 2)
    if (driftX !== 0 || driftY !== 0) {
        var grpRot = (grp.rotation ?? 0.0) * (Math.PI / 180.0)
        var grpMon = LockGeometry ? Math.max(0.01, LockGeometry.getEffectiveMonitorScale(grp, null, sW, sH, stateRef || null)) : 1.0
        var grpScaleX = (grp.scaleX ?? 1.0) * (grp.uniformScale ?? 1.0)
        var grpScaleY = (grp.scaleY ?? 1.0) * (grp.uniformScale ?? 1.0)
        var worldDriftX = ((driftX * grpScaleX) * Math.cos(grpRot) - (driftY * grpScaleY) * Math.sin(grpRot)) * grpMon
        var worldDriftY = ((driftX * grpScaleX) * Math.sin(grpRot) + (driftY * grpScaleY) * Math.cos(grpRot)) * grpMon
        if ((grp.positionMode || "ratio") === "anchor") {
            grp.anchorOffsetX = Number(((grp.anchorOffsetX ?? 0) + (worldDriftX / grpMon)).toFixed(1))
            grp.anchorOffsetY = Number(((grp.anchorOffsetY ?? 0) + (worldDriftY / grpMon)).toFixed(1))
            var anchoredPos = LockGeometry ? LockGeometry.resolveTopLevelPos(grp, false, sW, sH, stateRef || null, false) : null
            grp.posX_ratio = anchoredPos ? Number((anchoredPos.x / sW).toFixed(4)) : Number((((grp.posX_ratio ?? 0.5) * sW + worldDriftX) / sW).toFixed(4))
            grp.posY_ratio = anchoredPos ? Number((anchoredPos.y / sH).toFixed(4)) : Number((((grp.posY_ratio ?? 0.5) * sH + worldDriftY) / sH).toFixed(4))
        } else {
            grp.posX_ratio = Number((((grp.posX_ratio ?? 0.5) * sW + worldDriftX) / sW).toFixed(4))
            grp.posY_ratio = Number((((grp.posY_ratio ?? 0.5) * sH + worldDriftY) / sH).toFixed(4))
        }
        if (selectedObjectId === groupId) {
            statePatch.posX_ratio = grp.posX_ratio
            statePatch.posY_ratio = grp.posY_ratio
            statePatch.posX = Math.round(grp.posX_ratio * sW)
            statePatch.posY = Math.round(grp.posY_ratio * sH)
            if ((grp.positionMode || "ratio") === "anchor") {
                statePatch.anchorOffsetX = grp.anchorOffsetX
                statePatch.anchorOffsetY = grp.anchorOffsetY
            }
        }
        for (var dc = 0; dc < children.length; dc++) {
            children[dc].groupOffsetX = (children[dc].groupOffsetX ?? 0) - driftX
            children[dc].groupOffsetY = (children[dc].groupOffsetY ?? 0) - driftY
            if (selectedObjectId === children[dc].id) {
                statePatch.groupOffsetX = children[dc].groupOffsetX
                statePatch.groupOffsetY = children[dc].groupOffsetY
            }
        }
        minX -= driftX; maxX -= driftX
        minY -= driftY; maxY -= driftY

        if (grp.groupId) {
            var parentObj = getObjectById(objects, grp.groupId)
            var pMon = (parentObj && LockGeometry) ? Math.max(0.01, LockGeometry.getEffectiveMonitorScale(grp, parentObj, sW, sH, stateRef || null)) : grpMon
            grp.groupOffsetX = (grp.groupOffsetX ?? 0) + Math.round(worldDriftX / pMon)
            grp.groupOffsetY = (grp.groupOffsetY ?? 0) + Math.round(worldDriftY / pMon)
            var parentPatch = recalculateGroupBounds(objects, grp.groupId, sW, sH, selectedObjectId, LockGeometry, stateRef)
            if (parentPatch) {
                for (var pk in parentPatch) statePatch[pk] = parentPatch[pk]
            }
        }
    }

    var bw = Math.max(100, Math.round((maxX - minX) + 24))
    var bh = Math.max(60, Math.round((maxY - minY) + 24))
    grp.baseWidth = bw
    grp.baseHeight = bh
    grp.groupWidth = bw
    grp.groupHeight = bh
    if (selectedObjectId === groupId) {
        statePatch.baseWidth = bw
        statePatch.baseHeight = bh
    }
    return statePatch
}

function applyGroupLayout(objects, groupId, mode, gap, align) {
    if (!groupId) return null
    var newArr = objects.slice()
    var grpIdx = -1
    for (var i = 0; i < newArr.length; i++) {
        if (newArr[i].id === groupId && newArr[i].type === "group") {
            grpIdx = i
            break
        }
    }
    if (grpIdx === -1) return null

    var grp = Object.assign({}, newArr[grpIdx])
    if (mode !== undefined && mode !== null) grp.layoutMode = mode
    if (gap !== undefined && gap !== null) grp.layoutGap = gap
    if (align !== undefined && align !== null) grp.layoutAlign = align
    newArr[grpIdx] = grp

    var effMode = grp.layoutMode || "none"
    var effGap = grp.layoutGap !== undefined ? grp.layoutGap : 16
    var effAlign = grp.layoutAlign || "center"

    if (effMode !== "none") {
        var childIndices = []
        for (var c = 0; c < newArr.length; c++) {
            if (newArr[c].groupId === groupId) childIndices.push(c)
        }
        if (childIndices.length > 0) {
            var totalLength = 0
            var childSizes = []
            for (var ci = 0; ci < childIndices.length; ci++) {
                var ch = newArr[childIndices[ci]]
                var cw = (ch.activeContentWidth > 0 ? ch.activeContentWidth : (ch.baseWidth || 320)) * (ch.scaleX || 1.0) * (ch.uniformScale || 1.0)
                var ch_h = (ch.activeContentHeight > 0 ? ch.activeContentHeight : (ch.baseHeight || 130)) * (ch.scaleY || 1.0) * (ch.uniformScale || 1.0)
                childSizes.push({ w: cw, h: ch_h })
                totalLength += (effMode === "row" ? cw : ch_h) + (ci > 0 ? effGap : 0)
            }
            var curOffset = -totalLength / 2
            for (var k = 0; k < childIndices.length; k++) {
                var idx = childIndices[k]
                var childItem = Object.assign({}, newArr[idx])
                var cSize = childSizes[k]
                if (effMode === "row") {
                    childItem.groupOffsetX = Math.round(curOffset + cSize.w / 2)
                    childItem.groupOffsetY = effAlign === "start" ? Math.round(-cSize.h / 2) : (effAlign === "end" ? Math.round(cSize.h / 2) : 0)
                    curOffset += cSize.w + effGap
                } else if (effMode === "column") {
                    childItem.groupOffsetY = Math.round(curOffset + cSize.h / 2)
                    childItem.groupOffsetX = effAlign === "start" ? Math.round(-cSize.w / 2) : (effAlign === "end" ? Math.round(cSize.w / 2) : 0)
                    curOffset += cSize.h + effGap
                }
                newArr[idx] = childItem
            }
        }
    }
    return newArr
}

function groupObjects(objects, targets, sW, sH, LockGeometry, i18n, stateRef) {
    if (!targets || targets.length === 0) return null
    var minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity
    var targetObjs = []

    for (var i = 0; i < objects.length; i++) {
        var o = objects[i]
        if (targets.indexOf(o.id) !== -1) {
            targetObjs.push(o)
            var center = getObjectWorldCenter(objects, o, sW, sH, stateRef, LockGeometry)
            var monScale = (center.monScale !== undefined) ? center.monScale : 1.0
            var fallbackW = o.type === "group" ? (o.groupWidth || 100) : 200
            var fallbackH = o.type === "group" ? (o.groupHeight || 60) : 100
            var w = (o.activeContentWidth > 0 ? o.activeContentWidth : (o.baseWidth ?? fallbackW)) * (o.scaleX ?? 1.0) * (o.uniformScale ?? 1.0) * monScale
            var h = (o.activeContentHeight > 0 ? o.activeContentHeight : (o.baseHeight ?? fallbackH)) * (o.scaleY ?? 1.0) * (o.uniformScale ?? 1.0) * monScale
            var oCenter = LockGeometry.anchorToVisualCenter(center.x, center.y, o.pivotX ?? 0.5, o.pivotY ?? 0.5, w, h, center.rot)
            if (oCenter.x - w / 2 < minX) minX = oCenter.x - w / 2
            if (oCenter.x + w / 2 > maxX) maxX = oCenter.x + w / 2
            if (oCenter.y - h / 2 < minY) minY = oCenter.y - h / 2
            if (oCenter.y + h / 2 > maxY) maxY = oCenter.y + h / 2
        }
    }
    if (targetObjs.length === 0) return null

    var firstMonScale = LockGeometry ? LockGeometry.getEffectiveMonitorScale(targetObjs[0], null, sW, sH, stateRef) : 1.0
    var safeMon = Math.max(0.01, firstMonScale)
    var groupCenterX = (minX + maxX) / 2
    var groupCenterY = (minY + maxY) / 2
    var groupW = Math.max(100, Math.round((maxX - minX) / safeMon + 24))
    var groupH = Math.max(60, Math.round((maxY - minY) / safeMon + 24))

    var commonParentGroupId = targetObjs[0].groupId
    for (var cp = 1; cp < targetObjs.length; cp++) {
        if (targetObjs[cp].groupId !== commonParentGroupId) {
            commonParentGroupId = null
            break
        }
    }

    var parentGrp = commonParentGroupId ? getObjectById(objects, commonParentGroupId) : null
    var pWorld = parentGrp ? getObjectWorldCenter(objects, parentGrp, sW, sH, stateRef, LockGeometry) : null
    var pMonScale = (pWorld && pWorld.monScale !== undefined) ? pWorld.monScale : safeMon
    var pOffX = 0, pOffY = 0
    if (pWorld) {
        var invPRad = -pWorld.rot * (Math.PI / 180.0)
        var pdx = groupCenterX - pWorld.x
        var pdy = groupCenterY - pWorld.y
        pOffX = Math.round((pdx * Math.cos(invPRad) - pdy * Math.sin(invPRad)) / Math.max(0.001, pWorld.scaleX * pMonScale))
        pOffY = Math.round((pdx * Math.sin(invPRad) + pdy * Math.cos(invPRad)) / Math.max(0.001, pWorld.scaleY * pMonScale))
    }

    var grp = {
        id: "group_" + Date.now(),
        type: "group",
        name: (i18n ? i18n.t("lockscreen.widgets.unnamed_group", "Group") : "Group") + " " + (objects.length + 1),
        zIndex: objects.length + 1,
        visible: true,
        locked: false,
        groupId: commonParentGroupId,
        groupOffsetX: commonParentGroupId ? pOffX : null,
        groupOffsetY: commonParentGroupId ? pOffY : null,
        collapsed: false,
        childrenIds: targetObjs.map(function(to) { return to.id }),
        isMaskGroup: false,
        isMask: false,
        maskTargetId: null,
        maskTargetIds: [],
        maskCollapsed: false,
        maskMode: "cutout",
        depthCutoutMode: "normal",
        depthCutoutThreshold: 50,
        posX_ratio: Number((groupCenterX / sW).toFixed(4)),
        posY_ratio: Number((groupCenterY / sH).toFixed(4)),
        positionMode: "ratio",
        anchorX: 0.5,
        anchorY: 0.5,
        anchorOffsetX: 0.0,
        anchorOffsetY: 0.0,
        baseWidth: groupW,
        baseHeight: groupH,
        groupWidth: groupW,
        groupHeight: groupH,
        scaleX: 1.0, scaleY: 1.0, uniformScale: 1.0,
        rotation: 0.0, pivotX: 0.5, pivotY: 0.5,
        perspectiveX: 0.0, perspectiveY: 0.0, perspectiveDistance: 800.0,
        elementOpacity: 1.0, parallaxFollow: false, parallaxFactor: 1.0,
        targetScreen: targetObjs[0].targetScreen ?? "all",
        targetScreenDesc: targetObjs[0].targetScreenDesc ?? "",
        responsiveScale: targetObjs[0].responsiveScale ?? true,
        scaleMode: targetObjs[0].scaleMode ?? "fitMin"
    }

    var effChildMon = (grp.responsiveScale && grp.scaleMode !== "none") ? safeMon : 1.0
    var newArr = objects.slice()
    for (var j = 0; j < newArr.length; j++) {
        if (targets.indexOf(newArr[j].id) !== -1) {
            var cCenter = getObjectWorldCenter(objects, newArr[j], sW, sH, stateRef, LockGeometry)
            newArr[j] = Object.assign({}, newArr[j])
            newArr[j].groupId = grp.id
            newArr[j].targetScreen = grp.targetScreen
            newArr[j].targetScreenDesc = grp.targetScreenDesc
            newArr[j].responsiveScale = grp.responsiveScale
            newArr[j].scaleMode = grp.scaleMode
            newArr[j].groupOffsetX = Math.round((cCenter.x - groupCenterX) / effChildMon)
            newArr[j].groupOffsetY = Math.round((cCenter.y - groupCenterY) / effChildMon)
        }
        if (commonParentGroupId && newArr[j].id === commonParentGroupId) {
            newArr[j] = Object.assign({}, newArr[j])
            var updatedChildren = (newArr[j].childrenIds || []).filter(function(cid) {
                return targets.indexOf(cid) === -1
            })
            updatedChildren.push(grp.id)
            newArr[j].childrenIds = updatedChildren
        }
    }

    var maxTargetIndex = -1
    for (var idx = 0; idx < newArr.length; idx++) {
        if (targets.indexOf(newArr[idx].id) !== -1 && idx > maxTargetIndex) maxTargetIndex = idx
    }
    if (maxTargetIndex >= 0) newArr.splice(maxTargetIndex + 1, 0, grp)
    else newArr.push(grp)

    for (var k = 0; k < newArr.length; k++) {
        newArr[k] = Object.assign({}, newArr[k])
        newArr[k].zIndex = k + 1
    }

    return { objects: newArr, groupId: grp.id, parentGroupId: commonParentGroupId }
}

function ungroupObject(objects, groupId, sW, sH, stateRef, LockGeometry) {
    if (!groupId) return null
    var grp = getObjectById(objects, groupId)
    if (!grp) return null
    var grpWorld = getObjectWorldCenter(objects, grp, sW, sH, stateRef, LockGeometry)
    var grpX = grpWorld.x
    var grpY = grpWorld.y
    var grpScaleX = grpWorld.scaleX
    var grpScaleY = grpWorld.scaleY
    var grpMonScale = (grpWorld.monScale !== undefined) ? grpWorld.monScale : 1.0
    var grpRotRad = (grp.rotation ?? 0.0) * (Math.PI / 180.0)

    var parentGrpId = grp.groupId
    var parentGrp = parentGrpId ? getObjectById(objects, parentGrpId) : null

    var newArr = []
    var releasedIds = []
    for (var i = 0; i < objects.length; i++) {
        var o = Object.assign({}, objects[i])
        if (o.groupId === groupId) {
            var unrotX = (o.groupOffsetX ?? 0) * (grp.scaleX ?? 1.0) * (grp.uniformScale ?? 1.0)
            var unrotY = (o.groupOffsetY ?? 0) * (grp.scaleY ?? 1.0) * (grp.uniformScale ?? 1.0)
            if (parentGrp) {
                o.groupId = parentGrpId
                o.groupOffsetX = Math.round((grp.groupOffsetX ?? 0) + (unrotX * Math.cos(grpRotRad) - unrotY * Math.sin(grpRotRad)))
                o.groupOffsetY = Math.round((grp.groupOffsetY ?? 0) + (unrotX * Math.sin(grpRotRad) + unrotY * Math.cos(grpRotRad)))
            } else {
                var absX = grpX + (unrotX * grpMonScale * Math.cos(grpRotRad) - unrotY * grpMonScale * Math.sin(grpRotRad))
                var absY = grpY + (unrotX * grpMonScale * Math.sin(grpRotRad) + unrotY * grpMonScale * Math.cos(grpRotRad))
                o.posX_ratio = Number((absX / sW).toFixed(4))
                o.posY_ratio = Number((absY / sH).toFixed(4))
                o.groupId = null
                o.groupOffsetX = null
                o.groupOffsetY = null
                o.responsiveScale = grp.responsiveScale ?? true
                o.scaleMode = grp.scaleMode ?? "fitMin"
                if (o.positionMode === "anchor") {
                    var ax = (o.anchorX !== undefined && o.anchorX !== null) ? Number(o.anchorX) : 0.5
                    var ay = (o.anchorY !== undefined && o.anchorY !== null) ? Number(o.anchorY) : 0.5
                    var uMonScale = LockGeometry.getEffectiveMonitorScale(o, null, sW, sH, stateRef)
                    o.anchorOffsetX = Number(((absX - ax * sW) / uMonScale).toFixed(1))
                    o.anchorOffsetY = Number(((absY - ay * sH) / uMonScale).toFixed(1))
                }
            }
            o.scaleX = Number(((o.scaleX ?? 1.0) * (grp.scaleX ?? 1.0)).toFixed(3))
            o.scaleY = Number(((o.scaleY ?? 1.0) * (grp.scaleY ?? 1.0)).toFixed(3))
            o.uniformScale = Number(((o.uniformScale ?? 1.0) * (grp.uniformScale ?? 1.0)).toFixed(3))
            var finalRot = (o.rotation ?? 0.0) + (grp.rotation ?? 0.0)
            while (finalRot > 180) finalRot -= 360
            while (finalRot < -180) finalRot += 360
            o.rotation = Number(finalRot.toFixed(1))
            o.perspectiveX = Number(((o.perspectiveX ?? 0.0) + (grp.perspectiveX ?? 0.0)).toFixed(1))
            o.perspectiveY = Number(((o.perspectiveY ?? 0.0) + (grp.perspectiveY ?? 0.0)).toFixed(1))
            if (grp.perspectiveDistance !== undefined && grp.perspectiveDistance !== 800) {
                o.perspectiveDistance = grp.perspectiveDistance
            }
            releasedIds.push(o.id)
            newArr.push(o)
        } else if (o.id === parentGrpId) {
            var pChildren = (o.childrenIds || []).filter(function(cid) { return cid !== groupId })
            o.childrenIds = pChildren.concat(releasedIds)
            newArr.push(o)
        } else if (o.id !== groupId) {
            newArr.push(o)
        }
    }
    return { objects: newArr, releasedIds: releasedIds, parentGroupId: parentGrpId }
}

/**
 * Resuelve el hijo directo más alto (zIndex descendente) dentro de un grupo bajo coordenadas del lienzo.
 * Opera 100% en espacio lógico del lienzo (independiente de zoom/pan de ventana).
 */
function findGroupChildAt(objects, canvasX, canvasY, groupId, screenW, screenH, stateRef, LockGeometry, monitorScaleFactor) {
    if (!objects || !groupId || !LockGeometry) return null
    var sW = (screenW && screenW > 0) ? screenW : 1920
    var sH = (screenH && screenH > 0) ? screenH : 1080
    var monScale = (monitorScaleFactor && monitorScaleFactor > 0) ? monitorScaleFactor : 1.0

    var candidates = []
    for (var i = 0; i < objects.length; i++) {
        var o = objects[i]
        if (o && o.groupId === groupId && o.visible !== false) {
            candidates.push({ obj: o, idx: i, z: (o.zIndex !== undefined && o.zIndex !== null) ? Number(o.zIndex) : (i + 1) })
        }
    }
    if (candidates.length === 0) return null

    candidates.sort(function(a, b) {
        if (b.z !== a.z) return b.z - a.z
        return b.idx - a.idx
    })

    var pGrp = getObjectById(objects, groupId)
    var grpResp = (pGrp && pGrp.responsiveScale !== undefined) ? Boolean(pGrp.responsiveScale) : false

    for (var c = 0; c < candidates.length; c++) {
        var obj = candidates[c].obj
        var isSel = stateRef && stateRef.selectedObjectId === obj.id
        var objPos = LockGeometry.getObjectWorldPos(obj, sW, sH, stateRef, false)

        var sxLocal = isSel ? (stateRef.scaleX ?? 1.0) : (obj.scaleX ?? 1.0)
        var syLocal = isSel ? (stateRef.scaleY ?? 1.0) : (obj.scaleY ?? 1.0)
        var usLocal = isSel ? (stateRef.uniformScale ?? 1.0) : (obj.uniformScale ?? 1.0)
        var respScale = grpResp ? monScale : 1.0

        var baseW = 0
        var baseH = 0
        if (obj.type === "group") {
            baseW = (obj.groupWidth > 0 ? obj.groupWidth : (obj.baseWidth || 120))
            baseH = (obj.groupHeight > 0 ? obj.groupHeight : (obj.baseHeight || 80))
        } else if (obj.type === "clock") {
            var fs = (isSel ? (stateRef.baseFontSize ?? 110) : (obj.baseFontSize || 110))
            var aw = isSel ? (stateRef.activeContentWidth ?? 0) : (obj.activeContentWidth ?? 0)
            var ah = isSel ? (stateRef.activeContentHeight ?? 0) : (obj.activeContentHeight ?? 0)
            baseW = aw > 0 ? aw : Math.round(fs * 2.8)
            baseH = ah > 0 ? ah : Math.round(fs * 1.05)
        } else {
            var aw2 = isSel ? (stateRef.activeContentWidth ?? 0) : (obj.activeContentWidth ?? 0)
            var ah2 = isSel ? (stateRef.activeContentHeight ?? 0) : (obj.activeContentHeight ?? 0)
            var bw2 = isSel ? (stateRef.baseWidth ?? 200) : (obj.baseWidth ?? obj.width ?? 200)
            var bh2 = isSel ? (stateRef.baseHeight ?? 100) : (obj.baseHeight ?? obj.height ?? 100)
            baseW = aw2 > 0 ? aw2 : bw2
            baseH = ah2 > 0 ? ah2 : bh2
        }

        var objW = baseW * sxLocal * usLocal * (objPos.scaleX ?? 1.0) * respScale
        var objH = baseH * syLocal * usLocal * (objPos.scaleY ?? 1.0) * respScale
        var pad = Number(obj.hitbox && obj.hitbox.padding !== undefined ? obj.hitbox.padding : (obj.hitboxPadding ?? 0)) || 0
        var halfW = Math.max(10, (Math.abs(objW) / 2.0) + pad)
        var halfH = Math.max(10, (Math.abs(objH) / 2.0) + pad)

        var pivX = isSel ? (stateRef.pivotX ?? 0.5) : (obj.pivotX ?? 0.5)
        var pivY = isSel ? (stateRef.pivotY ?? 0.5) : (obj.pivotY ?? 0.5)
        var cPos = LockGeometry.anchorToVisualCenter(objPos.x, objPos.y, pivX, pivY, objW, objH, objPos.rot ?? 0.0)
        var dx = canvasX - cPos.x
        var dy = canvasY - cPos.y
        var rotRad = -(objPos.rot ?? 0.0) * (Math.PI / 180.0)
        var lx = dx * Math.cos(rotRad) - dy * Math.sin(rotRad)
        var ly = dx * Math.sin(rotRad) + dy * Math.cos(rotRad)

        if (Math.abs(lx) <= halfW && Math.abs(ly) <= halfH) {
            return obj
        }
    }
    return null
}
