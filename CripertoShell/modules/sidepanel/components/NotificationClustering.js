.pragma library

function normalizeText(str) {
    if (!str) return ""
    var s = String(str).toLowerCase().trim()
    s = s.normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    s = s.replace(/\b\d+([:.]\d+)*\b/g, " ")
    s = s.replace(/[^\w\s]/g, " ")
    s = s.replace(/\s+/g, " ").trim()
    return s
}

function tokenize(str) {
    var norm = normalizeText(str)
    if (!norm) return []
    var words = norm.split(" ")
    var tokens = []
    for (var i = 0; i < words.length; i++) {
        var w = words[i]
        if (w.length >= 2 && tokens.indexOf(w) === -1) {
            tokens.push(w)
        }
    }
    return tokens
}

function jaccard(tokensA, tokensB) {
    if (tokensA.length === 0 && tokensB.length === 0) return 1.0
    if (tokensA.length === 0 || tokensB.length === 0) return 0.0
    var intersection = 0
    for (var i = 0; i < tokensA.length; i++) {
        if (tokensB.indexOf(tokensA[i]) !== -1) intersection++
    }
    var union = tokensA.length + tokensB.length - intersection
    return union > 0 ? (intersection / union) : 0.0
}

function shouldGroup(a, b) {
    if (!a || !b) return false
    if (a.notifId === b.notifId) return false

    // Las barras de progreso activas no se compactan
    if ((a.progressValue !== undefined && a.progressValue !== null && a.progressValue >= 0) ||
        (b.progressValue !== undefined && b.progressValue !== null && b.progressValue >= 0)) {
        return false
    }

    var appA = (a.appName || "").trim().toLowerCase()
    var appB = (b.appName || "").trim().toLowerCase()
    var iconA = (a.appIcon || "").trim().toLowerCase()
    var iconB = (b.appIcon || "").trim().toLowerCase()

    var sameApp = false
    if (appA !== "" && appB !== "") {
        sameApp = (appA === appB)
    } else if (iconA !== "" && iconB !== "") {
        sameApp = (iconA === iconB)
    } else if (appA === "" && appB === "") {
        sameApp = true
    }

    if (!sameApp) return false

    var isGeneric = (appA === "sistema" || appA === "system" || appA === "notify-send" ||
                     appA === "quickshell" || appA === "" || appA === "unknown")

    var normSumA = normalizeText(a.summary)
    var normSumB = normalizeText(b.summary)
    var normBodyA = normalizeText(a.bodyPlain)
    var normBodyB = normalizeText(b.bodyPlain)

    // Regla 1: Coincidencia exacta de resumen
    if (normSumA !== "" && normSumA === normSumB) {
        return true
    }

    // Regla 2: Ambos sin resumen pero cuerpo idéntico
    if (normSumA === "" && normSumB === "" && normBodyA !== "" && normBodyA === normBodyB) {
        return true
    }

    // Regla 3: Similitud Jaccard alta en el resumen (plantilla de mensaje)
    var tokSumA = tokenize(a.summary)
    var tokSumB = tokenize(b.summary)
    var sumSim = jaccard(tokSumA, tokSumB)
    if (sumSim >= 0.60) {
        return true
    }

    // Regla 4: Similitud compartida de resumen y cuerpo
    var tokBodyA = tokenize(a.bodyPlain)
    var tokBodyB = tokenize(b.bodyPlain)
    var bodySim = jaccard(tokBodyA, tokBodyB)
    if (sumSim >= 0.35 && bodySim >= 0.50) {
        return true
    }

    // Regla 5: Apps dedicadas no genéricas (Telegram, Discord, Slack, etc.)
    if (!isGeneric) {
        if (sumSim >= 0.30 || bodySim >= 0.40) {
            return true
        }
        if (normSumA === "" && normSumB === "") {
            return true
        }
    }

    return false
}

function computeGroupKey(n, fallbackIndex) {
    var app = (n.appName || n.appIcon || "generic").trim().toLowerCase()
    var normSum = normalizeText(n.summary)
    if (normSum !== "") {
        return app + "::" + normSum
    }
    var normBody = normalizeText(n.bodyPlain)
    if (normBody !== "") {
        return app + "::body_" + normBody.substring(0, 24).replace(/\s+/g, "_")
    }
    return app + "::item_" + (n.notifId !== undefined ? n.notifId : fallbackIndex)
}

