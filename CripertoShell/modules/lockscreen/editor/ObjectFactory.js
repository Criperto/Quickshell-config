.pragma library

function getDefaultNameForType(objects, type) {
    var count = 0
    for (var i = 0; i < objects.length; i++) {
        if (objects[i].type === type) count++
    }
    var num = count + 1
    var suffix = count > 0 ? (" " + num) : ""
    if (type === "clock") return "Reloj " + num
    if (type === "date") return "Fecha " + num
    if (type === "custom_text") return "Texto " + num
    if (type === "auth_feedback") return "Mensaje de Autenticación" + suffix
    if (type === "shape") return "Forma " + num
    if (type === "group") return "Grupo " + num
    if (type === "battery") return "Batería " + num
    if (type === "media") return "Reproductor " + num
    if (type === "wallpaper_mask") return "Recorte de Fondo" + suffix
    if (type === "password_input") return "Campo Contraseña" + suffix
    if (type === "password_submit") return "Botón Enviar" + suffix
    if (type === "power_shutdown") return "Botón Apagar" + suffix
    if (type === "power_reboot") return "Botón Reiniciar" + suffix
    if (type === "power_suspend") return "Botón Suspender" + suffix
    if (type === "power_logout") return "Botón Cerrar Sesión" + suffix
    if (type === "power_button") return "Botón de Energía " + num
    if (type === "media_art") return "Portada de Música" + suffix
    if (type === "media_title") return "Título de Canción" + suffix
    if (type === "media_artist") return "Artista de Canción" + suffix
    if (type === "media_position") return "Tiempo Actual" + suffix
    if (type === "media_duration") return "Duración Total" + suffix
    if (type === "media_prev") return "Pista Anterior" + suffix
    if (type === "media_play_pause") return "Reproducir / Pausar" + suffix
    if (type === "media_next") return "Pista Siguiente" + suffix
    if (type === "media_shuffle") return "Modo Aleatorio" + suffix
    if (type === "media_loop") return "Modo Repetir" + suffix
    if (type === "weather_temp") return "Temperatura " + num
    if (type === "weather_icon") return "Icono de Clima " + num
    if (type === "progress_widget") return "Medidor / Progreso " + num
    if (type === "media_lyrics") return "Letra Canción" + suffix
    if (type === "user_avatar") return "Avatar Usuario" + suffix
    if (type === "notif_badge") return "Badge Notificaciones" + suffix
    if (type === "status_pill") return "Píldora de Estado " + num
    return "Elemento " + num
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
    if (activeScreen) {
        targetScreenVal = (activeScreen === primaryScreen) ? "primary" : (activeScreen.name || "primary")
    }

    return {
        id: opts.id || (t + "_" + Date.now()),
        type: t,
        name: opts.name || getDefaultNameForType(objects, t),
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
        focusMode: "always",
        responsiveScale: true,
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
        customContent: "Quickshell Lockscreen",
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
        hoverPressEffects: true,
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
