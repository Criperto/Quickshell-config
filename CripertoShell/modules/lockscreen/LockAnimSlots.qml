pragma Singleton
import QtQuick
import CripertoShell 1.0
import "."
import "widgets"

Item {
    id: animSlots

    // Map: key -> AnimSlot item
    property var slotsByKey: ({})

    property int animTick: 0
    property int runningCount: 0
    readonly property bool hasActiveAnimations: runningCount > 0

    Component {
        id: animSlotComponent
        AnimSlot {}
    }

    function createSlot(slotKey, normCond, resolvedMotion, delayMsVal, scopeId, extraCtxVal) {
        if (animSlots.slotsByKey[slotKey]) return animSlots.slotsByKey[slotKey]
        var slot = animSlotComponent.createObject(animSlots, {
            key: slotKey,
            cond: normCond,
            motion: resolvedMotion,
            delayMs: delayMsVal,
            scopeId: scopeId,
            extraCtx: extraCtxVal || null
        })
        if (slot) {
            animSlots.slotsByKey[slotKey] = slot
        }
        return slot
    }

    readonly property var _reScopedCond: /\b(?:isHovered|isPressed|isWidgetHovered|isWidgetPressed|isPortrait|screenW|screenH|surfaceW|surfaceH|aspectRatio|isFocusedScreen|baseValue)\b/

    function getOrCreateValue(scopeId, condStr, rawMotion, delayMs, extraCtx) {
        var normMotion = (rawMotion || "spring").trim()
        if ((normMotion.startsWith('"') && normMotion.endsWith('"')) || (normMotion.startsWith("'") && normMotion.endsWith("'"))) {
            normMotion = normMotion.slice(1, -1).trim()
        }
        normMotion = normMotion.replace(/\s+/g, "")
        var normCond = (condStr || "").trim()
        var d = parseInt(delayMs) || 0
        var sId = scopeId || "@"
        var isInstScoped = Boolean(extraCtx && _reScopedCond.test(normCond))
        var instKey = isInstScoped
            ? (String(extraCtx.objId || extraCtx.elementId || "") + "@" + String(extraCtx.screenName || ""))
            : ""
        var slotKey = (instKey ? (sId + "#" + instKey) : sId) + "|" + normCond + "|" + normMotion + "|" + d

        var slot = animSlots.slotsByKey[slotKey]
        if (slot) {
            if (isInstScoped && slot.extraCtx !== extraCtx) {
                slot.extraCtx = extraCtx
            }
            return slot.value
        }

        var resolvedMotion = LockExpressionEngine.resolveEasing(normMotion, "anim")
        if (resolvedMotion && resolvedMotion.kind === "spring") {
            resolvedMotion.epsilon = Math.min(0.0015, resolvedMotion.epsilon || 0.0015)
        }
        slot = createSlot(slotKey, normCond, resolvedMotion, d, sId, isInstScoped ? extraCtx : null)
        return slot ? slot.value : 0.0
    }

    function extractFnCalls(str, fnName) {
        if (!str || typeof str !== "string") return []
        var prefix = fnName + "("
        var calls = []
        var idx = 0
        while (idx < str.length) {
            var matchIdx = str.indexOf(prefix, idx)
            if (matchIdx === -1) break
            if (matchIdx > 0 && /[a-zA-Z0-9_]/.test(str[matchIdx - 1])) {
                idx = matchIdx + prefix.length
                continue
            }
            var start = matchIdx + prefix.length
            var depth = 1
            var inQuote = null
            var end = -1
            for (var i = start; i < str.length; i++) {
                var c = str[i]
                if (inQuote) {
                    if (c === inQuote && str[i - 1] !== '\\') inQuote = null
                } else if (c === '"' || c === "'") {
                    inQuote = c
                } else if (c === '(') {
                    depth++
                } else if (c === ')') {
                    depth--
                    if (depth === 0) {
                        end = i
                        break
                    }
                }
            }
            if (end !== -1) {
                var inner = str.slice(start, end).trim()
                calls.push(inner)
                var nested = extractFnCalls(inner, fnName)
                for (var n = 0; n < nested.length; n++) {
                    calls.push(nested[n])
                }
                idx = end + 1
            } else {
                break
            }
        }
        return calls
    }

    function extractAnimCalls(str) {
        return extractFnCalls(str, "anim")
    }

    function extractMorphCalls(str) {
        return extractFnCalls(str, "morph")
    }

    function splitTopLevelArgs(inner) {
        var args = []
        var depth = 0
        var inQuote = null
        var cur = ""
        for (var i = 0; i < inner.length; i++) {
            var c = inner[i]
            if (inQuote) {
                if (c === inQuote && inner[i - 1] !== '\\') inQuote = null
                cur += c
            } else if (c === '"' || c === "'") {
                inQuote = c
                cur += c
            } else if (c === '(') {
                depth++
                cur += c
            } else if (c === ')') {
                depth--
                cur += c
            } else if (depth === 0 && c === ',') {
                args.push(cur.trim())
                cur = ""
            } else {
                cur += c
            }
        }
        if (cur.trim() !== "") {
            args.push(cur.trim())
        }
        return args
    }

    function getScopeIdForObject(obj, objectsMap) {
        if (!obj) return "@"
        if (obj.type === "group" && obj.state && Object.keys(obj.state).length > 0) {
            return obj.id || "@"
        }
        var curGid = obj.groupId
        while (curGid && objectsMap) {
            var grp = objectsMap[curGid]
            if (!grp) break
            if (grp.state && Object.keys(grp.state).length > 0) {
                return grp.id
            }
            curGid = grp.groupId
        }
        return "@"
    }

    function scanPreset(presetOrObjects) {
        if (!presetOrObjects) return
        var objects = []
        if (Array.isArray(presetOrObjects)) {
            objects = presetOrObjects
        } else if (presetOrObjects.objects && Array.isArray(presetOrObjects.objects)) {
            objects = presetOrObjects.objects
        } else {
            return
        }

        var objectsMap = {}
        for (var i = 0; i < objects.length; i++) {
            if (objects[i] && objects[i].id) {
                objectsMap[objects[i].id] = objects[i]
            }
        }

        var foundMap = {}
        for (var j = 0; j < objects.length; j++) {
            var obj = objects[j]
            if (!obj) continue
            var scopeId = getScopeIdForObject(obj, objectsMap)

            var exprStrings = []
            if (obj.expressions && typeof obj.expressions === "object") {
                for (var prop in obj.expressions) {
                    if (typeof obj.expressions[prop] === "string") {
                        exprStrings.push(obj.expressions[prop])
                    }
                }
            }
            if (obj.visibleCondition && typeof obj.visibleCondition === "string") {
                exprStrings.push(obj.visibleCondition)
            }
            if (obj.hitbox && obj.hitbox.enabledWhen && typeof obj.hitbox.enabledWhen === "string") {
                exprStrings.push(obj.hitbox.enabledWhen)
            }

            for (var k = 0; k < exprStrings.length; k++) {
                var sExpr = exprStrings[k]

                // anim(...)
                var calls = extractAnimCalls(sExpr)
                for (var c = 0; c < calls.length; c++) {
                    var parsedArgs = splitTopLevelArgs(calls[c])
                    if (parsedArgs.length === 0) continue
                    var condNorm = parsedArgs[0].trim()
                    var rawMotion = parsedArgs.length > 1 ? parsedArgs[1].trim() : "spring"
                    if ((rawMotion.startsWith('"') && rawMotion.endsWith('"')) || (rawMotion.startsWith("'") && rawMotion.endsWith("'"))) {
                        rawMotion = rawMotion.slice(1, -1).trim()
                    }
                    var normMotion = rawMotion.replace(/\s+/g, "")
                    var delayMsVal = parsedArgs.length > 2 ? (parseInt(parsedArgs[2].trim()) || 0) : 0
                    var slotKey = scopeId + "|" + condNorm + "|" + normMotion + "|" + delayMsVal

                    if (!foundMap[slotKey]) {
                        var resolvedMotion = LockExpressionEngine.resolveEasing(normMotion, "anim")
                        if (resolvedMotion && resolvedMotion.kind === "spring") {
                            resolvedMotion.epsilon = Math.min(0.0015, resolvedMotion.epsilon || 0.0015)
                        }
                        foundMap[slotKey] = {
                            key: slotKey,
                            cond: condNorm,
                            motion: resolvedMotion,
                            delayMs: delayMsVal,
                            scopeId: scopeId
                        }
                    }
                }

                // morph(cond, fromVal, toVal, [motion], [delay])
                var morphCalls = extractMorphCalls(sExpr)
                for (var mc = 0; mc < morphCalls.length; mc++) {
                    var mArgs = splitTopLevelArgs(morphCalls[mc])
                    if (mArgs.length < 3) continue
                    var mCondNorm = mArgs[0].trim()
                    var mRawMotion = mArgs.length > 3 ? mArgs[3].trim() : "spring"
                    if ((mRawMotion.startsWith('"') && mRawMotion.endsWith('"')) || (mRawMotion.startsWith("'") && mRawMotion.endsWith("'"))) {
                        mRawMotion = mRawMotion.slice(1, -1).trim()
                    }
                    var mNormMotion = mRawMotion.replace(/\s+/g, "")
                    var mDelayMsVal = mArgs.length > 4 ? (parseInt(mArgs[4].trim()) || 0) : 0
                    var mSlotKey = scopeId + "|" + mCondNorm + "|" + mNormMotion + "|" + mDelayMsVal

                    if (!foundMap[mSlotKey]) {
                        var mResolvedMotion = LockExpressionEngine.resolveEasing(mNormMotion, "anim")
                        if (mResolvedMotion && mResolvedMotion.kind === "spring") {
                            mResolvedMotion.epsilon = Math.min(0.0015, mResolvedMotion.epsilon || 0.0015)
                        }
                        foundMap[mSlotKey] = {
                            key: mSlotKey,
                            cond: mCondNorm,
                            motion: mResolvedMotion,
                            delayMs: mDelayMsVal,
                            scopeId: scopeId
                        }
                    }
                }
            }
        }

        for (var oldKey in animSlots.slotsByKey) {
            if (!foundMap[oldKey]) {
                var oldSlot = animSlots.slotsByKey[oldKey]
                if (oldSlot) oldSlot.destroy()
                delete animSlots.slotsByKey[oldKey]
            }
        }

        for (var kKey in foundMap) {
            var desc = foundMap[kKey]
            createSlot(desc.key, desc.cond, desc.motion, desc.delayMs, desc.scopeId)
        }
    }

    Component.onCompleted: {
        var st = (typeof LockEnv !== "undefined") ? LockEnv.activeStateRef : null
        if (st && st.objects && st.objects.length > 0) {
            scanPreset(st.objects)
        }
    }
}
