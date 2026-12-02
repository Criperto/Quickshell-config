.pragma library

var NO_SELECTION_DEFAULTS = {
    _lastGradientSyncId: "",
    selectedGradientStopIndex: 0,
    activeGradientTarget: "fill",
    groupId: "",
    groupOffsetX: 0,
    groupOffsetY: 0,
    groupWidth: 200,
    groupHeight: 200,
    posX_ratio: 0.5,
    posY_ratio: 0.38,
    baseWidth: 320,
    baseHeight: 130,
    activeContentWidth: 320,
    activeContentHeight: 130,
    pivotX: 0.5,
    pivotY: 0.5,
    useCustomShapes: false,
    glyphGroupId: "",
    glyphDistribution: "cycle",
    glyphSize: 14,
    glyphSpacing: 10,
    glyphOffsetY: 0.0,
    glyphOffsetX: 0.0,
    isPasswordShapesGroup: false,
    passwordInputId: "",
    alias: "",
    selectedMotionProperty: "",
    fadeInMs: 150,
    fadeOutMs: 150,
    fadeDelayMs: 0,
    positionMode: "ratio",
    anchorX: 0.5,
    anchorY: 0.5,
    anchorOffsetX: 0.0,
    anchorOffsetY: 0.0,
    scaleMode: "fitMin",
    targetScreenDesc: "",
    progressSource: "mediaProgress",
    progressStyle: "bar",
    progressThickness: 8.0,
    progressShowLabel: true,
    statusKind: "wifi",
    hideWhenEmpty: false,
    templateGroupId: "",
    flowDirection: "top_to_bottom",
    cardSpacing: 10,
    maxItems: 10,
    stackEffect: "list",
    dismissMode: "swipe",
    swipeThreshold: 0.35,
    privacyOverride: "inherit",
    notifImageRole: "appIcon",
    isNotifTemplateGroup: false
}