function buildGroupedEntries(rawModel, activeExpandedGroupKey) {
    var rawCount = rawModel ? rawModel.count : 0
    if (rawCount === 0) {
        return {
            entries: [],
            indexCache: ({}),
            keepExpandedKey: ""
        }
    }

    var clusters = []
    for (var i = 0; i < rawCount; i++) {
        var n = rawModel.get(i)
        if (!n) continue

        var hasProgress = (n.progressValue !== undefined && n.progressValue !== null && n.progressValue >= 0)
        var merged = false

        if (!hasProgress) {
            for (var c = 0; c < clusters.length; c++) {
                var cl = clusters[c]
                if (cl.hasProgress) continue
                if (shouldGroup(n, cl.leader)) {
                    cl.items.push(n)
                    if (n.urgency === 2) cl.maxUrgency = 2
                    merged = true
                    break
                }
            }
        }

        if (!merged) {
            var gKey = hasProgress
                ? ("progress_" + n.notifId)
                : computeGroupKey(n, clusters.length)

            clusters.push({
                groupKey: gKey,
                hasProgress: hasProgress,
                leader: n,
                maxUrgency: (n.urgency !== undefined && n.urgency !== null) ? n.urgency : 1,
                items: [n]
            })
        }
    }

    var newEntries = []
    var newIndexCache = {}

    for (var k = 0; k < clusters.length; k++) {
        var clr = clusters[k]
        var leader = clr.leader
        var count = clr.items.length
        var isGrp = count > 1

        var serializedItems = []
        var nidList = []
        for (var m = 0; m < count; m++) {
            var it = clr.items[m]
            nidList.push(it.notifId)
            newIndexCache[it.notifId] = k
            serializedItems.push({
                "notifId": it.notifId,
                "appName": it.appName || "",
                "appIcon": it.appIcon || "",
                "summary": it.summary || "",
                "bodyRaw": it.bodyRaw || "",
                "bodyPlain": it.bodyPlain || "",
                "urgency": (it.urgency !== undefined && it.urgency !== null) ? it.urgency : 1,
                "imgSrc": it.imgSrc || "",
                "progressValue": (it.progressValue !== undefined && it.progressValue !== null) ? it.progressValue : -1,
                "defaultIdentifier": it.defaultIdentifier || "",
                "actionButtons": it.actionButtons || "[]",
                "timestamp": it.timestamp || ""
            })
        }

        newEntries.push({
            "groupKey": clr.groupKey,
            "isGroup": isGrp,
            "count": count,
            "latestNotifId": leader.notifId,
            "appName": leader.appName || "",
            "appIcon": leader.appIcon || "",
            "summary": leader.summary || "",
            "bodyRaw": leader.bodyRaw || "",
            "bodyPlain": leader.bodyPlain || "",
            "urgency": clr.maxUrgency,
            "imgSrc": leader.imgSrc || "",
            "progressValue": (leader.progressValue !== undefined && leader.progressValue !== null) ? leader.progressValue : -1,
            "defaultIdentifier": leader.defaultIdentifier || "",
            "actionButtons": leader.actionButtons || "[]",
            "timestamp": leader.timestamp || "",
            "itemsJson": JSON.stringify(serializedItems),
            "nidListJson": JSON.stringify(nidList)
        })
    }

    var keepExpandedKey = activeExpandedGroupKey || ""
    if (keepExpandedKey !== "") {
        var groupStillExists = false
        for (var e = 0; e < newEntries.length; e++) {
            if (newEntries[e].groupKey === keepExpandedKey && newEntries[e].count > 1) {
                groupStillExists = true
                break
            }
        }
        if (!groupStillExists) {
            keepExpandedKey = ""
        }
    }

    return {
        entries: newEntries,
        indexCache: newIndexCache,
        keepExpandedKey: keepExpandedKey
    }
}

function _applyInPlaceUpdates(groupedNotifModel, newEntries) {
    for (var j = 0; j < newEntries.length; j++) {
        var cur = groupedNotifModel.get(j)
        var nxt = newEntries[j]
        for (var key in nxt) {
            if (cur[key] !== nxt[key]) {
                groupedNotifModel.setProperty(j, key, nxt[key])
            }
        }
    }
}

function _allKeysMatch(groupedNotifModel, newEntries) {
    for (var i = 0; i < newEntries.length; i++) {
        if (groupedNotifModel.get(i).groupKey !== newEntries[i].groupKey) {
            return false
        }
    }
    return true
}

function syncGroupedModel(groupedNotifModel, newEntries) {
    if (newEntries.length === 0) {
        groupedNotifModel.clear()
        return
    }

    if (groupedNotifModel.count === newEntries.length && _allKeysMatch(groupedNotifModel, newEntries)) {
        _applyInPlaceUpdates(groupedNotifModel, newEntries)
        return
    }

    // Si solo se eliminaron elementos, remover con groupedNotifModel.remove() para permitir animación removeDisplaced
    if (groupedNotifModel.count > newEntries.length && newEntries.length > 0) {
        var newKeyMap = {}
        for (var m = 0; m < newEntries.length; m++) {
            newKeyMap[newEntries[m].groupKey] = true
        }
        for (var r = groupedNotifModel.count - 1; r >= 0; r--) {
            if (!newKeyMap[groupedNotifModel.get(r).groupKey]) {
                groupedNotifModel.remove(r, 1)
            }
        }
        if (groupedNotifModel.count === newEntries.length && _allKeysMatch(groupedNotifModel, newEntries)) {
            _applyInPlaceUpdates(groupedNotifModel, newEntries)
            return
        }
    }

    groupedNotifModel.clear()
    for (var k = 0; k < newEntries.length; k++) {
        groupedNotifModel.append(newEntries[k])
    }
}
