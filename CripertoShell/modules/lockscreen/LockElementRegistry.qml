pragma Singleton
import QtQuick

Item {
    id: registry

    property var elementsByScreen: ({})
    property var elementsById: ({})
    property var elementsByAlias: ({})
    property int registryRevision: 0
    property int interactionRevision: 0
    property var _warnedCycles: new Set()
    property var _activeResolutions: new Set()

    function _screenKey(wrapper, screenName) {
        if (screenName && screenName !== "") return String(screenName)
        if (wrapper && wrapper.screenName && wrapper.screenName !== "") return String(wrapper.screenName)
        if (wrapper && wrapper.screen && wrapper.screen.name) return String(wrapper.screen.name)
        return "@default"
    }

    function register(id, alias, wrapper, screenName) {
        if (!id && !alias) return
        var sKey = _screenKey(wrapper, screenName)
        if (!elementsByScreen[sKey]) {
            elementsByScreen[sKey] = { byId: {}, byAlias: {} }
        }
        var bucket = elementsByScreen[sKey]
        if (id) {
            bucket.byId[id] = wrapper
            elementsById[id] = wrapper
        }
        if (alias) {
            bucket.byAlias[alias] = wrapper
            elementsByAlias[alias] = wrapper
        }
        registryRevision++
    }

    function unregister(id, alias, wrapper, screenName) {
        var sKey = _screenKey(wrapper, screenName)
        var bucket = elementsByScreen[sKey]
        if (bucket) {
            if (id && bucket.byId[id] && (!wrapper || bucket.byId[id] === wrapper)) delete bucket.byId[id]
            if (alias && bucket.byAlias[alias] && (!wrapper || bucket.byAlias[alias] === wrapper)) delete bucket.byAlias[alias]
            if (Object.keys(bucket.byId).length === 0 && Object.keys(bucket.byAlias).length === 0) {
                delete elementsByScreen[sKey]
            }
        }
        if (id && elementsById[id] && (!wrapper || elementsById[id] === wrapper)) {
            delete elementsById[id]
            for (var sk in elementsByScreen) {
                if (elementsByScreen[sk] && elementsByScreen[sk].byId[id]) {
                    elementsById[id] = elementsByScreen[sk].byId[id]
                    break
                }
            }
        }
        if (alias && elementsByAlias[alias] && (!wrapper || elementsByAlias[alias] === wrapper)) {
            delete elementsByAlias[alias]
            for (var sk2 in elementsByScreen) {
                if (elementsByScreen[sk2] && elementsByScreen[sk2].byAlias[alias]) {
                    elementsByAlias[alias] = elementsByScreen[sk2].byAlias[alias]
                    break
                }
            }
        }
        registryRevision++
    }

    function getElement(aliasOrId, screenName) {
        if (!aliasOrId) return null
        if (screenName && elementsByScreen[screenName]) {
            var bucket = elementsByScreen[screenName]
            if (bucket.byAlias[aliasOrId]) return bucket.byAlias[aliasOrId]
            if (bucket.byId[aliasOrId]) return bucket.byId[aliasOrId]
        }
        return elementsByAlias[aliasOrId] || elementsById[aliasOrId] || null
    }

    readonly property var _allowedProps: ({
        "x": true, "y": true, "width": true, "height": true,
        "contentWidth": true, "contentHeight": true,
        "scale": true, "scaleX": true, "scaleY": true, "uniformScale": true,
        "pivotX": true, "pivotY": true, "rotation": true,
        "opacity": true, "elementOpacity": true,
        "groupOffsetX": true, "groupOffsetY": true,
        "blurAmount": true, "blurMax": true, "glassTintOpacity": true,
        "liquidBezel": true, "liquidThickness": true, "liquidIor": true,
        "liquidDispersion": true, "liquidFrost": true, "liquidSaturation": true,
        "liquidRim": true, "liquidLightAngle": true, "liquidTintAmount": true,
        "isHovered": true, "isPressed": true
    })

    function readProp(aliasOrId, propName, screenName) {
        if (!aliasOrId || !propName || !_allowedProps[propName]) return 0
        var sKey = (screenName && screenName !== "") ? screenName : "@"
        var key = sKey + "|" + aliasOrId + "|" + propName
        if (_activeResolutions.has(key)) {
            if (!_warnedCycles.has(key)) {
                _warnedCycles.add(key)
                console.warn("[LockElementRegistry] Ciclo detectado leyendo", aliasOrId, propName)
            }
            return 0
        }

        var elem = getElement(aliasOrId, screenName)
        if (!elem) {
            var _r = registry.registryRevision
            return 0
        }

        _activeResolutions.add(key)
        var result = 0
        try {
            if (typeof elem.getEffectiveProp === "function") {
                result = elem.getEffectiveProp(propName)
            } else if (elem[propName] !== undefined) {
                result = elem[propName]
            }
        } finally {
            _activeResolutions.delete(key)
        }
        var n = Number(result)
        return isFinite(n) ? n : 0
    }
}
