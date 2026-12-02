.pragma library

function getObjectBounds(obj, sW, sH, stateRef, LockGeometry) {
    var pos = LockGeometry.getObjectWorldPos(obj, sW, sH, stateRef, false)
    var ancX = pos.x
    var ancY = pos.y
    var pGrp = (stateRef && obj.groupId && typeof stateRef.getObjectById === "function") ? stateRef.getObjectById(obj.groupId) : null
    var monScale = LockGeometry.getEffectiveMonitorScale(obj, pGrp, sW, sH, stateRef)
    var oScaleX = (obj.scaleX || 1.0) * (obj.uniformScale || 1.0) * monScale
    var oScaleY = (obj.scaleY || 1.0) * (obj.uniformScale || 1.0) * monScale
    var w = 0
    var h = 0
    if (obj.type === "group") {
        w = (obj.groupWidth || 200) * oScaleX
        h = (obj.groupHeight || 200) * oScaleY
    } else if (obj.type === "clock") {
        var fs = (obj.baseFontSize || 110) * oScaleY
        w = Math.max(30, (obj.activeContentWidth > 0 ? obj.activeContentWidth * monScale : Math.round(fs * 2.8)) * (obj.scaleX || 1.0))
        h = Math.max(30, (obj.activeContentHeight > 0 ? obj.activeContentHeight * monScale : Math.round(fs * 1.05)))
    } else {
        w = Math.max(30, (obj.activeContentWidth > 0 ? obj.activeContentWidth : (obj.baseWidth || 320)) * oScaleX)
        h = Math.max(30, (obj.activeContentHeight > 0 ? obj.activeContentHeight : (obj.baseHeight || 130)) * oScaleY)
    }
    var cPos = LockGeometry.anchorToVisualCenter(ancX, ancY, obj.pivotX ?? 0.5, obj.pivotY ?? 0.5, w, h, obj.rotation ?? 0.0)
    var cx = cPos.x
    var cy = cPos.y
    return { cx: cx, cy: cy, w: w, h: h, left: cx - w / 2, right: cx + w / 2, top: cy - h / 2, bottom: cy + h / 2 }
}

function buildSnapCache(objects, selIds, sW, sH, stateRef, LockGeometry) {
    if (!objects) return []
    var cache = []
    var selLookup = {}
    if (selIds) {
        for (var s = 0; s < selIds.length; s++) selLookup[selIds[s]] = true
    }
    for (var i = 0; i < objects.length; i++) {
        var other = objects[i]
        if (!other || selLookup[other.id]) continue
        if (other.visible === false) continue
        if (other.type === "wallpaper_mask") continue
        if (stateRef && stateRef.activeScreenFilter && stateRef.activeScreenFilter !== "all") {
            var ots = other.targetScreen ?? "all"
            if (ots !== "all" && ots !== stateRef.activeScreenFilter) continue
        }
        var ob = getObjectBounds(other, sW, sH, stateRef, LockGeometry)
        ob.id = other.id
        ob.groupId = other.groupId || null
        cache.push(ob)
    }
    return cache
}

function computeDragSpacing(cx, cy, myW, myH, selIds, sW, sH, stateRef, LockGeometry, cachedBounds) {
    if (!stateRef || !stateRef.objects || !stateRef.snapEnabled) {
        return []
    }
    var myL = cx - myW / 2, myR = cx + myW / 2
    var myT = cy - myH / 2, myB = cy + myH / 2
    var spacings = []
    var nearLeft = null, nearRight = null, nearTop = null, nearBottom = null

    var sourceList = cachedBounds || buildSnapCache(stateRef.objects, selIds, sW, sH, stateRef, LockGeometry)
    for (var oi = 0; oi < sourceList.length; oi++) {
        var ob = sourceList[oi]

        if (ob.bottom > myT && ob.top < myB) {
            if (ob.right <= myL) {
                var gapL = myL - ob.right
                if (!nearLeft || gapL < nearLeft.gap) nearLeft = { gap: gapL, edge: ob.right }
            }
            if (ob.left >= myR) {
                var gapR = ob.left - myR
                if (!nearRight || gapR < nearRight.gap) nearRight = { gap: gapR, edge: ob.left }
            }
        }
        if (ob.right > myL && ob.left < myR) {
            if (ob.bottom <= myT) {
                var gapT = myT - ob.bottom
                if (!nearTop || gapT < nearTop.gap) nearTop = { gap: gapT, edge: ob.bottom }
            }
            if (ob.top >= myB) {
                var gapB = ob.top - myB
                if (!nearBottom || gapB < nearBottom.gap) nearBottom = { gap: gapB, edge: ob.top }
            }
        }
    }

    var maxGap = Math.max(sW, sH) * 0.5
    if (nearLeft && nearLeft.gap > 0 && nearLeft.gap < maxGap)
        spacings.push({ axis: "h", start: nearLeft.edge, length: nearLeft.gap, labelY: cy })
    if (nearRight && nearRight.gap > 0 && nearRight.gap < maxGap)
        spacings.push({ axis: "h", start: myR, length: nearRight.gap, labelY: cy })
    if (nearTop && nearTop.gap > 0 && nearTop.gap < maxGap)
        spacings.push({ axis: "v", start: nearTop.edge, length: nearTop.gap, labelX: cx })
    if (nearBottom && nearBottom.gap > 0 && nearBottom.gap < maxGap)
        spacings.push({ axis: "v", start: myB, length: nearBottom.gap, labelX: cx })
    return spacings
}

