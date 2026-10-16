pragma Singleton
import QtQuick
import "."
import "widgets"

Item {
    id: animSlots

    // Map: key -> AnimSlot item
    property var slotsByKey: ({})

    // List of unique descriptors: [ { key, cond, motion, delayMs, scopeId }, ... ]
    property var descriptors: []

    property int animTick: 0
    property int runningCount: 0
    readonly property bool hasActiveAnimations: runningCount > 0

    Repeater {
        model: animSlots.descriptors
        delegate: AnimSlot {
            required property var modelData
            key: modelData.key
            cond: modelData.cond
            motion: modelData.motion
            delayMs: modelData.delayMs
            scopeId: modelData.scopeId

            Component.onCompleted: {
                var copy = Object.assign({}, animSlots.slotsByKey)
                copy[key] = this
                animSlots.slotsByKey = copy
            }
            Component.onDestruction: {
                var copy = Object.assign({}, animSlots.slotsByKey)
                delete copy[key]
                animSlots.slotsByKey = copy
            }
        }
    }

    function extractAnimCalls(str) {
        if (!str || typeof str !== "string") return []
        var calls = []
        var idx = 0
        while (idx < str.length) {
            var matchIdx = str.indexOf("anim(", idx)
            if (matchIdx === -1) break
            if (matchIdx > 0 && /[a-zA-Z0-9_]/.test(str[matchIdx - 1])) {
                idx = matchIdx + 5
                continue
            }
            var start = matchIdx + 5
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
                idx = end + 1
            } else {
                break
            }
        }
        return calls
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
                var calls = extractAnimCalls(exprStrings[k])
                for (var c = 0; c < calls.length; c++) {
                    var parsedArgs = splitTopLevelArgs(calls[c])
                    if (parsedArgs.length === 0) continue
                    var condNorm = parsedArgs[0].trim()
                    var rawMotion = parsedArgs.length > 1 ? parsedArgs[1].trim() : "spring"
                    if ((rawMotion.startsWith('"') && rawMotion.endsWith('"')) || (rawMotion.startsWith("'") && rawMotion.endsWith("'"))) {
                        rawMotion = rawMotion.slice(1, -1).trim()
                    }
                    var delayMsVal = parsedArgs.length > 2 ? (parseInt(parsedArgs[2].trim()) || 0) : 0
                    var slotKey = scopeId + "|" + condNorm + "|" + rawMotion + "|" + delayMsVal

                    if (!foundMap[slotKey]) {
                        var resolvedMotion = LockExpressionEngine.resolveEasing(rawMotion, "anim")
                        foundMap[slotKey] = {
                            key: slotKey,
                            cond: condNorm,
                            motion: resolvedMotion,
                            delayMs: delayMsVal,
                            scopeId: scopeId
                        }
                    }
                }
            }
        }

        var newDescriptors = []
        for (var kKey in foundMap) {
            newDescriptors.push(foundMap[kKey])
        }
        animSlots.descriptors = newDescriptors
    }

    Component.onCompleted: {
        if (typeof LockscreenState !== "undefined" && LockscreenState.objects && LockscreenState.objects.length > 0) {
            scanPreset(LockscreenState.objects)
        }
    }
}