var FIELD_SPECS = [
    { prop: "groupId", key: "groupId", def: "", noWrite: true },
    { prop: "baseWidth", round: 0, def: 320 },
    { prop: "baseHeight", round: 0, def: 130 },
    { prop: "scaleX", round: 4, def: 1.0, batch: true },
    { prop: "scaleY", round: 4, def: 1.0, batch: true },
    { prop: "uniformScale", round: 4, def: 1.0, batch: true },
    { prop: "rotation", round: 1, def: 0.0, batch: true },
    { prop: "perspectiveX", round: 1, def: 0.0, batch: true },
    { prop: "perspectiveY", round: 1, def: 0.0, batch: true },
    { prop: "perspectiveDistance", round: 1, def: 800.0, batch: true },
    { prop: "elementOpacity", round: 2, def: 1.0, batch: true },
    { prop: "pivotX", round: 3, def: 0.5, batch: true },
    { prop: "pivotY", round: 3, def: 0.5, batch: true },

    { prop: "shapeType", def: "rectangle" },
    { prop: "radiusUniform", round: 1, def: 16.0, batch: true },
    { prop: "radiusIndependent", def: false },
    { prop: "radiusTopLeft", round: 1, defFn: function(o) { return o.radiusUniform ?? 16.0 } },
    { prop: "radiusTopRight", round: 1, defFn: function(o) { return o.radiusUniform ?? 16.0 } },
    { prop: "radiusBottomRight", round: 1, defFn: function(o) { return o.radiusUniform ?? 16.0 } },
    { prop: "radiusBottomLeft", round: 1, defFn: function(o) { return o.radiusUniform ?? 16.0 } },
    { prop: "fillAlpha", round: 2, def: 1.0, batch: true },
    { prop: "polygonSides", def: 3 },
    { prop: "polygonRadius", round: 1, def: 0.0 },
    { prop: "circleStart", round: 1, def: 0.0 },
    { prop: "circleSweep", round: 1, def: 360.0 },
    { prop: "circleRatio", round: 3, def: 0.0 },
    { prop: "starPoints", def: 5 },
    { prop: "starRatio", round: 3, def: 0.382 },
    { prop: "starRadius", round: 1, def: 0.0 },
    { prop: "glyphOffsetY", round: 1, def: 0.0 },
    { prop: "glyphOffsetX", round: 1, def: 0.0 },

    { prop: "parallaxFollow", def: false },
    { prop: "parallaxFactor", round: 2, def: 1.0 },
    { prop: "isMaskGroup", def: false },
    { prop: "isMask", def: false },
    { prop: "maskCollapsed", def: false },
    { prop: "maskMode", def: "cutout", writeOr: "cutout" },
    { prop: "invertMask", def: false },
    { prop: "maskChoke", defFn: function(o) { return (o.maskChoke !== undefined && o.maskChoke !== null) ? o.maskChoke : 1.5 } },
    { prop: "maskFeather", round: 1, defFn: function(o) { return (o.maskFeather !== undefined && o.maskFeather !== null) ? Number(o.maskFeather) : 0.0 }, batch: true },
    { prop: "depthCutoutMode", defFn: function(o) { return o.depthCutoutMode || "normal" } },
    { prop: "depthCutoutThreshold", defFn: function(o) { return o.depthCutoutThreshold !== undefined ? o.depthCutoutThreshold : 50 } },
    { prop: "type", def: "clock" },

    { prop: "groupLayoutMode", key: "layoutMode", def: "none", noWrite: true },
    { prop: "groupLayoutGap", key: "layoutGap", defFn: function(o) { return o.layoutGap !== undefined ? o.layoutGap : 16 }, noWrite: true },
    { prop: "groupLayoutAlign", key: "layoutAlign", def: "center", noWrite: true },
    { prop: "groupWidth", key: "groupWidth", defFn: function(o) { return o.baseWidth ?? 200 }, noWrite: true },
    { prop: "groupHeight", key: "groupHeight", defFn: function(o) { return o.baseHeight ?? 200 }, noWrite: true },

    { prop: "fontChoice", def: 0, batch: true },
    { prop: "useSystemFont", def: false },
    { prop: "customFontFamily", def: "" },
    { prop: "fontItalic", def: false },
    { prop: "baseFontSize", round: 0, batch: true, defFn: function(o) {
        return o.type === "password_input" ? 20 : ((o.type === "date" || o.type === "weather_temp") ? 32 : (o.type === "custom_text" ? 24 : 110))
    }},
    { prop: "timeFormat", def: 0, batch: true },
    { prop: "dateFormat", def: 0 },
    { prop: "customContent", defFn: function(o) { return (o.type === "auth_feedback") ? "" : "Quickshell Lockscreen" } },
    { prop: "letterSpacing", round: 1, batch: true, defFn: function(o) { return o.type === "password_input" ? 3.0 : 0.0 } },
    { prop: "textAlign", def: "center", batch: true },
    { prop: "iconName", def: "send.svg" },
    { prop: "autoFingerprintIcon", def: true },
    { prop: "progressSource", def: "mediaProgress" },
    { prop: "progressStyle", def: "bar" },
    { prop: "progressThickness", round: 1, def: 8.0 },
    { prop: "progressShowLabel", def: true },
    { prop: "statusKind", def: "wifi" },
    { prop: "hideWhenEmpty", def: false },
    { prop: "templateGroupId", def: "" },
    { prop: "flowDirection", def: "top_to_bottom" },
    { prop: "cardSpacing", round: 1, def: 10 },
    { prop: "maxItems", round: 0, def: 10 },
    { prop: "stackEffect", def: "list" },
    { prop: "dismissMode", def: "swipe" },
    { prop: "swipeThreshold", round: 2, def: 0.35 },
    { prop: "privacyOverride", def: "inherit" },
    { prop: "notifImageRole", def: "appIcon" },
    { prop: "isNotifTemplateGroup", def: false },
    { prop: "hoverPressEffects", def: true, batch: true },
    { prop: "powerAction", defFn: function(o) {
        return o.type === "power_reboot" ? "reboot" : (o.type === "power_suspend" ? "suspend" : (o.type === "power_logout" ? "logout" : "shutdown"))
    }},
    { prop: "mediaAction", defFn: function(o) {
        return o.type === "media_prev" ? "prev" : (o.type === "media_next" ? "next" : (o.type === "media_shuffle" ? "shuffle" : (o.type === "media_loop" ? "loop" : "play_pause")))
    }},
    { prop: "hideWhenNoCover", def: false },
    { prop: "hideWhenNoMedia", def: false },
    { prop: "visibleCondition", defFn: function(o) { return o.visibleCondition || (o.hideWhenNoMedia ? "hasMedia" : "") } },

    { prop: "textColorChoice", def: "text", batch: true },
    { prop: "isCustomColor", def: false, batch: true },
    { prop: "customHex", def: "#ffffff", batch: true },
    { prop: "customHue", round: 3, def: 0.0, batch: true },
    { prop: "customSat", round: 3, def: 0.0, batch: true },
    { prop: "customVal", round: 3, def: 1.0, batch: true },

    { prop: "strokeEnabled", def: false, batch: true },
    { prop: "strokeWidth", round: 1, def: 2.0, batch: true },
    { prop: "strokeColorChoice", def: "black", batch: true },
    { prop: "isCustomStrokeColor", def: false, batch: true },
    { prop: "customStrokeHex", def: "#000000", batch: true },
    { prop: "customStrokeHue", round: 3, def: 0.0, batch: true },
    { prop: "customStrokeSat", round: 3, def: 0.0, batch: true },
    { prop: "customStrokeVal", round: 3, def: 0.0, batch: true },

    { prop: "shadowEnabled", def: false, batch: true },
    { prop: "shadowOffsetX", round: 1, def: 4.0, batch: true },
    { prop: "shadowOffsetY", round: 1, def: 6.0, batch: true },
    { prop: "shadowBlur", round: 2, def: 0.5, batch: true },
    { prop: "shadowColorChoice", def: "black", batch: true },
    { prop: "isCustomShadowColor", def: false, batch: true },
    { prop: "customShadowHex", def: "#000000", batch: true },
    { prop: "customShadowHue", round: 3, def: 0.0, batch: true },
    { prop: "customShadowSat", round: 3, def: 0.0, batch: true },
    { prop: "customShadowVal", round: 3, def: 0.0, batch: true },
    { prop: "customShadowAlpha", round: 2, def: 0.85, batch: true },

    { prop: "blurEnabled", def: false, batch: true },
    { prop: "blurAmount", round: 2, def: 0.85, batch: true },
    { prop: "blurMax", round: 1, def: 48.0, batch: true },
    { prop: "glassTintOpacity", round: 2, def: 0.35, batch: true },

    { prop: "liquidGlassEnabled", def: false, batch: true },
    { prop: "liquidBezel", round: 1, def: 18.0, batch: true },
    { prop: "liquidThickness", round: 1, def: 24.0, batch: true },
    { prop: "liquidIor", round: 2, def: 1.5, batch: true },
    { prop: "liquidDispersion", round: 3, def: 0.06, batch: true },
    { prop: "liquidFrost", round: 1, def: 1.5, batch: true },
    { prop: "liquidSaturation", round: 2, def: 1.25, batch: true },
    { prop: "liquidRim", round: 2, def: 0.75, batch: true },
    { prop: "liquidLightAngle", round: 1, def: 315.0, batch: true },
    { prop: "liquidTintAmount", round: 2, def: 0.12, batch: true },

    { prop: "targetScreen", def: "all" },
    { prop: "targetScreenDesc", def: "" },
    { prop: "focusMode", def: "always" },
    { prop: "responsiveScale", def: true },
    { prop: "scaleMode", def: "fitMin" },
    { prop: "positionMode", def: "ratio", batch: true },
    { prop: "anchorX", round: 3, def: 0.5, batch: true },
    { prop: "anchorY", round: 3, def: 0.5, batch: true },
    { prop: "anchorOffsetX", round: 1, def: 0.0, batch: true },
    { prop: "anchorOffsetY", round: 1, def: 0.0, batch: true },
    { prop: "useCustomShapes", def: false },
    { prop: "glyphGroupId", def: "" },
    { prop: "glyphDistribution", def: "cycle" },
    { prop: "glyphSize", round: 0, def: 14 },
    { prop: "glyphSpacing", round: 0, def: 10 },
    { prop: "isPasswordShapesGroup", def: false },
    { prop: "passwordInputId", def: "" },

    { prop: "authShakeOnFail", key: "shakeOnFail", def: true, auth: true },
    { prop: "authPreviewState", key: "previewState", def: "fail", auth: true },
    { prop: "authWrongPasswordText", key: "wrongPasswordText", def: "", auth: true },
    { prop: "authCapsLockText", key: "capsLockText", def: "", auth: true },
    { prop: "authActionRequiredText", key: "actionRequiredText", def: "", auth: true }
]

