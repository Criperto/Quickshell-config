pragma Singleton
import QtQuick
import CripertoShell 1.0
import "."
import "widgets"
import "LockExprCore.js" as LockExprCore

Item {
    id: animSlots

    // Map: key -> AnimSlot item
    readonly property var slotsByKey: ({})

    property int animTick: 0
    property int runningCount: 0
    readonly property bool hasActiveAnimations: runningCount > 0
    property int slotsRevision: 0

    Component {
        id: animSlotComponent
        AnimSlot {}
    }

    // Estado interno mutable almacenado fuera de propiedades QML con señal NOTIFY
    // para no disparar re-evaluaciones ni binding loops al encolar slots perezosos.
    readonly property var _internal: ({
        ctxByKey: {},
        pendingLazy: {},
        lazyFlushScheduled: false,
        slotsRevPending: false
    })

    function _bumpSlotsRevision() {
        animSlots._internal.slotsRevPending = false
        animSlots.slotsRevision++
    }

    function _scheduleSlotsRevisionBump() {
        if (!animSlots._internal.slotsRevPending) {
            animSlots._internal.slotsRevPending = true
            Qt.callLater(animSlots._bumpSlotsRevision)
        }
    }

    function _flushLazySlots() {
        animSlots._internal.lazyFlushScheduled = false
        var pending = animSlots._internal.pendingLazy
        var keys = Object.keys(pending)
        if (keys.length === 0) return
        animSlots._internal.pendingLazy = ({})
        var createdAny = false
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            var entry = pending[k]
            if (!entry || animSlots.slotsByKey[k]) continue
            var resolvedMotion = LockExpressionEngine.resolveEasing(entry.normMotion, "anim")
            if (resolvedMotion && resolvedMotion.kind === "spring") {
                resolvedMotion.epsilon = Math.min(0.0015, resolvedMotion.epsilon || 0.0015)
            }
            if (createSlot(k, entry.cond, resolvedMotion, entry.delayMs, entry.scopeId, entry.scopedSnap)) {
                createdAny = true
            }
        }
        if (createdAny) {
            animSlots.slotsRevision++
        }
    }

    function _scheduleLazySlot(slotKey, normCond, normMotion, delayMsVal, scopeId, scopedSnap) {
        if (!animSlots._internal.pendingLazy[slotKey]) {
            animSlots._internal.pendingLazy[slotKey] = {
                cond: normCond,
                normMotion: normMotion,
                delayMs: delayMsVal,
                scopeId: scopeId,
                scopedSnap: scopedSnap
            }
        }
        if (!animSlots._internal.lazyFlushScheduled) {
            animSlots._internal.lazyFlushScheduled = true
            Qt.callLater(animSlots._flushLazySlots)
        }
    }

    function _normalizeCond(condStr) {
        return LockExprCore.normalizeConditionStr(condStr)
    }

    function _normalizeMotion(rawMotion) {
        return LockExprCore.normalizeMotionStr(rawMotion)
    }

    function _buildSlotKey(scopeId, condNorm, normMotion, delayMsVal, extraCtx) {
        var sId = scopeId || "@"
        var isInstScoped = Boolean(extraCtx && _reScopedCond.test(condNorm))
        var instKey = isInstScoped
            ? (String(extraCtx.objId || extraCtx.elementId || extraCtx.stableObjId || "") + "@" + String(extraCtx.screenName || ""))
            : ""
        var d = parseInt(delayMsVal) || 0
        return (instKey ? (sId + "#" + instKey) : sId) + "|" + condNorm + "|" + normMotion + "|" + d
    }

    function _cloneCtx(ctx) {
        if (!ctx) return null
        var snap = {}
        var keys = Object.keys(ctx)
        for (var i = 0; i < keys.length; ++i) {
            var k = keys[i]
            var v = ctx[k]
            if (typeof v !== "function" && v !== undefined) snap[k] = v
        }
        return snap
    }

    function _sameCtx(a, b) {
        if (a === b) return true
        if (!a || !b) return false
        var ka = Object.keys(a)
        for (var i = 0; i < ka.length; ++i) {
            var k = ka[i]
            if (a[k] !== b[k]) return false
        }
        var kb = Object.keys(b)
        for (var j = 0; j < kb.length; ++j) {
            var k2 = kb[j]
            var v2 = b[k2]
            if (typeof v2 !== "function" && v2 !== undefined && a[k2] !== v2) return false
        }
        return true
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
            animSlots._internal.ctxByKey[slotKey] = extraCtxVal || null
        }
        return slot
    }

    readonly property var _reScopedCond: /\b(?:isHovered|isPressed|isWidgetHovered|isWidgetPressed|isPortrait|screenW|screenH|surfaceW|surfaceH|aspectRatio|isFocusedScreen|baseValue)\b/

    function getOrCreateValue(scopeId, condStr, rawMotion, delayMs, extraCtx) {
        var normMotion = _normalizeMotion(rawMotion)
        var normCond = _normalizeCond(condStr)
        if (!normCond) return undefined
        var d = parseInt(delayMs) || 0
        var sId = scopeId || "@"
        var isInstScoped = Boolean(extraCtx && _reScopedCond.test(normCond))
        var slotKey = _buildSlotKey(sId, normCond, normMotion, d, extraCtx)

        var slot = animSlots.slotsByKey[slotKey]
        if (slot) {
            if (isInstScoped && !_sameCtx(animSlots._internal.ctxByKey[slotKey], extraCtx)) {
                animSlots._internal.ctxByKey[slotKey] = _cloneCtx(extraCtx)
                var capturedSlot = slot
                var capturedKey = slotKey
                Qt.callLater(function() {
                    if (capturedSlot && animSlots && animSlots.slotsByKey[capturedKey] === capturedSlot) {
                        capturedSlot.extraCtx = animSlots._internal.ctxByKey[capturedKey] || null
                    }
                })
            }
            return slot.value
        }

        // Suscribirse a slotsRevision únicamente mientras el slot se materializa fuera del binding
        // para evitar llamar component.createObject() síncronamente dentro de una evaluación QML.
        var _sr = animSlots.slotsRevision
        var scopedSnap = isInstScoped ? _cloneCtx(extraCtx) : null
        _scheduleLazySlot(slotKey, normCond, normMotion, d, sId, scopedSnap)
        return undefined
    }

    function extractFnCalls(str, fnName) {
        return LockExprCore.extractFnCalls(str, fnName)
    }

    function extractAnimCalls(str) {
        return LockExprCore.extractFnCalls(str, "anim")
    }

    function extractMorphCalls(str) {
        return LockExprCore.extractFnCalls(str, "morph")
    }

    function splitTopLevelArgs(inner) {
        return LockExprCore.splitTopLevelArgs(inner)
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

    function extractSlotDescriptors(exprStr) {
        return LockExprCore.extractSlotDescriptors(exprStr)
    }

    function _lookupSlotForDesc(desc, scopeId, ctxStub) {
        if (!desc || !desc.cond) return null
        var slotKey = _buildSlotKey(scopeId, desc.cond, desc.normMotion, desc.delayMs, ctxStub)
        return animSlots.slotsByKey[slotKey] || null
    }

    function areDescsAnimating(descs, scopeId, objId, screenName) {
        var _sr = animSlots.slotsRevision
        if (!descs || descs.length === 0) return false
        var ctxStub = { objId: objId || "", screenName: screenName || "" }
        for (var i = 0; i < descs.length; i++) {
            var slot = _lookupSlotForDesc(descs[i], scopeId, ctxStub)
            if (slot && slot.running) return true
        }
        return false
    }

    function areDescsSpringAnimating(descs, scopeId, objId, screenName) {
        var _sr = animSlots.slotsRevision
        if (!descs || descs.length === 0) return false
        var ctxStub = { objId: objId || "", screenName: screenName || "" }
        for (var i = 0; i < descs.length; i++) {
            var slot = _lookupSlotForDesc(descs[i], scopeId, ctxStub)
            if (slot && slot.isSpring && slot.running) return true
        }
        return false
    }

    function descsTick(descs, scopeId, objId, screenName) {
        var _sr = animSlots.slotsRevision
        if (!descs || descs.length === 0) return 0
        var ctxStub = { objId: objId || "", screenName: screenName || "" }
        var acc = 0
        for (var i = 0; i < descs.length; i++) {
            var slot = _lookupSlotForDesc(descs[i], scopeId, ctxStub)
            if (slot) acc += slot.slotTick
        }
        return acc
    }

    function _registerScanDesc(foundMap, scopeId, desc) {
        if (!desc || !desc.cond || _reScopedCond.test(desc.cond)) return
        var slotKey = _buildSlotKey(scopeId, desc.cond, desc.normMotion, desc.delayMs, null)

        if (!foundMap[slotKey]) {
            var resolvedMotion = LockExpressionEngine.resolveEasing(desc.normMotion, "anim")
            if (resolvedMotion && resolvedMotion.kind === "spring") {
                resolvedMotion.epsilon = Math.min(0.0015, resolvedMotion.epsilon || 0.0015)
            }
            foundMap[slotKey] = {
                key: slotKey,
                cond: desc.cond,
                motion: resolvedMotion,
                delayMs: desc.delayMs,
                scopeId: scopeId
            }
        }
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
                var descs = extractSlotDescriptors(exprStrings[k])
                for (var d = 0; d < descs.length; d++) {
                    _registerScanDesc(foundMap, scopeId, descs[d])
                }
            }
        }

        var removedAny = false
        for (var oldKey in animSlots.slotsByKey) {
            if (!foundMap[oldKey]) {
                var oldSlot = animSlots.slotsByKey[oldKey]
                if (oldSlot) oldSlot.destroy()
                delete animSlots.slotsByKey[oldKey]
                delete animSlots._internal.ctxByKey[oldKey]
                removedAny = true
            }
        }
        var changed = removedAny
        for (var kKey in foundMap) {
            var desc = foundMap[kKey]
            var existed = Boolean(animSlots.slotsByKey[desc.key])
            if (createSlot(desc.key, desc.cond, desc.motion, desc.delayMs, desc.scopeId) && !existed) {
                changed = true
            }
        }
        if (changed) {
            animSlots._scheduleSlotsRevisionBump()
        }
    }

    Component.onCompleted: {
        var st = (typeof LockEnv !== "undefined") ? LockEnv.activeStateRef : null
        if (st && st.objects && st.objects.length > 0) {
            scanPreset(st.objects)
        }
    }
}
