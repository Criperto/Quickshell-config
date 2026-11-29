.pragma library

function computeAlignment(targetObjs, groupMap, mode, sW, sH, LockGeometry, stateRef) {
    var itemsInfo = []
    var minLeft = Infinity, maxRight = -Infinity, minTop = Infinity, maxBottom = -Infinity

    for (var j = 0; j < targetObjs.length; j++) {
        var to = targetObjs[j]
        var pGrp = (to.groupId && groupMap[to.groupId]) ? groupMap[to.groupId] : null
        var monScale = LockGeometry.getEffectiveMonitorScale(to, pGrp, sW, sH, stateRef)
        var w = (to.activeContentWidth > 0 ? to.activeContentWidth : (to.baseWidth ?? 200)) * (to.scaleX ?? 1.0) * (to.uniformScale ?? 1.0) * monScale
        var h = (to.activeContentHeight > 0 ? to.activeContentHeight : (to.baseHeight ?? 100)) * (to.scaleY ?? 1.0) * (to.uniformScale ?? 1.0) * monScale
        var pos = LockGeometry.getObjectWorldPos(to, sW, sH, stateRef, false)
        var absX = pos.x
        var absY = pos.y
        var pGrpPos = pGrp ? LockGeometry.getGroupWorldPos(pGrp, sW, sH, stateRef, false) : null
        var pGrpX = pGrpPos ? pGrpPos.x : 0
        var pGrpY = pGrpPos ? pGrpPos.y : 0

        var pX = to.pivotX ?? 0.5
        var pY = to.pivotY ?? 0.5
        var rot = to.rotation ?? 0.0
        var cPos = LockGeometry.anchorToVisualCenter(absX, absY, pX, pY, w, h, rot)
        var absCx = cPos.x
        var absCy = cPos.y

        if (absCx - w / 2 < minLeft) minLeft = absCx - w / 2
        if (absCx + w / 2 > maxRight) maxRight = absCx + w / 2
        if (absCy - h / 2 < minTop) minTop = absCy - h / 2
        if (absCy + h / 2 > maxBottom) maxBottom = absCy + h / 2

        itemsInfo.push({
            id: to.id, obj: to, w: w, h: h,
            absX: absX, absY: absY, absCx: absCx, absCy: absCy,
            pGrpX: pGrpX, pGrpY: pGrpY, pivotX: pX, pivotY: pY, rotation: rot,
            hasGroup: !!(to.groupId && groupMap[to.groupId])
        })
    }

    var isSingle = (itemsInfo.length === 1)
    var bboxCenterH = isSingle ? (sW / 2) : ((minLeft + maxRight) / 2)
    var bboxCenterV = isSingle ? (sH / 2) : ((minTop + maxBottom) / 2)
    var refLeft = isSingle ? (itemsInfo[0].w / 2 + 24) : minLeft
    var refRight = isSingle ? (sW - itemsInfo[0].w / 2 - 24) : maxRight
    var refTop = isSingle ? (itemsInfo[0].h / 2 + 24) : minTop
    var refBottom = isSingle ? (sH - itemsInfo[0].h / 2 - 24) : maxBottom

    var newPositions = {}
    var i, it, targetC

    if (mode === "left" || mode === "center_h" || mode === "right") {
        for (i = 0; i < itemsInfo.length; i++) {
            it = itemsInfo[i]
            targetC = mode === "center_h" ? bboxCenterH
                : (mode === "left" ? (isSingle ? refLeft : refLeft + it.w / 2) : (isSingle ? refRight : refRight - it.w / 2))
            newPositions[it.id] = LockGeometry.visualCenterToAnchor(targetC, it.absCy, it.pivotX, it.pivotY, it.w, it.h, it.rotation)
        }
    } else if (mode === "top" || mode === "center_v" || mode === "bottom") {
        for (i = 0; i < itemsInfo.length; i++) {
            it = itemsInfo[i]
            targetC = mode === "center_v" ? bboxCenterV
                : (mode === "top" ? (isSingle ? refTop : refTop + it.h / 2) : (isSingle ? refBottom : refBottom - it.h / 2))
            newPositions[it.id] = LockGeometry.visualCenterToAnchor(it.absCx, targetC, it.pivotX, it.pivotY, it.w, it.h, it.rotation)
        }
    } else if (mode === "distribute_h" && itemsInfo.length >= 3) {
        var sortedH = itemsInfo.slice().sort(function(p, q) { return p.absCx - q.absCx })
        var totalW = 0
        for (i = 0; i < sortedH.length; i++) totalW += sortedH[i].w
        var firstLeft = sortedH[0].absCx - sortedH[0].w / 2
        var lastRight = sortedH[sortedH.length - 1].absCx + sortedH[sortedH.length - 1].w / 2
        var gapH = (lastRight - firstLeft - totalW) / (sortedH.length - 1)
        var curLeft = firstLeft
        for (i = 0; i < sortedH.length; i++) {
            it = sortedH[i]
            newPositions[it.id] = LockGeometry.visualCenterToAnchor(curLeft + it.w / 2, it.absCy, it.pivotX, it.pivotY, it.w, it.h, it.rotation)
            curLeft += it.w + gapH
        }
    } else if (mode === "distribute_v" && itemsInfo.length >= 3) {
        var sortedV = itemsInfo.slice().sort(function(p, q) { return p.absCy - q.absCy })
        var totalH = 0
        for (i = 0; i < sortedV.length; i++) totalH += sortedV[i].h
        var firstTop = sortedV[0].absCy - sortedV[0].h / 2
        var lastBottom = sortedV[sortedV.length - 1].absCy + sortedV[sortedV.length - 1].h / 2
        var gapV = (lastBottom - firstTop - totalH) / (sortedV.length - 1)
        var curTop = firstTop
        for (i = 0; i < sortedV.length; i++) {
            it = sortedV[i]
            newPositions[it.id] = LockGeometry.visualCenterToAnchor(it.absCx, curTop + it.h / 2, it.pivotX, it.pivotY, it.w, it.h, it.rotation)
            curTop += it.h + gapV
        }
    }

    return newPositions
}