// Explicit handlers for blurEnabled, liquidGlassEnabled, posX, posY, posX_ratio, posY_ratio stay on EditorState directly.
var SYNC_WATCH_PROPS = [
    "alias", "state", "hitbox", "actions", "motion", "expressions",
    "fadeInMs", "fadeOutMs", "fadeDelayMs",
    "groupWidth", "groupHeight", "groupOffsetX", "groupOffsetY",
    "baseWidth", "baseHeight",
    "useCustomShapes", "glyphGroupId", "glyphDistribution", "glyphSize", "glyphSpacing",
    "isPasswordShapesGroup", "passwordInputId",
    "authWrongPasswordColor", "authCapsLockColor", "authActionRequiredColor",
    "authShakeOnFail", "authPreviewState",
    "authWrongPasswordText", "authCapsLockText", "authActionRequiredText",
    "scaleX", "scaleY", "uniformScale", "rotation", "pivotX", "pivotY",
    "perspectiveX", "perspectiveY", "perspectiveDistance", "elementOpacity",
    "type", "targetScreen", "targetScreenDesc", "focusMode", "responsiveScale", "scaleMode",
    "positionMode", "anchorX", "anchorY", "anchorOffsetX", "anchorOffsetY",
    "fontChoice", "useSystemFont", "customFontFamily", "fontWeight", "fontItalic",
    "baseFontSize", "timeFormat", "dateFormat", "customContent", "letterSpacing", "textAlign",
    "iconName", "autoFingerprintIcon", "hoverPressEffects", "powerAction", "mediaAction",
    "progressSource", "progressStyle", "progressThickness", "progressShowLabel",
    "statusKind", "hideWhenEmpty",
    "templateGroupId", "flowDirection", "cardSpacing", "maxItems", "stackEffect",
    "dismissMode", "swipeThreshold", "privacyOverride", "notifImageRole", "isNotifTemplateGroup",
    "hideWhenNoCover", "hideWhenNoMedia", "visibleCondition",
    "textColorChoice", "isCustomColor", "customHex", "customHue", "customSat", "customVal",
    "strokeEnabled", "strokeWidth", "strokeColorChoice", "isCustomStrokeColor",
    "customStrokeHex", "customStrokeHue", "customStrokeSat", "customStrokeVal",
    "shadowEnabled", "shadowOffsetX", "shadowOffsetY", "shadowBlur",
    "shadowColorChoice", "isCustomShadowColor",
    "customShadowHex", "customShadowHue", "customShadowSat", "customShadowVal", "customShadowAlpha",
    "blurAmount", "blurMax", "glassTintOpacity",
    "liquidBezel", "liquidThickness", "liquidIor", "liquidDispersion",
    "liquidFrost", "liquidSaturation", "liquidRim", "liquidLightAngle", "liquidTintAmount",
    "shapeType", "radiusUniform", "radiusIndependent",
    "radiusTopLeft", "radiusTopRight", "radiusBottomRight", "radiusBottomLeft",
    "fillAlpha", "polygonSides", "polygonRadius",
    "circleStart", "circleSweep", "circleRatio",
    "starPoints", "starRatio", "starRadius",
    "glyphOffsetY", "glyphOffsetX",
    "parallaxFollow", "parallaxFactor",
    "isMaskGroup", "isMask", "maskTargetId", "maskTargetIds", "maskCollapsed", "maskMode",
    "maskModelName", "invertMask", "maskChoke",
    "depthCutoutMode", "depthCutoutThreshold", "maskFeather",
    "gradient", "strokeGradient"
]

