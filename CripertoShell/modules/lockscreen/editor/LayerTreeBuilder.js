.pragma library

function _matchesScreenFilter(targetScreen, filter, screenMeta) {
    if (filter === "all") return true
    var ts = targetScreen ?? "all"
    if (ts === "all" || ts === filter) return true
    if (screenMeta) {
        if (ts === "primary" && screenMeta.isPrimary) return true
        if (ts === "secondary" && screenMeta.isSecondary) return true
        if (ts === "portrait" && screenMeta.isPortrait) return true
        if (ts === "landscape" && screenMeta.isLandscape) return true
    }
    return false
}

function buildLayerTree(rawObjects, filterScreen, i18n, screenMeta) {
    var raw = rawObjects ? rawObjects.slice() : []
    var filter = filterScreen ?? "all"

    var groupChildrenMap = {}
    var isChildOfGroup = {}
    var maskChildrenMap = {}
    var isTargetOfMask = {}
    var idToObj = {}

    for (var i = 0; i < raw.length; i++) {
        var o = raw[i]
        if (!o || !o.id) continue
        idToObj[o.id] = o
        if (o.groupId) {
            if (!groupChildrenMap[o.groupId]) groupChildrenMap[o.groupId] = []
            groupChildrenMap[o.groupId].push(o)
            isChildOfGroup[o.id] = true
        }
        if (o.isMask) {
            if (_matchesScreenFilter(o.targetScreen, filter, screenMeta)) {
                var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                maskChildrenMap[o.id] = targets
                for (var t = 0; t < targets.length; t++) {
                    isTargetOfMask[targets[t]] = true
                }
            }
        }
    }

    var treeList = []

    function addMaskHeaderAndChildren(maskItem, indent, parentGroupId, isInsideGroupLast, hasGroupContinuation, ancestorContinuations) {
        if (!_matchesScreenFilter(maskItem.targetScreen, filter, screenMeta)) return

        var isCollapsed = !!maskItem.maskCollapsed
        var targetIds = maskChildrenMap[maskItem.id] || []
        var targets = []
        for (var k = 0; k < targetIds.length; k++) {
            if (idToObj[targetIds[k]]) {
                var tObj = idToObj[targetIds[k]]
                if (_matchesScreenFilter(tObj.targetScreen, filter, screenMeta)) {
                    targets.push(tObj)
                }
            }
        }

        var hasChildrenBelow = (!isCollapsed && targets.length > 0)
        treeList.push({
            data: maskItem,
            treeType: "mask_header",
            treeIndent: indent,
            isCollapsed: isCollapsed,
            childrenCount: targets.length,
            parentGroupId: parentGroupId,
            isInsideGroup: !!parentGroupId,
            isInsideGroupLast: isInsideGroupLast && !hasChildrenBelow,
            hasGroupContinuation: hasGroupContinuation || hasChildrenBelow,
            ancestorContinuations: ancestorContinuations || []
        })

        if (!isCollapsed) {
            for (var m = 0; m < targets.length; m++) {
                var targetObj = targets[m]
                var isLastChildOfMask = (m === targets.length - 1)
                var maskContinuations = (ancestorContinuations || []).concat([!isLastChildOfMask])
                if (targetObj.type === "group") {
                    addGroupAndChildren(targetObj, indent + 1, parentGroupId, isLastChildOfMask, !isLastChildOfMask, maskContinuations)
                } else {
                    treeList.push({
                        data: targetObj,
                        treeType: "mask_child",
                        treeIndent: indent + 1,
                        parentMaskId: maskItem.id,
                        parentMaskName: maskItem.name || (i18n ? i18n.t("lockscreen.editor.layers_panel.mask_badge", "Mask") : "Mask"),
                        isFirstMaskChild: (m === 0),
                        isLastMaskChild: isLastChildOfMask,
                        parentGroupId: parentGroupId,
                        isInsideGroup: !!parentGroupId,
                        isInsideGroupLast: isInsideGroupLast && isLastChildOfMask,
                        hasGroupContinuation: hasGroupContinuation || !isLastChildOfMask,
                        ancestorContinuations: maskContinuations
                    })
                }
            }
        }
    }

    function addGroupAndChildren(groupItem, indent, parentGroupId, isInsideGroupLast, hasGroupContinuation, ancestorContinuations) {
        if (filter !== "all") {
            var gts = groupItem.targetScreen ?? "all"
            if (gts !== "all" && gts !== filter) return
        }
        var isGrpCollapsed = !!groupItem.collapsed
        var grpChildren = groupChildrenMap[groupItem.id] || []
        grpChildren.sort(function(a, b) { return (b.zIndex ?? 0) - (a.zIndex ?? 0) })

        var hasChildrenBelow = (!isGrpCollapsed && grpChildren.length > 0)
        treeList.push({
            data: groupItem,
            treeType: "group_header",
            treeIndent: indent,
            isCollapsed: isGrpCollapsed,
            childrenCount: grpChildren.length,
            childrenIds: grpChildren.map(function(c) { return c.id }),
            parentGroupId: parentGroupId,
            isInsideGroup: !!parentGroupId,
            isInsideGroupLast: isInsideGroupLast && !hasChildrenBelow,
            hasGroupContinuation: hasGroupContinuation || hasChildrenBelow,
            ancestorContinuations: ancestorContinuations || []
        })

        if (!isGrpCollapsed) {
            var grpEntries = []
            for (var c = 0; c < grpChildren.length; c++) {
                var child = grpChildren[c]
                if (!child || !child.id) continue
                if (!_matchesScreenFilter(child.targetScreen, filter, screenMeta)) continue
                if (child.type === "group") {
                    grpEntries.push({ type: "group", item: child })
                } else if (child.isMask) {
                    var tIds = child.maskTargetIds || (child.maskTargetId ? [child.maskTargetId] : [])
                    var maskTargets = []
                    for (var ti = 0; ti < tIds.length; ti++) {
                        var tObj = idToObj[tIds[ti]]
                        if (tObj) {
                            if (_matchesScreenFilter(tObj.targetScreen, filter, screenMeta)) {
                                maskTargets.push(tObj)
                            }
                        }
                    }
                    grpEntries.push({
                        type: "mask",
                        maskItem: child,
                        targets: maskTargets,
                        isCollapsed: !!child.maskCollapsed
                    })
                } else if (!isTargetOfMask[child.id]) {
                    grpEntries.push({ type: "normal", item: child })
                }
            }

            for (var e = 0; e < grpEntries.length; e++) {
                var entry = grpEntries[e]
                var hasMoreEntriesAfter = (e < grpEntries.length - 1)
                var isChildLast = !hasMoreEntriesAfter
                var nextAncestorContinuations = (ancestorContinuations || []).concat([hasMoreEntriesAfter])

                if (entry.type === "group") {
                    addGroupAndChildren(entry.item, indent + 1, groupItem.id, isChildLast, hasMoreEntriesAfter, nextAncestorContinuations)
                } else if (entry.type === "mask") {
                    addMaskHeaderAndChildren(entry.maskItem, indent + 1, groupItem.id, isChildLast, hasMoreEntriesAfter, nextAncestorContinuations)
                } else {
                    treeList.push({
                        data: entry.item,
                        treeType: "group_child",
                        treeIndent: indent + 1,
                        parentGroupId: groupItem.id,
                        isInsideGroup: true,
                        isInsideGroupLast: isChildLast,
                        hasGroupContinuation: hasMoreEntriesAfter,
                        ancestorContinuations: nextAncestorContinuations
                    })
                }
            }
        }
    }

    var reversed = raw.slice().reverse()
    for (var j = 0; j < reversed.length; j++) {
        var item = reversed[j]
        if (!item || !item.id) continue
        if (isChildOfGroup[item.id]) continue
        if (isTargetOfMask[item.id]) continue

        if (item.type === "group") {
            addGroupAndChildren(item, 0, null, false, false, [])
        } else if (item.isMask) {
            addMaskHeaderAndChildren(item, 0, null, false, false, [])
        } else {
            if (!_matchesScreenFilter(item.targetScreen, filter, screenMeta)) continue
            treeList.push({
                data: item,
                treeType: "root",
                treeIndent: 0,
                parentGroupId: null,
                isInsideGroup: false,
                isInsideGroupLast: false,
                hasGroupContinuation: false,
                ancestorContinuations: []
            })
        }
    }

    return treeList
}
