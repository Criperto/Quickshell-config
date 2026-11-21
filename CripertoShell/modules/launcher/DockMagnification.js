.pragma library

function calcContentLen(nItems, showSep, iconSz, sp) {
    var n = Math.max(1, nItems)
    var pad = Math.max(4, Math.round(sp * 0.5))
    var sep = Math.max(2, Math.round(sp * 0.5))
    var base = n * (iconSz + 8) + Math.max(0, n - 1) * sp + pad * 2
    if (showSep) base += sep + sp
    return base
}

function computeFitMetrics(nItems, showSep, availLen, prefIcon, prefSp, minIcon) {
    var n = Math.max(1, nItems)
    var effMinIcon = Math.min(prefIcon, minIcon)
    var minSp = Math.min(prefSp, 2)
    if (calcContentLen(n, showSep, prefIcon, prefSp) <= availLen) {
        return { iconSize: prefIcon, iconSpacing: prefSp, overflows: false }
    }
    var lenAtMin = calcContentLen(n, showSep, effMinIcon, minSp)
    if (lenAtMin >= availLen) {
        return { iconSize: effMinIcon, iconSpacing: minSp, overflows: lenAtMin > availLen }
    }
    var iconSpan = Math.max(0, prefIcon - effMinIcon)
    var spSpan = Math.max(0, prefSp - minSp)
    var steps = Math.max(1, iconSpan + spSpan)
    var lo = 0
    var hi = steps
    var bestIc = effMinIcon
    var bestSp = minSp
    while (lo <= hi) {
        var mid = (lo + hi) >> 1
        var ratio = mid / steps
        var ic = effMinIcon + Math.floor(ratio * iconSpan)
        var sp = minSp + Math.floor(ratio * spSpan)
        if (calcContentLen(n, showSep, ic, sp) <= availLen) {
            bestIc = ic
            bestSp = sp
            lo = mid + 1
        } else {
            hi = mid - 1
        }
    }
    return { iconSize: bestIc, iconSpacing: bestSp, overflows: false }
}

function computeMagData(params) {
    var items = params.items || []
    var n = items.length
    if (n === 0) return { scales: [], centers: [], totalExpansion: 0, w0: [] }

    var isHoriz = params.isHorizontal
    var baseSz = params.effectiveIconSize + 8
    var sp = params.effectiveIconSpacing
    var spread = Math.max(1.0, params.macosSpread)
    var maxScale = Math.max(1.1, params.macosScale)
    var prog = params.magHoverProgress

    var w0 = new Array(n)
    var restCenters = new Array(n)
    var curRest = 0
    for (var i = 0; i < n; i++) {
        var it = items[i]
        var sz = it.isSeparator
            ? (params.showSep ? params.sepSize : 0)
            : baseSz
        w0[i] = sz
        restCenters[i] = curRest + sz / 2
        curRest += sz + sp
    }
    var totalRestLen = curRest > 0 ? (curRest - sp) : 0

    if (prog <= 0.001 || !params.macosAnimation) {
        var flatScales = new Array(n)
        var flatCenters = new Array(n)
        for (var f = 0; f < n; f++) {
            flatScales[f] = 1.0
            flatCenters[f] = restCenters[f]
        }
        return { scales: flatScales, centers: flatCenters, totalExpansion: 0, w0: w0 }
    }

    var maxAxisCardLen = isHoriz ? params.maxHorizontalLen : params.maxVerticalLen
    var cardBaseLen = Math.min(maxAxisCardLen, Math.max(params.baseThick, params.animLen > 0 ? params.animLen : params.dynLen))
    var startInCard = params.isOverflowingFloor
        ? (params.pad - params.animatedScrollOffset)
        : Math.max(params.pad, (cardBaseLen - totalRestLen) / 2)

    var pitch = baseSz + sp
    var radius = spread * pitch
    var deltaMax = (maxScale - 1.0) * prog

    var u = (params.mouseCoordFromCenter + cardBaseLen / 2) - startInCard

    var scales = new Array(n)
    var deltaW = new Array(n)
    var totalExp = 0

    for (var j = 0; j < n; j++) {
        if (items[j].isSeparator) {
            scales[j] = 1.0
            deltaW[j] = 0
            continue
        }
        var dist = Math.abs(u - restCenters[j])
        if (dist >= radius) {
            scales[j] = 1.0
            deltaW[j] = 0
        } else {
            var cosFactor = (1.0 + Math.cos((dist / radius) * Math.PI)) * 0.5
            var s = 1.0 + deltaMax * cosFactor
            scales[j] = s
            var dw = (s - 1.0) * w0[j]
            deltaW[j] = dw
            totalExp += dw
        }
    }

    var maxCardExpand = Math.max(0, maxAxisCardLen - cardBaseLen)
    var appliedTotalExp = Math.min(totalExp, maxCardExpand)
    var expScale = (totalExp > 0.001) ? (appliedTotalExp / totalExp) : 1.0

    var centers = new Array(n)
    var cumE = 0
    var halfTotalExp = appliedTotalExp / 2
    for (var k = 0; k < n; k++) {
        var effDw = deltaW[k] * expScale
        centers[k] = restCenters[k] + cumE + effDw / 2 - halfTotalExp
        cumE += effDw
    }

    return { scales: scales, centers: centers, totalExpansion: appliedTotalExp, w0: w0 }
}