var EXTRA_BATCH_PROPS = ["gradient", "strokeGradient"]

var DICT_FIELDS = ["expressions", "state", "hitbox", "actions", "motion"]

function resolveActiveContentSize(obj) {
    var t = obj.type
    var st = obj.shapeType ?? "rectangle"
    if (t === "shape" || t === "media_art") {
        return {
            w: obj.baseWidth ?? (st === "circle" || st === "star" ? 160 : (t === "media_art" ? 160 : 240)),
            h: obj.baseHeight ?? 160
        }
    }
    if (t === "media_title" || t === "media_artist" || t === "media_position" || t === "media_duration" || t === "date") {
        return {
            w: obj.baseWidth ?? (t === "date" ? 260 : (t === "media_position" || t === "media_duration" ? 60 : 218)),
            h: obj.baseHeight ?? (t === "date" ? 36 : (t === "media_artist" || t === "media_position" || t === "media_duration" ? 18 : 20))
        }
    }
    if (t === "clock" || t === "custom_text") {
        return {
            w: obj.baseWidth ?? (t === "custom_text" ? 240 : 280),
            h: obj.baseHeight ?? (t === "custom_text" ? 32 : 60)
        }
    }
    if (t === "weather_icon") {
        return { w: obj.baseWidth ?? 36, h: obj.baseHeight ?? 36 }
    }
    if (t === "weather_temp") {
        return { w: obj.baseWidth ?? 80, h: obj.baseHeight ?? 40 }
    }
    if (t === "progress_widget") {
        return { w: obj.baseWidth ?? 220, h: obj.baseHeight ?? 22 }
    }
    if (t === "media_lyrics") {
        return { w: obj.baseWidth ?? 320, h: obj.baseHeight ?? 42 }
    }
    if (t === "user_avatar") {
        return { w: obj.baseWidth ?? 88, h: obj.baseHeight ?? 88 }
    }
    if (t === "notif_badge") {
        return { w: obj.baseWidth ?? 72, h: obj.baseHeight ?? 34 }
    }
    if (t === "notif_list") {
        return { w: obj.baseWidth ?? 360, h: obj.baseHeight ?? 340 }
    }
    if (t === "notif_icon") {
        return { w: obj.baseWidth ?? 42, h: obj.baseHeight ?? 42 }
    }
    if (t === "status_pill") {
        return { w: obj.baseWidth ?? 136, h: obj.baseHeight ?? 32 }
    }
    return { w: 0, h: 0 }
}

