.pragma library

function getDefaultNameForType(objects, type, i18n) {
    var tx = function(k, fb) { return i18n ? i18n.t("lockscreen.widgets." + k, fb) : fb }
    var count = 0
    for (var i = 0; i < objects.length; i++) {
        if (objects[i].type === type) count++
    }
    var num = count + 1
    var suffix = count > 0 ? (" " + num) : ""
    if (type === "clock") return tx("unnamed_clock", "Clock") + " " + num
    if (type === "date") return tx("unnamed_date", "Date") + " " + num
    if (type === "custom_text") return tx("unnamed_text", "Text") + " " + num
    if (type === "auth_feedback") return tx("unnamed_auth_feedback", "Authentication Message") + suffix
    if (type === "shape") return tx("unnamed_shape", "Shape") + " " + num
    if (type === "group") return tx("unnamed_group", "Group") + " " + num
    if (type === "battery") return tx("unnamed_battery", "Battery") + " " + num
    if (type === "media") return tx("unnamed_media", "Player") + " " + num
    if (type === "wallpaper_mask") return tx("unnamed_wallpaper_mask", "Background Cutout") + suffix
    if (type === "password_input") return tx("unnamed_password_input", "Password Field") + suffix
    if (type === "password_submit") return tx("unnamed_password_submit", "Submit Button") + suffix
    if (type === "power_shutdown") return tx("unnamed_power_shutdown", "Shut Down Button") + suffix
    if (type === "power_reboot") return tx("unnamed_power_reboot", "Reboot Button") + suffix
    if (type === "power_suspend") return tx("unnamed_power_suspend", "Suspend Button") + suffix
    if (type === "power_logout") return tx("unnamed_power_logout", "Log Out Button") + suffix
    if (type === "power_button") return tx("unnamed_power_button", "Power Button") + " " + num
    if (type === "media_art") return tx("unnamed_media_art", "Music Cover") + suffix
    if (type === "media_title") return tx("unnamed_media_title", "Song Title") + suffix
    if (type === "media_artist") return tx("unnamed_media_artist", "Artist") + suffix
    if (type === "media_position") return tx("unnamed_media_position", "Current Time") + suffix
    if (type === "media_duration") return tx("unnamed_media_duration", "Duration") + suffix
    if (type === "media_prev") return tx("unnamed_media_prev", "Previous Track") + suffix
    if (type === "media_play_pause") return tx("unnamed_media_play_pause", "Play / Pause") + suffix
    if (type === "media_next") return tx("unnamed_media_next", "Next Track") + suffix
    if (type === "media_shuffle") return tx("unnamed_media_shuffle", "Shuffle Mode") + suffix
    if (type === "media_loop") return tx("unnamed_media_loop", "Repeat Mode") + suffix
    if (type === "weather_temp") return tx("unnamed_weather_temp", "Temperature") + " " + num
    if (type === "weather_icon") return tx("unnamed_weather_icon", "Weather Icon") + " " + num
    if (type === "progress_widget") return tx("unnamed_progress", "Meter / Progress") + " " + num
    if (type === "media_lyrics") return tx("unnamed_lyrics", "Song Lyrics") + suffix
    if (type === "user_avatar") return tx("unnamed_avatar", "User Avatar") + suffix
    if (type === "notif_badge") return tx("unnamed_notif_badge", "Notifications Badge") + suffix
    if (type === "notif_list") return tx("unnamed_notif_list", "Notifications List") + suffix
    if (type === "notif_icon") return tx("unnamed_notif_icon", "Notification Icon") + " " + num
    if (type === "status_pill") return tx("unnamed_status_pill", "Status Pill") + " " + num
    return tx("unnamed_element", "Element") + " " + num
}

