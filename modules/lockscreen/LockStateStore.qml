pragma Singleton
import QtQuick

Item {
    id: store

    // values: { "<scopeId>|<name>": number }
    property var values: ({})
    property var declaredDefaults: ({}) // { "<scopeId>|<name>": number }
    property var scopeAncestors: ({})   // { "<scopeId>": parentScopeId }

    readonly property var reservedBuiltins: ({
        "battery": 1, "hasMedia": 1, "isPlaying": 1, "hasCover": 1,
        "isCharging": 1, "hasBattery": 1, "isCapsLock": 1, "isWrongPassword": 1,
        "isHovered": 1, "isPressed": 1, "baseValue": 1, "t": 1,
        "mediaProgress": 1, "mediaPosition": 1, "mediaLength": 1,
        "isShuffle": 1, "isLoop": 1, "canNext": 1, "canPrev": 1,
        "screenW": 1, "screenH": 1, "volume": 1, "hour": 1, "minute": 1, "second": 1
    })

    function resolveKey(name, scopeId) {
        if (!name) return ""
        var s = scopeId || "@"
        while (s) {
            var k = s + "|" + name
            if (values[k] !== undefined) return k
            if (s === "@") break
            s = scopeAncestors[s] || "@"
        }
        for (var key in values) {
            var pipe = key.indexOf("|")
            if (pipe !== -1 && key.slice(pipe + 1) === name) return key
        }
        return (scopeId || "@") + "|" + name
    }

    function has(name, scopeId) {
        if (!name) return false
        var s = scopeId || "@"
        while (s) {
            var k = s + "|" + name
            if (values[k] !== undefined) return true
            if (s === "@") break
            s = scopeAncestors[s] || "@"
        }
        for (var key in values) {
            var pipe = key.indexOf("|")
            if (pipe !== -1 && key.slice(pipe + 1) === name) return true
        }
        return false
    }

    function get(name, scopeId) {
        if (!name) return 0
        var k = resolveKey(name, scopeId)
        return values[k] !== undefined ? values[k] : 0
    }

    function set(name, v, scopeId) {
        if (!name) return
        var numVal = typeof v === "boolean" ? (v ? 1 : 0) : (Number(v) || 0)
        var k = resolveKey(name, scopeId)
        var next = Object.assign({}, values)
        next[k] = numVal
        values = next
    }

    function flip(name, scopeId) {
        var cur = get(name, scopeId)
        set(name, cur ? 0 : 1, scopeId)
    }

    function inc(name, step, min, max, wrap, scopeId) {
        var cur = get(name, scopeId)
        var st = step !== undefined ? Number(step) : 1
        var val = cur + st
        var mn = min !== undefined && min !== null ? Number(min) : -Infinity
        var mx = max !== undefined && max !== null ? Number(max) : Infinity
        if (val > mx) {
            val = wrap ? mn : mx
        } else if (val < mn) {
            val = wrap ? mx : mn
        }
        set(name, val, scopeId)
    }

    function cyclestate(name, statesArray, scopeId) {
        if (!Array.isArray(statesArray) || statesArray.length === 0) return
        var cur = get(name, scopeId)
        var idx = statesArray.indexOf(cur)
        var nextIdx = (idx + 1) % statesArray.length
        set(name, statesArray[nextIdx], scopeId)
    }

    function reset(scopeId, varName) {
        var next = Object.assign({}, values)
        if (!scopeId && !varName) {
            values = Object.assign({}, declaredDefaults)
            return
        }
        if (varName) {
            var k = resolveKey(varName, scopeId || "@")
            if (declaredDefaults[k] !== undefined) {
                next[k] = declaredDefaults[k]
            } else {
                next[k] = 0
            }
            values = next
            return
        }
        var prefix = (scopeId || "@") + "|"
        for (var key in declaredDefaults) {
            if (key.startsWith(prefix) || (scopeId === "@" && key.startsWith("@|"))) {
                next[key] = declaredDefaults[key]
            }
        }
        values = next
    }

    function setScopeParent(scopeId, parentScopeId) {
        if (scopeId) {
            scopeAncestors[scopeId] = parentScopeId || "@"
        }
    }

    function declare(scopeId, stateObj) {
        if (!stateObj || typeof stateObj !== "object") return
        var s = scopeId || "@"
        var nextDefs = Object.assign({}, declaredDefaults)
        var nextVals = Object.assign({}, values)

        for (var name in stateObj) {
            if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(name)) {
                console.warn("[LockStateStore] Nombre de estado inválido:", name)
                continue
            }
            if (reservedBuiltins[name]) {
                console.warn("[LockStateStore] Conflicto con nombre builtin reservado:", name)
                continue
            }
            var val = Number(stateObj[name]) || 0
            var k = s + "|" + name
            nextDefs[k] = val
            if (nextVals[k] === undefined) {
                nextVals[k] = val
            }
        }
        declaredDefaults = nextDefs
        values = nextVals
    }

    function clearAll() {
        values = ({})
        declaredDefaults = ({})
        scopeAncestors = ({})
    }
}