function roundValue(val, decimals) {
    if (decimals === undefined || decimals === null) return val
    if (decimals === 0) return Math.round(val)
    return Number(val.toFixed(decimals))
}

function shallowDictEqual(a, b) {
    if (a === b) return true
    if (!a || !b || typeof a !== "object" || typeof b !== "object") return false
    var ka = Object.keys(a)
    var kb = Object.keys(b)
    if (ka.length !== kb.length) return false
    for (var i = 0; i < ka.length; i++) {
        var key = ka[i]
        if (!Object.prototype.hasOwnProperty.call(b, key)) return false
        var va = a[key]
        var vb = b[key]
        if (va !== vb) {
            if (typeof va === "object" && typeof vb === "object" && va !== null && vb !== null) {
                if (!shallowDictEqual(va, vb)) return false
            } else {
                return false
            }
        }
    }
    return true
}

function _assign(target, prop, val) {
    if (target[prop] !== val) {
        target[prop] = val
    }
}

function _shallowArrEqual(a, b) {
    if (a === b) return true
    if (!a || !b || a.length !== b.length) return false
    for (var i = 0; i < a.length; i++) {
        if (a[i] !== b[i]) return false
    }
    return true
}

function _findSpec(propName) {
    for (var i = 0; i < FIELD_SPECS.length; i++) {
        var s = FIELD_SPECS[i]
        if (s.prop === propName || s.key === propName) return s
    }
    return null
}

function _isSpecAllowedForObj(spec, obj) {
    if (!spec || spec.noWrite) return false
    if (spec.prop === "authShakeOnFail") {
        return obj.type === "auth_feedback" || obj.type === "password_input"
    }
    if (spec.auth && obj.type !== "auth_feedback") return false
    return true
}