function getViewportCenterRatio(screenWidth, screenHeight, activeScreen, canvasZoom, canvasPanX, canvasPanY) {
    var sW = (typeof screenWidth === "number" && !isNaN(screenWidth) && screenWidth > 0) ? screenWidth : (activeScreen ? activeScreen.width : 1920)
    var sH = (typeof screenHeight === "number" && !isNaN(screenHeight) && screenHeight > 0) ? screenHeight : (activeScreen ? activeScreen.height : 1080)
    var zoom = (typeof canvasZoom === "number" && !isNaN(canvasZoom) && canvasZoom > 0.05) ? canvasZoom : 1.0
    var panX = (typeof canvasPanX === "number" && !isNaN(canvasPanX)) ? canvasPanX : 0.0
    var panY = (typeof canvasPanY === "number" && !isNaN(canvasPanY)) ? canvasPanY : 0.0

    var canvasCenterX = (sW / 2.0 - panX) / zoom
    var canvasCenterY = (sH / 2.0 - panY) / zoom

    return {
        x: Number((canvasCenterX / sW).toFixed(4)),
        y: Number((canvasCenterY / sH).toFixed(4))
    }
}

function createObjectByType(opts) {
    var t = opts.type || "clock"
    var objects = opts.objects || []
    var center = opts.center || { x: 0.5, y: 0.5 }
    var activeScreen = opts.activeScreen
    var primaryScreen = opts.primaryScreen
    var WidgetRegistry = opts.WidgetRegistry
    var Theme = opts.Theme
    var LockGradientUtils = opts.LockGradientUtils
    var fontWeights = opts.fontWeights || { medium: 50, normal: 25, bold: 75 }

    var dims = WidgetRegistry.getDefaultDimensions(t)
    var targetScreenVal = "primary"
    var targetScreenDescVal = ""
    if (activeScreen) {
        targetScreenVal = (activeScreen === primaryScreen) ? "primary" : (activeScreen.name || "primary")
        targetScreenDescVal = activeScreen.description || activeScreen.model || ""
    }

    return {
        id: opts.id || (t + "_" + Date.now()),
        type: t,
        name: opts.name || getDefaultNameForType(objects, t, opts.i18n),
        zIndex: opts.zIdx !== undefined ? opts.zIdx : (objects.length + 1),
        visible: true,
        locked: false,
        groupId: null,
        collapsed: false,
        childrenIds: [],
        isMaskGroup: false,
        isMask: t === "wallpaper_mask",
        depthCutoutMode: "normal",
        depthCutoutThreshold: 50,
        maskModelName: "birefnet-general",
        invertMask: false,
        maskChoke: 1.5,
        maskFeather: 0.0,
        maskTargetId: null,
        maskTargetIds: [],
        maskCollapsed: false,
        targetScreen: targetScreenVal,
        targetScreenDesc: targetScreenDescVal,
        focusMode: "always",
        responsiveScale: true,
        scaleMode: "fitMin",
        positionMode: "ratio",
        anchorX: 0.5,
        anchorY: 0.5,
        anchorOffsetX: 0.0,
        anchorOffsetY: 0.0,
        posX_ratio: center.x,
        posY_ratio: (t === "password_input" || t === "password_submit") ? 0.60 : (t === "auth_feedback" ? 0.66 : (WidgetRegistry.isPowerButton(t) ? 0.90 : (t === "wallpaper_mask" ? 0.50 : center.y))),
        baseWidth: dims.width,
        baseHeight: dims.height,
        scaleX: 1.0,
        scaleY: 1.0,
        uniformScale: 1.0,
        rotation: 0.0,
        pivotX: 0.5,
        pivotY: 0.5,
        perspectiveX: 0.0,
        perspectiveY: 0.0,
        perspectiveDistance: 800.0,
        elementOpacity: 1.0,
        shapeType: "rectangle",
        radiusUniform: 16.0,
        radiusIndependent: false,
        radiusTopLeft: 16.0,
        radiusTopRight: 16.0,
        radiusBottomRight: 16.0,
        radiusBottomLeft: 16.0,
        fillAlpha: 1.0,
        polygonSides: 3,
        polygonRadius: 0.0,
        circleStart: 0.0,
        circleSweep: 360.0,
        circleRatio: 0.0,
        starPoints: 5,
        starRatio: 0.382,
        starRadius: 0.0,
        glyphOffsetY: 0.0,
        glyphOffsetX: 0.0,
        parallaxFollow: false,
        parallaxFactor: 1.0,
        fontChoice: 0,
        useSystemFont: false,
        customFontFamily: "",
        fontWeight: (t === "date" || t === "weather_temp" || t === "auth_feedback" || t === "media_artist" || t === "media_lyrics" || t === "status_pill" || t === "notif_badge" || t === "progress_widget")
            ? fontWeights.medium
            : ((t === "password_input" || t === "media_position" || t === "media_duration") ? fontWeights.normal : fontWeights.bold),
        fontItalic: false,
        baseFontSize: t === "password_input" ? 20 : ((t === "date" || t === "weather_temp") ? 32 : (t === "custom_text" ? 24 : (t === "auth_feedback" || t === "media_lyrics" ? 16 : (t === "media_title" ? 20 : (t === "media_artist" ? 16 : (t === "media_position" || t === "media_duration" ? 14 : (t === "status_pill" || t === "notif_badge" || t === "progress_widget" ? 12 : 110))))))),
        timeFormat: 0,
        dateFormat: 0,
        customContent: (t === "auth_feedback") ? "" : "Quickshell Lockscreen",
        letterSpacing: t === "password_input" ? 3.0 : (t === "auth_feedback" ? 0.5 : 0.0),
        textAlign: "center",
        wrongPasswordColor: Theme.danger ?? "#ff5555",
        capsLockColor: Theme.warning ?? "#f5a97f",
        actionRequiredColor: Theme.warning ?? "#fab387",
        shakeOnFail: true,
        previewState: "fail",
        wrongPasswordText: "",
        capsLockText: "",
        actionRequiredText: "",
        hideWhenNoCover: false,
        hideWhenNoMedia: false,
        visibleCondition: "",
        coverPlaceholderColor: Theme.surface ?? "#2a2a2a",
        isCustomCoverColor: false,
        mediaAction: (t === "media_prev") ? "prev" : ((t === "media_next") ? "next" : ((t === "media_shuffle") ? "shuffle" : ((t === "media_loop") ? "loop" : "play_pause"))),
        textColorChoice: (t === "shape" || t === "media_art" || t === "notif_badge" || t === "status_pill") ? "surface" : ((t === "password_submit" || t === "progress_widget" || t === "user_avatar" || WidgetRegistry.isPowerButton(t) || WidgetRegistry.isMediaButton(t)) ? "accent" : "text"),
        powerAction: (t === "power_shutdown") ? "shutdown" : ((t === "power_reboot") ? "reboot" : ((t === "power_suspend") ? "suspend" : ((t === "power_logout") ? "logout" : "shutdown"))),
        iconName: (t === "power_shutdown") ? "shutdown.svg" : ((t === "power_reboot") ? "reboot.svg" : ((t === "power_suspend") ? "suspend.svg" : ((t === "power_logout") ? "logout.svg" : ((t === "media_prev") ? "skip-back.svg" : ((t === "media_play_pause") ? "play.svg" : ((t === "media_next") ? "skip-forward.svg" : ((t === "media_shuffle") ? "shuffle.svg" : ((t === "media_loop") ? "repeat.svg" : ((t === "media_art") ? "music-note.svg" : "send.svg"))))))))),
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
        isNotifTemplateGroup: false,
        hoverPressEffects: true,
        autoFingerprintIcon: true,
        isCustomColor: false,
        customHex: "#ffffff",
        customHue: 0.0,
        customSat: 0.0,
        customVal: 1.0,
        strokeEnabled: (t === "user_avatar"),
        strokeWidth: t === "shape" ? 1.5 : 2.0,
        strokeColorChoice: (t === "shape" || t === "user_avatar") ? "accent" : "black",
        isCustomStrokeColor: false,
        customStrokeHex: "#000000",
        customStrokeHue: 0.0,
        customStrokeSat: 0.0,
        customStrokeVal: 0.0,
        gradient: LockGradientUtils.createDefaultGradient("accent", "color4", false, "linear"),
        strokeGradient: LockGradientUtils.createDefaultGradient("accent", "text", false, "linear"),
        shadowEnabled: false,
        shadowOffsetX: 4.0,
        shadowOffsetY: 6.0,
        shadowBlur: 0.5,
        shadowColorChoice: "black",
        isCustomShadowColor: false,
        customShadowHex: "#000000",
        customShadowHue: 0.0,
        customShadowSat: 0.0,
        customShadowVal: 0.0,
        customShadowAlpha: 0.85,
        blurEnabled: false,
        blurAmount: 0.85,
        blurMax: 48.0,
        glassTintOpacity: 0.35,
        liquidGlassEnabled: false,
        liquidBezel: 18.0,
        liquidThickness: 24.0,
        liquidIor: 1.5,
        liquidDispersion: 0.06,
        liquidFrost: 1.5,
        liquidSaturation: 1.25,
        liquidRim: 0.75,
        liquidLightAngle: 315.0,
        liquidTintAmount: 0.12,
        isPasswordShapesGroup: false,
        passwordInputId: "",
        useCustomShapes: false,
        glyphGroupId: "",
        glyphDistribution: "cycle",
        glyphSize: 14,
        glyphSpacing: 10,
        expressions: {},
        alias: "",
        state: {},
        hitbox: {},
        actions: {},
        motion: {},
        fadeInMs: 150,
        fadeOutMs: 150,
        fadeDelayMs: 0
    }
}

