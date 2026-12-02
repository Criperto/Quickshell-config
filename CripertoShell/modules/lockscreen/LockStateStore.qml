pragma Singleton
import QtQuick

Item {
    id: store

    // values: { "<scopeId>|<name>": number }
    property var values: ({})
    property var declaredDefaults: ({}) // { "<scopeId>|<name>": number }
    property var scopeAncestors: ({})   // { "<scopeId>": parentScopeId }

    // Canal aislado O(1) para estado efímero de drivers (toggle/cycle/steptoggle)
    // Evita clonar `values` ni disparar reevaluaciones globales al instanciar animaciones `once`.
    property int driverResetEpoch: 0
    property var _driverValues: ({})
    signal driverKeyChanged(string key)

    function getDriverVar(key) {
        if (!key) return 0
        return _driverValues[key] !== undefined ? _driverValues[key] : 0
    }

    function setDriverVar(key, v) {
        if (!key) return
        var numVal = typeof v === "boolean" ? (v ? 1 : 0) : (Number(v) || 0)
        if (_driverValues[key] === numVal) return
        _driverValues[key] = numVal
        driverKeyChanged(key)
    }

    function flipDriverVar(key) {
        setDriverVar(key, getDriverVar(key) ? 0 : 1)
    }

    readonly property var reservedBuiltins: ({
        "battery": 1, "hasMedia": 1, "isPlaying": 1, "hasCover": 1,
        "isCharging": 1, "hasBattery": 1, "isCapsLock": 1, "isWrongPassword": 1,
        "isHovered": 1, "isPressed": 1, "baseValue": 1, "t": 1,
        "mediaProgress": 1, "mediaPosition": 1, "mediaLength": 1,
        "isShuffle": 1, "isLoop": 1, "canNext": 1, "canPrev": 1,
        "screenW": 1, "screenH": 1, "volume": 1, "hour": 1, "minute": 1, "second": 1,
        "isMuted": 1, "isRecording": 1, "isMicActive": 1, "notifCount": 1,
        "isDnd": 1, "isNight": 1, "dayProgress": 1,
        "passwordLength": 1, "isTypingPassword": 1, "authState": 1,
        "cpuUsage": 1, "ramUsage": 1, "weatherTemp": 1,
        "cpuTemp": 1, "gpuTemp": 1, "netDownKbps": 1, "netUpKbps": 1,
        "isWifiConnected": 1, "wifiSignal": 1, "wifiSsid": 1, "isVpnActive": 1,
        "audioPeak": 1, "audioBands": 1,
        "surfaceW": 1, "surfaceH": 1, "aspectRatio": 1, "isPortrait": 1, "isFocusedScreen": 1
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
        if (values[k] === numVal) return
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
            _driverValues = ({})
            driverResetEpoch++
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

    function replaceAll(rootState, objectsList) {
        var nextDefs = {}
        var nextVals = {}
        var nextAncestors = {}

        if (rootState && typeof rootState === "object") {
            for (var rName in rootState) {
                if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(rName) && !reservedBuiltins[rName]) {
                    var rVal = Number(rootState[rName]) || 0
                    nextDefs["@|" + rName] = rVal
                    nextVals["@|" + rName] = rVal
                }
            }
        }

        if (Array.isArray(objectsList)) {
            for (var g = 0; g < objectsList.length; g++) {
                var item = objectsList[g]
                if (!item) continue
                if (item.groupId) {
                    nextAncestors[item.id] = item.groupId
                }
                if (item.type === "group" && item.state && typeof item.state === "object") {
                    var s = item.id
                    for (var gName in item.state) {
                        if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(gName) && !reservedBuiltins[gName]) {
                            var gVal = Number(item.state[gName]) || 0
                            nextDefs[s + "|" + gName] = gVal
                            nextVals[s + "|" + gName] = gVal
                        }
                    }
                }
            }
        }

        scopeAncestors = nextAncestors
        declaredDefaults = nextDefs
        values = nextVals
        _driverValues = ({})
        driverResetEpoch++
    }

    function exportRootState() {
        var res = {}
        for (var k in declaredDefaults) {
            if (k.startsWith("@|")) {
                res[k.slice(2)] = declaredDefaults[k]
            }
        }
        return res
    }

    function clearAll() {
        values = ({})
        declaredDefaults = ({})
        scopeAncestors = ({})
        _driverValues = ({})
        driverResetEpoch++
    }
}