function _applySpecToObj(root, obj, spec) {
    if (!_isSpecAllowedForObj(spec, obj)) return null
    var k = spec.key || spec.prop
    var v = root[spec.prop]
    if (spec.writeOr !== undefined) {
        v = v || spec.writeOr
    } else if (spec.round !== undefined) {
        v = roundValue(v !== undefined ? v : 0, spec.round)
    }
    obj[k] = v
    return k
}

function _collectOtherBatchTargets(objects, selectedObjectId, selectedObjectIds) {
    var otherTargets = []
    if (!selectedObjectIds || selectedObjectIds.length <= 1) return otherTargets
    for (var si = 0; si < objects.length; si++) {
        var cand = objects[si]
        if (cand && cand.id !== selectedObjectId && cand.type !== "wallpaper_mask" && selectedObjectIds.indexOf(cand.id) !== -1) {
            otherTargets.push(cand)
        }
    }
    return otherTargets
}

function syncFromObject(root, obj, themeDanger, themeWarning, boldFontWeight, LockGradientUtils) {
    for (var i = 0; i < FIELD_SPECS.length; i++) {
        var spec = FIELD_SPECS[i]
        var k = spec.key || spec.prop
        var raw = obj[k]
        var nextVal = (raw === undefined || raw === null)
            ? (spec.defFn ? spec.defFn(obj) : spec.def)
            : raw
        _assign(root, spec.prop, nextVal)
    }

    _assign(root, "fontWeight", obj.fontWeight ?? boldFontWeight)
    _assign(root, "authWrongPasswordColor", obj.wrongPasswordColor ?? (themeDanger ?? "#ff5555"))
    _assign(root, "authCapsLockColor", obj.capsLockColor ?? (themeWarning ?? "#f5a97f"))
    _assign(root, "authActionRequiredColor", obj.actionRequiredColor ?? (themeWarning ?? "#fab387"))

    var ac = resolveActiveContentSize(obj)
    _assign(root, "activeContentWidth", ac.w)
    _assign(root, "activeContentHeight", ac.h)

    var nextMaskTargets = obj.maskTargetIds ? obj.maskTargetIds.slice() : (obj.maskTargetId ? [obj.maskTargetId] : [])
    if (!_shallowArrEqual(root.maskTargetIds, nextMaskTargets)) {
        root.maskTargetIds = nextMaskTargets
    }
    _assign(root, "maskTargetId", obj.maskTargetId ?? (nextMaskTargets.length > 0 ? nextMaskTargets[0] : ""))
    _assign(root, "maskModelName", (obj.maskModelName && obj.maskModelName !== "silueta") ? obj.maskModelName : "birefnet-general")

    var nextGrad = obj.gradient ? LockGradientUtils.clone(obj.gradient, "accent", "color4") : LockGradientUtils.createDefaultGradient("accent", "color4")
    if (!shallowDictEqual(root.gradient, nextGrad)) root.gradient = nextGrad
    var nextStrokeGrad = obj.strokeGradient ? LockGradientUtils.clone(obj.strokeGradient, "accent", "text") : LockGradientUtils.createDefaultGradient("accent", "text")
    if (!shallowDictEqual(root.strokeGradient, nextStrokeGrad)) root.strokeGradient = nextStrokeGrad

    var switchedObj = (root._lastGradientSyncId !== obj.id)
    root._lastGradientSyncId = obj.id
    if (switchedObj) {
        _assign(root, "selectedGradientStopIndex", 0)
        if (root.activeGradientTarget === "stroke" && !(root.strokeEnabled && root.strokeGradient && root.strokeGradient.enabled)) {
            _assign(root, "activeGradientTarget", "fill")
        }
    } else {
        var targetG = (root.activeGradientTarget === "stroke") ? root.strokeGradient : root.gradient
        var maxIdx = (targetG && LockGradientUtils.isArrayLike(targetG.stops)) ? Math.max(0, targetG.stops.length - 1) : 0
        _assign(root, "selectedGradientStopIndex", Math.max(0, Math.min(maxIdx, root.selectedGradientStopIndex)))
    }

    _assign(root, "alias", obj.alias ?? "")
    for (var di = 0; di < DICT_FIELDS.length; di++) {
        var dk = DICT_FIELDS[di]
        var targetDict = (obj[dk] && typeof obj[dk] === "object") ? obj[dk] : ({})
        if (!shallowDictEqual(root[dk], targetDict)) {
            root[dk] = Object.assign({}, targetDict)
        }
    }

    _assign(root, "fadeInMs", obj.fadeInMs ?? 150)
    _assign(root, "fadeOutMs", obj.fadeOutMs ?? 150)
    _assign(root, "fadeDelayMs", obj.fadeDelayMs ?? 0)
}