/**
 * Crea un grupo plantilla editable de tarjeta de notificación y sus elementos hijos
 * ({notif.app}, {notif.time}, {notif.title}, {notif.content}, iconos y botón opcional de descartar).
 */
function createNotifTemplateGroupObjects(opts) {
    var objects = opts.objects || []
    var tx = function(key, fallback) {
        if (opts.i18n) return opts.i18n.t("lockscreen.widgets." + key, fallback)
        return fallback
    }
    var baseZ = (opts.baseZ !== undefined) ? opts.baseZ : (objects.length + 1)
    var stamp = Date.now()
    var grpId = "group_notif_tpl_" + stamp

    var refX = (opts.center && opts.center.x !== undefined) ? Number(opts.center.x) : 0.5
    var refY = (opts.center && opts.center.y !== undefined) ? Number(opts.center.y) : 0.5
    var grpCenter = {
        x: Number(Math.max(0.18, Math.min(0.82, refX >= 0.5 ? refX - 0.24 : refX + 0.24)).toFixed(4)),
        y: Number(Math.max(0.15, Math.min(0.85, refY)).toFixed(4))
    }

    function mkChild(type, suffixId, name, zOff, patch) {
        var o = createObjectByType(Object.assign({}, opts, {
            id: "ntpl_" + suffixId + "_" + stamp,
            type: type,
            name: name,
            zIdx: baseZ + zOff,
            center: grpCenter
        }))
        o.groupId = grpId
        for (var k in patch) {
            if (Object.prototype.hasOwnProperty.call(patch, k)) {
                o[k] = patch[k]
            }
        }
        return o
    }

    var bgShape = mkChild("shape", "bg", tx("notif_tpl_bg", "Card Background"), 1, {
        groupOffsetX: 0,
        groupOffsetY: 0,
        baseWidth: 340,
        baseHeight: 88,
        shapeType: "rectangle",
        radiusUniform: 18,
        textColorChoice: "surface",
        fillAlpha: 0.78,
        strokeEnabled: true,
        strokeWidth: 1.0,
        strokeColorChoice: "accent"
    })
    var appIcon = mkChild("notif_icon", "appicon", tx("notif_tpl_appicon", "App Icon"), 2, {
        groupOffsetX: -135,
        groupOffsetY: 0,
        baseWidth: 42,
        baseHeight: 42,
        notifImageRole: "appIcon",
        hideWhenEmpty: false,
        radiusUniform: 12,
        textColorChoice: "accent",
        fillAlpha: 0.22
    })
    var metaText = mkChild("custom_text", "meta", tx("notif_tpl_meta", "App & Time"), 3, {
        groupOffsetX: -12,
        groupOffsetY: -22,
        baseWidth: 190,
        baseHeight: 16,
        customContent: "{notif.app} · {notif.time}",
        baseFontSize: 11,
        fontWeight: (opts.fontWeights && opts.fontWeights.medium) ? opts.fontWeights.medium : 50,
        textColorChoice: "muted",
        textAlign: "left"
    })
    var titleText = mkChild("custom_text", "title", tx("notif_tpl_title", "Title"), 4, {
        groupOffsetX: -12,
        groupOffsetY: -2,
        baseWidth: 190,
        baseHeight: 20,
        customContent: "{notif.title}",
        baseFontSize: 14,
        fontWeight: (opts.fontWeights && opts.fontWeights.bold) ? opts.fontWeights.bold : 75,
        textColorChoice: "text",
        textAlign: "left"
    })
    var bodyText = mkChild("custom_text", "body", tx("notif_tpl_body", "Content"), 5, {
        groupOffsetX: -12,
        groupOffsetY: 20,
        baseWidth: 190,
        baseHeight: 26,
        customContent: "{notif.content}",
        baseFontSize: 12,
        fontWeight: (opts.fontWeights && opts.fontWeights.normal) ? opts.fontWeights.normal : 25,
        textColorChoice: "subtext",
        textAlign: "left"
    })
    var imgPreview = mkChild("notif_icon", "image", tx("notif_tpl_image", "Attachment Image"), 6, {
        groupOffsetX: 112,
        groupOffsetY: 4,
        baseWidth: 44,
        baseHeight: 44,
        notifImageRole: "image",
        hideWhenEmpty: true,
        radiusUniform: 10,
        textColorChoice: "surface",
        fillAlpha: 0.25
    })
    var dismissBtn = mkChild("custom_text", "dismiss", tx("notif_tpl_dismiss", "Dismiss Button"), 7, {
        groupOffsetX: 150,
        groupOffsetY: -26,
        baseWidth: 22,
        baseHeight: 22,
        customContent: "×",
        baseFontSize: 15,
        fontWeight: (opts.fontWeights && opts.fontWeights.bold) ? opts.fontWeights.bold : 75,
        textColorChoice: "muted",
        textAlign: "center",
        visibleCondition: "canDismissNotif",
        actions: { onTap: "notif(\"dismiss\")" }
    })

    var grp = createObjectByType(Object.assign({}, opts, {
        id: grpId,
        type: "group",
        name: opts.name || tx("notif_tpl_group", "Notification Card Template"),
        zIdx: baseZ,
        center: grpCenter
    }))
    grp.isNotifTemplateGroup = true
    grp.baseWidth = 340
    grp.baseHeight = 88
    grp.childrenIds = [bgShape.id, appIcon.id, metaText.id, titleText.id, bodyText.id, imgPreview.id, dismissBtn.id]

    return {
        group: grp,
        children: [bgShape, appIcon, metaText, titleText, bodyText, imgPreview, dismissBtn]
    }
}