function checkSnapping(rawX, rawY, sW, sH, myW, myH, stateRef, LockGeometry, cachedBounds) {
    var emptyFlags = { centerX: false, centerY: false, thirdLeft: false, thirdRight: false, thirdTop: false, thirdBottom: false }
    if (!stateRef || !stateRef.snapEnabled) {
        return { x: rawX, y: rawY, guides: [], spacings: [], flags: emptyFlags }
    }

    var thresh = stateRef.snapThreshold
    var xCandidates = []
    var yCandidates = []
    var diagMax = Math.sqrt(sW * sW + sH * sH) * 0.4

    var cX = sW / 2.0, cY = sH / 2.0
    var tX1 = sW / 3.0, tX2 = (sW * 2.0) / 3.0
    var tY1 = sH / 3.0, tY2 = (sH * 2.0) / 3.0

    var canvasXDefs = [
        { pos: cX, id: "centerX" },
        { pos: tX1, id: "thirdLeft" },
        { pos: tX2, id: "thirdRight" }
    ]
    for (var cxi = 0; cxi < canvasXDefs.length; cxi++) {
        var cxDef = canvasXDefs[cxi]
        var dX = Math.abs(rawX - cxDef.pos)
        if (dX <= thresh) {
            xCandidates.push({ snapPos: cxDef.pos, delta: dX, distance: 0, guide: { type: "v", pos: cxDef.pos, min: 0, max: sH }, isCanvas: true, canvasId: cxDef.id })
        }
    }
    var canvasYDefs = [
        { pos: cY, id: "centerY" },
        { pos: tY1, id: "thirdTop" },
        { pos: tY2, id: "thirdBottom" }
    ]
    for (var cyi = 0; cyi < canvasYDefs.length; cyi++) {
        var cyDef = canvasYDefs[cyi]
        var dY = Math.abs(rawY - cyDef.pos)
        if (dY <= thresh) {
            yCandidates.push({ snapPos: cyDef.pos, delta: dY, distance: 0, guide: { type: "h", pos: cyDef.pos, min: 0, max: sW }, isCanvas: true, canvasId: cyDef.id })
        }
    }

    var selIds = stateRef.selectedObjectIds || (stateRef.selectedObjectId ? [stateRef.selectedObjectId] : [])
    if (stateRef.objects && stateRef.selectedObjectId) {
        var myLeft = rawX - myW / 2, myRight = rawX + myW / 2
        var myTop = rawY - myH / 2, myBottom = rawY + myH / 2

        if (stateRef.selectedObject && stateRef.selectedObject.groupId) {
            var parentGrp = stateRef.getObjectById(stateRef.selectedObject.groupId)
            if (parentGrp) {
                var pb = getObjectBounds(parentGrp, sW, sH, stateRef, LockGeometry)
                var dpCx = Math.abs(rawX - pb.cx)
                if (dpCx <= thresh) xCandidates.push({ snapPos: pb.cx, delta: dpCx, distance: 0, guide: { type: "v", pos: pb.cx, min: pb.top, max: pb.bottom }, isParent: true })
                var dpCy = Math.abs(rawY - pb.cy)
                if (dpCy <= thresh) yCandidates.push({ snapPos: pb.cy, delta: dpCy, distance: 0, guide: { type: "h", pos: pb.cy, min: pb.left, max: pb.right }, isParent: true })
                var pEdgesX = [{ from: myLeft, to: pb.left, snap: pb.left + myW / 2 }, { from: myRight, to: pb.right, snap: pb.right - myW / 2 }]
                for (var pxi = 0; pxi < pEdgesX.length; pxi++) {
                    var pxe = pEdgesX[pxi]
                    var pxd = Math.abs(pxe.from - pxe.to)
                    if (pxd <= thresh) xCandidates.push({ snapPos: pxe.snap, delta: pxd, distance: 0, guide: { type: "v", pos: pxe.to, min: pb.top, max: pb.bottom }, isParent: true })
                }
                var pEdgesY = [{ from: myTop, to: pb.top, snap: pb.top + myH / 2 }, { from: myBottom, to: pb.bottom, snap: pb.bottom - myH / 2 }]
                for (var pyi = 0; pyi < pEdgesY.length; pyi++) {
                    var pye = pEdgesY[pyi]
                    var pyd = Math.abs(pye.from - pye.to)
                    if (pyd <= thresh) yCandidates.push({ snapPos: pye.snap, delta: pyd, distance: 0, guide: { type: "h", pos: pye.to, min: pb.left, max: pb.right }, isParent: true })
                }
            }
        }

        var horizNeighbors = []
        var vertNeighbors = []
        var snapSource = cachedBounds || buildSnapCache(stateRef.objects, selIds, sW, sH, stateRef, LockGeometry)
        for (var oi = 0; oi < snapSource.length; oi++) {
            var ob = snapSource[oi]
            if (ob.bottom > myTop && ob.top < myBottom) horizNeighbors.push(ob)
            if (ob.right > myLeft && ob.left < myRight) vertNeighbors.push(ob)
            if (ob.groupId && selIds.indexOf(ob.groupId) !== -1) continue

            var dist = Math.sqrt((rawX - ob.cx) * (rawX - ob.cx) + (rawY - ob.cy) * (rawY - ob.cy))
            var xChecks = [
                { from: rawX,    to: ob.cx,    snap: ob.cx,              gMin: Math.min(rawY, ob.cy),   gMax: Math.max(rawY, ob.cy) },
                { from: myLeft,  to: ob.left,  snap: ob.left + myW / 2,  gMin: Math.min(myTop, ob.top), gMax: Math.max(myBottom, ob.bottom) },
                { from: myRight, to: ob.right, snap: ob.right - myW / 2, gMin: Math.min(myTop, ob.top), gMax: Math.max(myBottom, ob.bottom) },
                { from: myLeft,  to: ob.right, snap: ob.right + myW / 2, gMin: Math.min(myTop, ob.top), gMax: Math.max(myBottom, ob.bottom) },
                { from: myRight, to: ob.left,  snap: ob.left - myW / 2,  gMin: Math.min(myTop, ob.top), gMax: Math.max(myBottom, ob.bottom) }
            ]
            for (var xi = 0; xi < xChecks.length; xi++) {
                var xck = xChecks[xi]
                var xdelta = Math.abs(xck.from - xck.to)
                if (xdelta <= thresh) xCandidates.push({ snapPos: xck.snap, delta: xdelta, distance: dist, guide: { type: "v", pos: xck.to, min: xck.gMin, max: xck.gMax } })
            }
            var yChecks = [
                { from: rawY,     to: ob.cy,     snap: ob.cy,                gMin: Math.min(rawX, ob.cx),   gMax: Math.max(rawX, ob.cx) },
                { from: myTop,    to: ob.top,    snap: ob.top + myH / 2,     gMin: Math.min(myLeft, ob.left), gMax: Math.max(myRight, ob.right) },
                { from: myBottom, to: ob.bottom, snap: ob.bottom - myH / 2,  gMin: Math.min(myLeft, ob.left), gMax: Math.max(myRight, ob.right) },
                { from: myTop,    to: ob.bottom, snap: ob.bottom + myH / 2,  gMin: Math.min(myLeft, ob.left), gMax: Math.max(myRight, ob.right) },
                { from: myBottom, to: ob.top,    snap: ob.top - myH / 2,     gMin: Math.min(myLeft, ob.left), gMax: Math.max(myRight, ob.right) }
            ]
            for (var yi = 0; yi < yChecks.length; yi++) {
                var yck = yChecks[yi]
                var ydelta = Math.abs(yck.from - yck.to)
                if (ydelta <= thresh) yCandidates.push({ snapPos: yck.snap, delta: ydelta, distance: dist, guide: { type: "h", pos: yck.to, min: yck.gMin, max: yck.gMax } })
            }
        }

        horizNeighbors.sort(function(a, b) { return a.cx - b.cx })
        for (var hi = 0; hi < horizNeighbors.length - 1; hi++) {
            var hLeft = horizNeighbors[hi], hRight = horizNeighbors[hi + 1]
            if (hLeft.right < rawX && hRight.left > rawX) {
                var evenX = (hLeft.right + hRight.left) / 2
                var eqDelta = Math.abs(rawX - evenX)
                if (eqDelta <= thresh * 1.5) {
                    var eqDist = Math.min(
                        Math.sqrt((rawX - hLeft.cx) * (rawX - hLeft.cx) + (rawY - hLeft.cy) * (rawY - hLeft.cy)),
                        Math.sqrt((rawX - hRight.cx) * (rawX - hRight.cx) + (rawY - hRight.cy) * (rawY - hRight.cy))
                    )
                    xCandidates.push({ snapPos: evenX, delta: eqDelta * 0.5, distance: eqDist, guide: { type: "v", pos: evenX, min: Math.min(myTop, hLeft.top, hRight.top), max: Math.max(myBottom, hLeft.bottom, hRight.bottom) }, isEqualSpacing: true })
                }
            }
        }
        vertNeighbors.sort(function(a, b) { return a.cy - b.cy })
        for (var vi = 0; vi < vertNeighbors.length - 1; vi++) {
            var vTop = vertNeighbors[vi], vBottom = vertNeighbors[vi + 1]
            if (vTop.bottom < rawY && vBottom.top > rawY) {
                var evenY = (vTop.bottom + vBottom.top) / 2
                var eqDeltaY = Math.abs(rawY - evenY)
                if (eqDeltaY <= thresh * 1.5) {
                    var eqDistY = Math.min(
                        Math.sqrt((rawX - vTop.cx) * (rawX - vTop.cx) + (rawY - vTop.cy) * (rawY - vTop.cy)),
                        Math.sqrt((rawX - vBottom.cx) * (rawX - vBottom.cx) + (rawY - vBottom.cy) * (rawY - vBottom.cy))
                    )
                    yCandidates.push({ snapPos: evenY, delta: eqDeltaY * 0.5, distance: eqDistY, guide: { type: "h", pos: evenY, min: Math.min(myLeft, vTop.left, vBottom.left), max: Math.max(myRight, vTop.right, vBottom.right) }, isEqualSpacing: true })
                }
            }
        }
    }

    function scoreCand(c) {
        var penalty = (c.distance > diagMax && !c.isCanvas && !c.isParent) ? (c.distance - diagMax) * 0.05 : 0
        return c.delta + penalty
    }
    xCandidates.sort(function(a, b) { var sa = scoreCand(a), sb = scoreCand(b); return sa !== sb ? sa - sb : a.distance - b.distance })
    yCandidates.sort(function(a, b) { var sa = scoreCand(a), sb = scoreCand(b); return sa !== sb ? sa - sb : a.distance - b.distance })

    var finalX = rawX, finalY = rawY
    var guides = []
    var flags = { centerX: false, centerY: false, thirdLeft: false, thirdRight: false, thirdTop: false, thirdBottom: false }

    if (xCandidates.length > 0) {
        var bestX = xCandidates[0]
        finalX = bestX.snapPos
        guides.push(bestX.guide)
        if (bestX.isCanvas) flags[bestX.canvasId] = true
    }
    if (yCandidates.length > 0) {
        var bestY = yCandidates[0]
        finalY = bestY.snapPos
        guides.push(bestY.guide)
        if (bestY.isCanvas) flags[bestY.canvasId] = true
    }

    var spacings = computeDragSpacing(finalX, finalY, myW, myH, selIds, sW, sH, stateRef, LockGeometry, snapSource)
    return { x: finalX, y: finalY, guides: guides, spacings: spacings, flags: flags }
}