function syncSingleFieldToObject(root, obj, objects, selectedObjectId, selectedObjectIds, propName, LockGradientUtils) {
    var touchedIds = [obj.id]
    var otherTargets = _collectOtherBatchTargets(objects, selectedObjectId, selectedObjectIds)
    var i

    if (propName === "fontWeight") {
        obj.fontWeight = root.fontWeight
        for (i = 0; i < otherTargets.length; i++) {
            otherTargets[i].fontWeight = obj.fontWeight
            if (otherTargets[i].id) touchedIds.push(otherTargets[i].id)
        }
        return touchedIds
    }
    if (propName === "maskTargetIds" || propName === "maskTargetId") {
        obj.maskTargetIds = root.maskTargetIds ? root.maskTargetIds.slice() : []
        obj.maskTargetId = root.maskTargetId ? root.maskTargetId : (obj.maskTargetIds.length > 0 ? obj.maskTargetIds[0] : null)
        return touchedIds
    }
    if (propName === "gradient" || propName === "strokeGradient") {
        var fallbackB = (propName === "gradient") ? "color4" : "text"
        obj[propName] = LockGradientUtils.clone(root[propName], "accent", fallbackB)
        for (i = 0; i < otherTargets.length; i++) {
            otherTargets[i][propName] = LockGradientUtils.clone(obj[propName])
            if (otherTargets[i].id) touchedIds.push(otherTargets[i].id)
        }
        return touchedIds
    }
    if (propName === "groupWidth" || propName === "groupHeight") {
        if (obj.type === "group") {
            obj[propName] = Math.round(root[propName])
        }
        return touchedIds
    }
    if (propName === "authWrongPasswordColor") {
        if (obj.type === "auth_feedback") obj.wrongPasswordColor = root.authWrongPasswordColor
        return touchedIds
    }
    if (propName === "authCapsLockColor") {
        if (obj.type === "auth_feedback") obj.capsLockColor = root.authCapsLockColor
        return touchedIds
    }
    if (propName === "authActionRequiredColor") {
        if (obj.type === "auth_feedback") obj.actionRequiredColor = root.authActionRequiredColor
        return touchedIds
    }
    if (DICT_FIELDS.indexOf(propName) !== -1) {
        var dv = root[propName]
        if (dv && Object.keys(dv).length > 0) obj[propName] = Object.assign({}, dv)
        else delete obj[propName]
        return touchedIds
    }
    if (propName === "alias") {
        if (root.alias && root.alias.trim() !== "") obj.alias = root.alias.trim()
        else delete obj.alias
        return touchedIds
    }
    var fadeDefs = { fadeInMs: 150, fadeOutMs: 150, fadeDelayMs: 0 }
    if (fadeDefs[propName] !== undefined) {
        if (root[propName] !== fadeDefs[propName]) obj[propName] = root[propName]
        else delete obj[propName]
        return touchedIds
    }

    var spec = _findSpec(propName)
    if (!spec) return touchedIds

    var writtenKey = _applySpecToObj(root, obj, spec)
    if (!writtenKey) return touchedIds

    if (obj.type === "group" && (writtenKey === "targetScreen" || writtenKey === "targetScreenDesc" || writtenKey === "responsiveScale" || writtenKey === "scaleMode" || writtenKey === "focusMode")) {
        for (var c = 0; c < objects.length; c++) {
            if (objects[c].groupId === obj.id) {
                objects[c][writtenKey] = obj[writtenKey]
                if (objects[c].id) touchedIds.push(objects[c].id)
            }
        }
    }

    if (spec.batch && otherTargets.length > 0 && obj[writtenKey] !== undefined) {
        for (var ti = 0; ti < otherTargets.length; ti++) {
            var cand = otherTargets[ti]
            if (!_isSpecAllowedForObj(spec, cand)) continue
            cand[writtenKey] = obj[writtenKey]
            if (cand.id) touchedIds.push(cand.id)
        }
    }
    return touchedIds
}

