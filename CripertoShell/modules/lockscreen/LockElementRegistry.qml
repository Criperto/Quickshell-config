pragma Singleton
import QtQuick

Item {
    id: registry

    property var elementsById: ({})
    property var elementsByAlias: ({})
    property var _warnedCycles: new Set()
    property var _activeResolutions: new Set()

    function register(id, alias, wrapper) {
        if (!id && !alias) return
        if (id) elementsById[id] = wrapper
        if (alias) elementsByAlias[alias] = wrapper
    }

    function unregister(id, alias) {
        if (id && elementsById[id]) delete elementsById[id]
        if (alias && elementsByAlias[alias]) delete elementsByAlias[alias]
    }

    function getElement(aliasOrId) {
        if (!aliasOrId) return null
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
        "liquidRim": true, "liquidLightAngle": true, "liquidTintAmount": true
    })

    function readProp(aliasOrId, propName) {
        if (!aliasOrId || !propName || !_allowedProps[propName]) return 0
        var key = aliasOrId + "|" + propName
        if (_activeResolutions.has(key)) {
            if (!_warnedCycles.has(key)) {
                _warnedCycles.add(key)
                console.warn("[LockElementRegistry] Ciclo detectado leyendo", aliasOrId, propName)
            }
            return 0
        }

        var elem = getElement(aliasOrId)
        if (!elem) return 0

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