/**
 * Crea un grupo prearmado de Reloj Analógico compuesto enteramente por figuras editables
 * (esfera, anillo interior, marcas 12/3/6/9, agujas horaria/minutero/segundero y eje central).
 */
function createAnalogClockGroup(opts) {
    var objects = opts.objects || []
    var tx = function(key, fallback) {
        if (opts.i18n) return opts.i18n.t("lockscreen.widgets." + key, fallback)
        return fallback
    }
    var baseZ = (opts.baseZ !== undefined) ? opts.baseZ : (objects.length + 1)
    var stamp = Date.now()
    var grpId = "group_analog_" + stamp
    var grpCenter = opts.center || { x: 0.5, y: 0.5 }

    function mkPart(suffixId, name, zOff, patch) {
        var o = createObjectByType(Object.assign({}, opts, {
            id: "aclk_" + suffixId + "_" + stamp,
            type: "shape",
            name: name,
            zIdx: baseZ + zOff,
            center: grpCenter
        }))
        o.groupId = grpId
        for (var k in patch) {
            if (Object.prototype.hasOwnProperty.call(patch, k)) {
                o[k] = patch[k]
            }
        }
        return o
    }

    var dial = mkPart("dial", tx("aclk_dial", "Clock Dial"), 1, {
        groupOffsetX: 0, groupOffsetY: 0,
        baseWidth: 220, baseHeight: 220,
        shapeType: "circle", textColorChoice: "surface", fillAlpha: 0.55,
        strokeEnabled: true, strokeWidth: 1.5, strokeColorChoice: "accent"
    })
    var innerRing = mkPart("ring", tx("aclk_ring", "Inner Ring"), 2, {
        groupOffsetX: 0, groupOffsetY: 0,
        baseWidth: 196, baseHeight: 196,
        shapeType: "circle", textColorChoice: "text", fillAlpha: 0.0,
        strokeEnabled: true, strokeWidth: 1.0, strokeColorChoice: "muted"
    })
    var tick12 = mkPart("t12", tx("aclk_t12", "Marker 12h"), 3, {
        groupOffsetX: 0, groupOffsetY: -86,
        baseWidth: 4, baseHeight: 14, radiusUniform: 2,
        shapeType: "rectangle", textColorChoice: "accent", fillAlpha: 0.95
    })
    var tick6 = mkPart("t6", tx("aclk_t6", "Marker 6h"), 4, {
        groupOffsetX: 0, groupOffsetY: 88,
        baseWidth: 4, baseHeight: 10, radiusUniform: 2,
        shapeType: "rectangle", textColorChoice: "muted", fillAlpha: 0.75
    })
    var tick3 = mkPart("t3", tx("aclk_t3", "Marker 3h"), 5, {
        groupOffsetX: 88, groupOffsetY: 0,
        baseWidth: 10, baseHeight: 4, radiusUniform: 2,
        shapeType: "rectangle", textColorChoice: "muted", fillAlpha: 0.75
    })
    var tick9 = mkPart("t9", tx("aclk_t9", "Marker 9h"), 6, {
        groupOffsetX: -88, groupOffsetY: 0,
        baseWidth: 10, baseHeight: 4, radiusUniform: 2,
        shapeType: "rectangle", textColorChoice: "muted", fillAlpha: 0.75
    })
    var hourHand = mkPart("hour", tx("aclk_hour", "Hour Hand"), 7, {
        groupOffsetX: 0, groupOffsetY: -16,
        baseWidth: 7, baseHeight: 48, radiusUniform: 3.5,
        shapeType: "rectangle", textColorChoice: "text", fillAlpha: 1.0,
        expressions: {
            groupOffsetX: "sin(timeHour(true) * 0.0174533) * 16",
            groupOffsetY: "-cos(timeHour(true) * 0.0174533) * 16",
            rotation: "timeHour(true)"
        }
    })
    var minHand = mkPart("min", tx("aclk_min", "Minute Hand"), 8, {
        groupOffsetX: 0, groupOffsetY: -25,
        baseWidth: 5, baseHeight: 70, radiusUniform: 2.5,
        shapeType: "rectangle", textColorChoice: "text", fillAlpha: 0.95,
        expressions: {
            groupOffsetX: "sin(timeMinute(true) * 0.0174533) * 25",
            groupOffsetY: "-cos(timeMinute(true) * 0.0174533) * 25",
            rotation: "timeMinute(true)"
        }
    })
    var secHand = mkPart("sec", tx("aclk_sec", "Second Hand"), 9, {
        groupOffsetX: 0, groupOffsetY: -26,
        baseWidth: 2, baseHeight: 84, radiusUniform: 1.0,
        shapeType: "rectangle", textColorChoice: "accent", fillAlpha: 1.0,
        expressions: {
            groupOffsetX: "sin(timeSecond(false) * 0.0174533) * 26",
            groupOffsetY: "-cos(timeSecond(false) * 0.0174533) * 26",
            rotation: "timeSecond(false)"
        }
    })
    var centerCap = mkPart("cap", tx("aclk_cap", "Center Pivot"), 10, {
        groupOffsetX: 0, groupOffsetY: 0,
        baseWidth: 12, baseHeight: 12,
        shapeType: "circle", textColorChoice: "accent", fillAlpha: 1.0
    })

    var parts = [dial, innerRing, tick12, tick6, tick3, tick9, hourHand, minHand, secHand, centerCap]
    var grp = createObjectByType(Object.assign({}, opts, {
        id: grpId,
        type: "group",
        name: opts.name || tx("analog_clock_group", "Analog Clock"),
        zIdx: baseZ,
        center: grpCenter
    }))
    grp.baseWidth = 220
    grp.baseHeight = 220
    grp.groupWidth = 220
    grp.groupHeight = 220
    grp.childrenIds = parts.map(function(p) { return p.id })

    return { group: grp, children: parts }
}