function syncToObject(root, obj, objects, selectedObjectId, selectedObjectIds, LockGradientUtils) {
    for (var i = 0; i < FIELD_SPECS.length; i++) {
        _applySpecToObj(root, obj, FIELD_SPECS[i])
    }

    obj.fontWeight = root.fontWeight
    obj.maskTargetIds = root.maskTargetIds ? root.maskTargetIds.slice() : []
    obj.maskTargetId = root.maskTargetId ? root.maskTargetId : (obj.maskTargetIds.length > 0 ? obj.maskTargetIds[0] : null)
    obj.maskModelName = root.maskModelName || "birefnet-general"
    obj.gradient = LockGradientUtils.clone(root.gradient, "accent", "color4")
    obj.strokeGradient = LockGradientUtils.clone(root.strokeGradient, "accent", "text")

    if (obj.type === "group") {
        obj.groupWidth = Math.round(root.groupWidth)
        obj.groupHeight = Math.round(root.groupHeight)
        for (var c = 0; c < objects.length; c++) {
            if (objects[c].groupId === obj.id) {
                objects[c].targetScreen = root.targetScreen
                objects[c].targetScreenDesc = root.targetScreenDesc
                objects[c].responsiveScale = root.responsiveScale
                objects[c].scaleMode = root.scaleMode
                objects[c].focusMode = root.focusMode
            }
        }
    }

    if (obj.type === "auth_feedback") {
        obj.wrongPasswordColor = root.authWrongPasswordColor
        obj.capsLockColor = root.authCapsLockColor
        obj.actionRequiredColor = root.authActionRequiredColor
    }

    var touchedIds = [obj.id]
    var otherTargets = _collectOtherBatchTargets(objects, selectedObjectId, selectedObjectIds)
    if (otherTargets.length > 0) {
        for (var bi = 0; bi < FIELD_SPECS.length; bi++) {
            var bspec = FIELD_SPECS[bi]
            if (!bspec.batch) continue
            var bk = bspec.key || bspec.prop
            if (obj[bk] !== undefined) {
                for (var ti = 0; ti < otherTargets.length; ti++) {
                    if (_isSpecAllowedForObj(bspec, otherTargets[ti])) {
                        otherTargets[ti][bk] = obj[bk]
                    }
                }
            }
        }
        for (var ei = 0; ei < EXTRA_BATCH_PROPS.length; ei++) {
            var gp = EXTRA_BATCH_PROPS[ei]
            if (obj[gp] !== undefined) {
                for (var gi = 0; gi < otherTargets.length; gi++) {
                    otherTargets[gi][gp] = LockGradientUtils.clone(obj[gp])
                }
            }
        }
        for (var ti2 = 0; ti2 < otherTargets.length; ti2++) {
            if (otherTargets[ti2].id) touchedIds.push(otherTargets[ti2].id)
        }
    }

    for (var di = 0; di < DICT_FIELDS.length; di++) {
        var dk = DICT_FIELDS[di]
        var dv = root[dk]
        if (dv && Object.keys(dv).length > 0) {
            obj[dk] = Object.assign({}, dv)
        } else {
            delete obj[dk]
        }
    }

    if (root.alias && root.alias.trim() !== "") {
        obj.alias = root.alias.trim()
    } else {
        delete obj.alias
    }

    var fadeDefs = [["fadeInMs", 150], ["fadeOutMs", 150], ["fadeDelayMs", 0]]
    for (var fi = 0; fi < fadeDefs.length; fi++) {
        var fKey = fadeDefs[fi][0]
        var fDef = fadeDefs[fi][1]
        if (root[fKey] !== fDef) obj[fKey] = root[fKey]
        else delete obj[fKey]
    }
    return touchedIds
}
