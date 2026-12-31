import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import CripertoShell 1.0
import ".."
import "../LockAuthMessages.js" as LockAuthMessages

WidgetWrapper {
    id: root

    property var clockData: null
    objectData: clockData

    property var context: null
    property alias timeTextItem: timeTextItem

    readonly property bool isAuthFeedback: root.objType === "auth_feedback"
    readonly property bool isWrongPassword: LockEnv.hasSimOverride("isWrongPassword") ? LockEnv.isWrongPassword : (root.context ? (root.context.showFailure ?? false) : false)
    readonly property bool isCapsLockOn: (LockEnv.hasSimOverride("isCapsLock") || LockEnv.hasSimOverride("capsLockActive")) ? LockEnv.capsLockActive : (root.context ? (root.context.capsLockActive ?? false) : false)
    readonly property string pendingPowerAction: LockEnv.hasSimOverride("pendingPowerAction") ? LockEnv.pendingPowerAction : (root.context ? (root.context.pendingPowerAction ?? "") : "")
    readonly property bool hasPendingPowerAction: pendingPowerAction !== ""
    readonly property string _rawAuthCustom: (isAuthFeedback && effectiveData) ? String(effectiveData.customContent ?? "") : ""
    readonly property bool isComposableAuth: isAuthFeedback && _rawAuthCustom.trim() !== "" && _rawAuthCustom !== "Quickshell Lockscreen"

    property real _authShakeRawX: 0
    readonly property real authShakeX: _authShakeRawX * root.effectiveMonitorScale

    Connections {
        target: root.context
        function onShowFailureChanged() {
            if (root.isAuthFeedback && root.context && root.context.showFailure) {
                var doShake = effectiveData ? (effectiveData.shakeOnFail !== false) : true
                if (doShake && LockEnv.animationsAllowed && !LockEnv.gamemodeActive) {
                    authShakeAnim.restart()
                }
            }
        }
    }

    SequentialAnimation {
        id: authShakeAnim
        NumberAnimation { target: root; property: "_authShakeRawX"; to: -10; duration: 50; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "_authShakeRawX"; to:  10; duration: 50; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "_authShakeRawX"; to:  -8; duration: 50; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "_authShakeRawX"; to:   8; duration: 50; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "_authShakeRawX"; to:  -4; duration: 40; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "_authShakeRawX"; to:   0; duration: 40; easing.type: Easing.InQuad }
    }

    // Propiedades multimedia y tiempo (hereda effectiveData, playerOverride, player, hasPlayer de WidgetWrapper)
    readonly property bool isPlaying: hasPlayer && (player.playbackState === 1 || (typeof MprisPlaybackState !== "undefined" && player.playbackState === MprisPlaybackState.Playing))
    readonly property bool isMediaText: objType === "media_title" || objType === "media_artist" || objType === "media_position" || objType === "media_duration"

    property int _posTick: 0
    Timer {
        id: positionTimer
        interval: 1000
        running: Boolean(root.visible && root.objType === "media_position" && root.playerOverride !== undefined && root.isPlaying && !LockEnv.gamemodeActive)
        repeat: true
        onTriggered: root._posTick++
    }

    function formatSeconds(totalSec) {
        if (isNaN(totalSec) || totalSec <= 0) return "00:00"
        var s = Math.floor(totalSec)
        var hrs = Math.floor(s / 3600)
        var mins = Math.floor((s % 3600) / 60)
        var secs = s % 60
        if (hrs > 0) {
            return hrs + ":" + String(mins).padStart(2, '0') + ":" + String(secs).padStart(2, '0')
        }
        return String(mins).padStart(2, '0') + ":" + String(secs).padStart(2, '0')
    }

    readonly property var currentDate: TimeProvider.currentDate


    // Formateador de Fecha Localizada (Reutiliza languages/<lang>/common.json)
    function getLocalizedDateString(d, formatIdx) {
        var _lang = I18n.currentLanguage
        var dateObj = d || root.currentDate
        var dayOfWeek = dateObj.getDay()
        var dayOfMonth = dateObj.getDate()
        var monthIdx = dateObj.getMonth()
        var year = dateObj.getFullYear()

        var daysLong = I18n.tArr("common.calendar.days_long") || []
        var monthsLong = I18n.tArr("common.calendar.months_long") || []
        var monthsTitle = I18n.tArr("common.calendar.months_title") || []
        var ofWord = I18n.t("common.calendar.of", "of")

        var dayName = (daysLong.length > dayOfWeek) ? daysLong[dayOfWeek] : ""
        var monthName = (monthsLong.length > monthIdx) ? monthsLong[monthIdx] : ""
        var monthTitle = (monthsTitle.length > monthIdx) ? monthsTitle[monthIdx] : ""

        if (formatIdx === 1) {
            // "31/08/2026"
            var dd = String(dayOfMonth).padStart(2, '0')
            var mm = String(monthIdx + 1).padStart(2, '0')
            return dd + "/" + mm + "/" + year
        }
        if (formatIdx === 2) {
            // "Agosto 31, 2026"
            return monthTitle + " " + dayOfMonth + ", " + year
        }
        // Formato 0 por defecto: "Lunes, 31 de agosto"
        return dayName + ", " + dayOfMonth + " " + ofWord + " " + monthName
    }

    property int _cmdRev: 0
    Connections {
        target: LockExpressionEngine
        function onCommandsUpdated() {
            root._cmdRev++
        }
    }

    // Texto / Contenido a Renderizar según Tipo de Objeto
    readonly property string objType: root.clockData ? (root.clockData.type ?? "clock") : (effectiveData ? (effectiveData.type ?? effectiveData.objectType ?? "clock") : "clock")

    readonly property bool isNotifTemplateItem: {
        var d = effectiveData
        if (!d || !root.stateRef) return false
        if (d.isNotifTemplateGroup === true) return true
        var objs = root.stateRef.objects || []
        var referenced = {}
        for (var i = 0; i < objs.length; i++) {
            var o = objs[i]
            if (o && o.type === "notif_list" && o.templateGroupId) referenced[o.templateGroupId] = true
        }
        if (referenced[d.id] === true) return true
        var cur = d
        var guard = 0
        while (cur && cur.groupId && guard++ < 64) {
            var p = root.stateRef.getObjectById(cur.groupId)
            if (!p) break
            if (p.isNotifTemplateGroup === true || referenced[p.id] === true) return true
            cur = p
        }
        return false
    }

    readonly property string displayString: {
        if (objType === "date") {
            var df = effectiveData ? (effectiveData.dateFormat ?? 0) : 0
            return root.getLocalizedDateString(root.currentDate, df)
        }
        if (objType === "custom_text") {
            var _ = root._cmdRev
            var _ctxRev = LockExpressionEngine.contextRevision
            var rawTxt = effectiveData ? (effectiveData.customContent ?? effectiveData.customText ?? "Quickshell Lockscreen") : "Quickshell Lockscreen"
            var textCtx = {
                screenName: root.screenName,
                screenW: root.screenWidth,
                screenH: root.screenHeight,
                surfaceW: root.screenWidth,
                surfaceH: root.screenHeight,
                aspectRatio: root.aspectRatio,
                isPortrait: root.isPortrait,
                isFocusedScreen: root.isFocusedScreen
            }
            var withCmds = LockExpressionEngine.interpolateCommands(rawTxt, root.isNotifTemplateItem)
            var withExpr = LockExpressionEngine.interpolateTextExpressions(withCmds, textCtx, null)
            return LockExpressionEngine.interpolateMacros(withExpr, null)
        }
        if (objType === "weather_temp") {
            if (root.isEditMode && (!WeatherConfig.enabled || WeatherService.currentTemp === undefined || isNaN(WeatherService.currentTemp))) {
                return WeatherConfig.tempUnit === "fahrenheit" ? "68°" : "20°"
            }
            if (WeatherService.currentTemp !== undefined && !isNaN(WeatherService.currentTemp)) {
                return Math.round(WeatherService.currentTemp) + "°"
            }
            return "--°"
        }
        if (objType === "auth_feedback") {
            var _lang = I18n.currentLanguage
            var _aCtxRev = LockExpressionEngine.contextRevision
            var _aCmdRev = root._cmdRev
            var wrongOv = effectiveData && effectiveData.wrongPasswordText ? effectiveData.wrongPasswordText : ""
            var capsOv = effectiveData && effectiveData.capsLockText ? effectiveData.capsLockText : ""
            var actOv = effectiveData && effectiveData.actionRequiredText ? effectiveData.actionRequiredText : ""

            if (root.isComposableAuth) {
                var overrides = {
                    wrongPasswordText: wrongOv,
                    capsLockText: capsOv,
                    actionRequiredText: actOv
                }
                var authExprCtx = {
                    screenName: root.screenName,
                    screenW: root.screenWidth,
                    screenH: root.screenHeight,
                    surfaceW: root.screenWidth,
                    surfaceH: root.screenHeight,
                    aspectRatio: root.aspectRatio,
                    isPortrait: root.isPortrait,
                    isFocusedScreen: root.isFocusedScreen
                }
                var evaluated = LockExpressionEngine.interpolateMacros(
                    LockExpressionEngine.interpolateTextExpressions(
                        LockExpressionEngine.interpolateCommands(root._rawAuthCustom),
                        authExprCtx,
                        overrides
                    ),
                    overrides
                )
                if (evaluated === "" && root.isEditMode && !root.isInteractivePreview) {
                    var pv = effectiveData ? (effectiveData.previewState ?? "fail") : "fail"
                    if (pv === "caps") return capsOv !== "" ? capsOv : I18n.t("lockscreen.capslock_on", "⇪ Caps Lock active")
                    if (pv === "action") return LockAuthMessages.formatActionMessage("shutdown", actOv, I18n)
                    if (pv === "pam") return I18n.t("lockscreen.editor.auth_feedback.preview_pam_sample", "PAM: Authentication notice")
                    if (pv === "fingerprint") return I18n.t("lockscreen.fp_ready", "Fingerprint ready")
                    return wrongOv !== "" ? wrongOv : I18n.t("lockscreen.wrong_password", "Incorrect password")
                }
                return evaluated
            }

            if (root.isEditMode && !root.isInteractivePreview) {
                var pState = effectiveData ? (effectiveData.previewState ?? "fail") : "fail"
                if (pState === "caps") {
                    return capsOv !== "" ? capsOv : I18n.t("lockscreen.capslock_on", "⇪ Caps Lock active")
                }
                if (pState === "action") {
                    return LockAuthMessages.formatActionMessage("shutdown", actOv, I18n)
                }
                if (pState === "pam") {
                    return LockEnv.pamMessage !== "" ? LockEnv.pamMessage : I18n.t("lockscreen.editor.auth_feedback.preview_pam_sample", "PAM: Authentication notice")
                }
                if (pState === "fingerprint") {
                    return LockExpressionEngine.resolveTextMacro("$FINGERPRINT", overrides) || I18n.t("lockscreen.fp_ready", "Fingerprint ready")
                }
                return wrongOv !== "" ? wrongOv : I18n.t("lockscreen.wrong_password", "Incorrect password")
            }
            if (root.isWrongPassword) {
                return wrongOv !== "" ? wrongOv : I18n.t("lockscreen.wrong_password", "Incorrect password")
            }
            if (LockEnv.lockoutSeconds > 0) {
                return LockExpressionEngine.resolveTextMacro("$FAILLOCK", null)
            }
            if (LockEnv.pamMessage !== "") {
                return LockEnv.pamMessage
            }
            if (root.hasPendingPowerAction) {
                return LockAuthMessages.formatActionMessage(root.pendingPowerAction, actOv, I18n)
            }
            if (root.isCapsLockOn) {
                return capsOv !== "" ? capsOv : I18n.t("lockscreen.capslock_on", "⇪ Caps Lock active")
            }
            if (LockEnv.fingerprintAvailable && (LockEnv.fingerprintState === "no_match" || LockEnv.fingerprintState === "error")) {
                return LockExpressionEngine.resolveTextMacro("$FINGERPRINT", null)
            }
            return ""
        }
        if (objType === "media_title") {
            if (root.hasPlayer) {
                return (root.player.trackTitle && root.player.trackTitle !== "") ? root.player.trackTitle : I18n.t("lockscreen.media_no_playback", "No Playback")
            }
            if (root.isEditMode) return "Never Gonna Give You Up"
            return I18n.t("lockscreen.media_no_playback", "No Playback")
        }
        if (objType === "media_artist") {
            if (root.hasPlayer) {
                return root.player.trackArtist ?? ""
            }
            if (root.isEditMode) return "Rick Astley"
            return ""
        }
        if (objType === "media_position") {
            var _tick = root._posTick
            if (root.hasPlayer) {
                var p = (root.player.position !== undefined) ? root.player.position : 0
                return root.formatSeconds(p)
            }
            if (root.isEditMode) return "01:15"
            return "00:00"
        }
        if (objType === "media_duration") {
            if (root.hasPlayer) {
                var l = (root.player.length !== undefined && root.player.length > 0) ? root.player.length : 0
                return root.formatSeconds(l)
            }
            if (root.isEditMode) return "03:32"
            return "00:00"
        }
        // Clock por defecto
        var tf = effectiveData ? (effectiveData.timeFormat ?? 0) : 0
        if (tf === 1) return Qt.formatDateTime(root.currentDate, "hh:mm:ss")
        if (tf === 2) return Qt.formatDateTime(root.currentDate, "hh:mm AP")
        if (tf === 3) return Qt.formatDateTime(root.currentDate, "hh") // Solo Horas
        if (tf === 4) return Qt.formatDateTime(root.currentDate, "mm") // Solo Minutos
        if (tf === 5) return Qt.formatDateTime(root.currentDate, "ss") // Solo Segundos
        if (tf === 6) {
            var hh = Qt.formatDateTime(root.currentDate, "hh")
            var mm = Qt.formatDateTime(root.currentDate, "mm")
            return hh + "\n" + mm // Vertical apilado
        }
        if (tf === 7) return Qt.formatDateTime(root.currentDate, "hh").padStart(2, "0").charAt(0) // Hora 1er dígito
        if (tf === 8) return Qt.formatDateTime(root.currentDate, "hh").padStart(2, "0").charAt(1) // Hora 2do dígito
        if (tf === 9) return Qt.formatDateTime(root.currentDate, "mm").padStart(2, "0").charAt(0) // Minuto 1er dígito
        if (tf === 10) return Qt.formatDateTime(root.currentDate, "mm").padStart(2, "0").charAt(1) // Minuto 2do dígito
        return Qt.formatDateTime(root.currentDate, "hh:mm")
    }

    readonly property bool hasPerspective: Math.abs(objPerspX) > 0.01 || Math.abs(objPerspY) > 0.01
    readonly property bool isMediaTrackInfo: objType === "media_title" || objType === "media_artist" || objType === "media_position" || objType === "media_duration"
    readonly property bool isViewportConstrainedText: root.isMediaTrackInfo || objType === "date"
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale)
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale)
    readonly property real baseRawFontSize: effectiveData ? (effectiveData.baseFontSize ?? ((objType === "date" || objType === "weather_temp") ? 32 : (root.isMediaTrackInfo ? (objType === "media_title" ? 13 : 11) : (root.isMediaText ? 18 : 110)))) : 110
    readonly property string exprFontSize: root.getExpr("fontSize") || root.getExpr("baseFontSize")
    LockPropertyDriver {
        id: driverFontSize
        propName: "fontSize"
        baseValue: root.baseRawFontSize
        expression: root.exprFontSize
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real effBaseFontSize: root.exprFontSize !== "" ? driverFontSize.value : root.baseRawFontSize
    readonly property real renderedFontSize: Math.max(4, root.isSizeAnimating ? (effBaseFontSize * effScaleY * effectiveMonitorScale) : Math.round(effBaseFontSize * effScaleY * effectiveMonitorScale))

    // Dimensiones del Contenido (Base Desacoplada & Renderizada)
    readonly property real unscaledContentW: {
        if (root.getExpr("width") !== "" || root.getExpr("baseWidth") !== "") return driverWidth.value
        return isViewportConstrainedText
            ? Math.max(20, effectiveData ? (effectiveData.baseWidth ?? (objType === "date" ? 260 : (objType === "media_position" || objType === "media_duration" ? 60 : 218))) : (objType === "date" ? 260 : (objType === "media_position" || objType === "media_duration" ? 60 : 218)))
            : Math.max(40, Math.ceil((timeText.implicitWidth / (effScaleY * effectiveMonitorScale)) + 24))
    }
    readonly property real unscaledContentH: {
        if (root.getExpr("height") !== "" || root.getExpr("baseHeight") !== "") return driverHeight.value
        return isViewportConstrainedText
            ? Math.max(14, effectiveData ? (effectiveData.baseHeight ?? (objType === "date" ? 36 : (objType === "media_artist" || objType === "media_position" || objType === "media_duration" ? 18 : 20))) : (objType === "date" ? 36 : (objType === "media_artist" || objType === "media_position" || objType === "media_duration" ? 18 : 20)))
            : Math.max(20, Math.ceil((timeText.implicitHeight / (effScaleY * effectiveMonitorScale)) + 14))
    }

    readonly property real _clockW: isViewportConstrainedText
        ? Math.max(20, (root.isPositionAnimating || root.isSizeAnimating) ? (unscaledContentW * effScaleX * effectiveMonitorScale) : Math.round(unscaledContentW * effScaleX * effectiveMonitorScale))
        : Math.max(40, (root.isPositionAnimating || root.isSizeAnimating) ? (timeText.implicitWidth + (24 * effScaleY * effectiveMonitorScale)) : Math.ceil(timeText.implicitWidth + (24 * effScaleY * effectiveMonitorScale)))
    readonly property real _clockH: isViewportConstrainedText
        ? Math.max(14, (root.isPositionAnimating || root.isSizeAnimating) ? (unscaledContentH * effScaleY * effectiveMonitorScale) : Math.round(unscaledContentH * effScaleY * effectiveMonitorScale))
        : Math.max(20, (root.isPositionAnimating || root.isSizeAnimating) ? (timeText.implicitHeight + (14 * effScaleY * effectiveMonitorScale)) : Math.ceil(timeText.implicitHeight + (14 * effScaleY * effectiveMonitorScale)))

    contentWidth: _clockW
    contentHeight: _clockH
    unscaledContentWidth: unscaledContentW
    unscaledContentHeight: unscaledContentH
    touchWidth: Math.max(20, (root.isPositionAnimating || root.isSizeAnimating) ? (root.isViewportConstrainedText ? root.contentW : (root.contentW * (root.effScaleX / root.effScaleY))) : Math.round(root.isViewportConstrainedText ? root.contentW : (root.contentW * (root.effScaleX / root.effScaleY))))
    touchHeight: Math.max(14, (root.isPositionAnimating || root.isSizeAnimating) ? root.contentH : Math.round(root.contentH))
    objectDisplayName: (root.clockData && root.clockData.name) ? root.clockData.name : (root.clockData ? (root.clockData.type === "date" ? I18n.t("lockscreen.widgets.unnamed_date", "Date") : (root.clockData.type === "custom_text" ? I18n.t("lockscreen.widgets.unnamed_text", "Text") : (root.clockData.type === "weather_temp" ? I18n.t("lockscreen.widgets.unnamed_weather_temp", "Temperature") : (root.clockData.type === "auth_feedback" ? I18n.t("lockscreen.widgets.unnamed_auth_feedback", "Authentication Message") : (root.clockData.type === "media_title" ? I18n.t("lockscreen.widgets.unnamed_media_title", "Song Title") : (root.clockData.type === "media_artist" ? I18n.t("lockscreen.widgets.unnamed_media_artist", "Artist") : (root.clockData.type === "media_position" ? I18n.t("lockscreen.widgets.unnamed_media_pos", "Current Time") : (root.clockData.type === "media_duration" ? I18n.t("lockscreen.widgets.unnamed_media_dur", "Duration") : I18n.t("lockscreen.widgets.unnamed_clock", "Clock"))))))))) : I18n.t("lockscreen.widgets.unnamed_clock", "Clock"))


    // Marquee para Título, Artista y Fecha cuando el texto desborda el viewport
    readonly property bool trackTextOverflows: isViewportConstrainedText && (timeText.implicitWidth > (root.contentW - 4))
    readonly property real marqueeGap: Math.max(12, Math.round(36 * effScaleY * effectiveMonitorScale))
    readonly property real marqueeStride: timeText.implicitWidth + marqueeGap
    property real marqueeOffset: 0

    SequentialAnimation {
        id: trackMarqueeAnim
        running: root.trackTextOverflows && root.visible && LockEnv.animationsAllowed && !LockEnv.gamemodeActive
        loops: Animation.Infinite

        PauseAnimation { duration: 2500 }
        NumberAnimation {
            target: root
            property: "marqueeOffset"
            from: 0
            to: -root.marqueeStride
            duration: Math.max(1500, Math.round(root.marqueeStride * 14))
            easing.type: Easing.Linear
        }
        onRunningChanged: {
            if (!running) root.marqueeOffset = 0
        }
    }

    onDisplayStringChanged: {
        if (root.isViewportConstrainedText) {
            root.marqueeOffset = 0
            if (trackMarqueeAnim.running) {
                trackMarqueeAnim.restart()
            }
        }
        root._scheduleCharRecompute()
    }

    function getTrackTextX(implicitW) {
        if (root.trackTextOverflows) return root.marqueeOffset
        if (root.objTextAlign === "left") return 0
        if (root.objTextAlign === "right") return Math.max(0, root.contentW - implicitW)
        return Math.max(0, Math.round((root.contentW - implicitW) / 2))
    }


    // Tipografía y Estilo
    readonly property string objFontFamily: {
        if (!effectiveData) return Theme.fontFamily
        if (effectiveData.useSystemFont && effectiveData.customFontFamily && effectiveData.customFontFamily !== "") {
            return effectiveData.customFontFamily
        }
        var fc = effectiveData.fontChoice ?? 0
        if (fc === 0) return Theme.fontFamilyDisplay || Theme.fontFamily
        if (fc === 1) return Theme.fontFamily
        if (fc === 2) return Theme.fontFamilyRounded || Theme.fontFamily
        if (fc === 3) return "monospace"
        return (effectiveData.customFontFamily && effectiveData.customFontFamily !== "") ? effectiveData.customFontFamily : Theme.fontFamily
    }

    readonly property int objFontWeight: effectiveData ? (effectiveData.fontWeight ?? (objType === "date" ? Font.Medium : Font.Bold)) : Font.Bold
    readonly property string objStyleName: {
        if (!effectiveData) return ""
        if (effectiveData.fontStyleName && effectiveData.fontStyleName !== "") {
            return effectiveData.fontStyleName
        }
        var w = objFontWeight
        if (w === Font.Thin || w <= 100) return "Thin"
        if (w === Font.ExtraLight || w <= 200) return "Ultralight"
        if (w === Font.Light || w <= 300) return "Light"
        if (w === Font.Normal || w <= 400) return "Regular"
        if (w === Font.Medium || w <= 500) return "Medium"
        if (w === Font.DemiBold || w <= 600) return "Semibold"
        if (w === Font.Bold || w <= 700) return "Bold"
        if (w === Font.ExtraBold || w <= 800) return "Heavy"
        if (w === Font.Black || w >= 900) return "Black"
        return ""
    }
    readonly property bool objFontItalic: effectiveData ? (effectiveData.fontItalic ?? false) : false
    readonly property real baseLetterSpacing: effectiveData ? (effectiveData.letterSpacing ?? 0.0) : 0.0
    readonly property string exprLetterSpacing: root.getExpr("letterSpacing")
    LockPropertyDriver {
        id: driverLetterSpacing
        propName: "letterSpacing"
        baseValue: root.baseLetterSpacing
        expression: root.exprLetterSpacing
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real objLetterSpacing: (root.exprLetterSpacing !== "" ? driverLetterSpacing.value : root.baseLetterSpacing) * root.effScaleY * root.effectiveMonitorScale
    readonly property string objTextAlign: effectiveData ? (effectiveData.textAlign ?? "center") : "center"
    readonly property int effectiveHAlign: {
        if (objTextAlign === "left") return Text.AlignLeft
        if (objTextAlign === "right") return Text.AlignRight
        if (objTextAlign === "justify") return Text.AlignJustify
        return Text.AlignHCenter
    }

    // Colores
    readonly property color baseTextColor: {
        if (root.isAuthFeedback) {
            if (root.isEditMode && !root.isInteractivePreview) {
                var pState = effectiveData ? (effectiveData.previewState ?? "fail") : "fail"
                if (pState === "caps") {
                    return effectiveData && effectiveData.capsLockColor ? effectiveData.capsLockColor : Theme.warning
                }
                if (pState === "action") {
                    return effectiveData && effectiveData.actionRequiredColor ? effectiveData.actionRequiredColor : (Theme.warning || Theme.accent)
                }
                if (pState === "pam" || pState === "fingerprint") {
                    return ColorUtils.resolveColor((effectiveData && effectiveData.textColorChoice) ? effectiveData.textColorChoice : "accent")
                }
                return effectiveData && effectiveData.wrongPasswordColor ? effectiveData.wrongPasswordColor : Theme.danger
            }
            if (root.isWrongPassword) {
                return effectiveData && effectiveData.wrongPasswordColor ? effectiveData.wrongPasswordColor : Theme.danger
            }
            if (LockEnv.lockoutSeconds > 0 || (root.context && root.context.pamInfoIsError)) {
                return effectiveData && effectiveData.wrongPasswordColor ? effectiveData.wrongPasswordColor : Theme.danger
            }
            if (root.hasPendingPowerAction) {
                return effectiveData && effectiveData.actionRequiredColor ? effectiveData.actionRequiredColor : (Theme.warning || Theme.accent)
            }
            if (root.isCapsLockOn) {
                return effectiveData && effectiveData.capsLockColor ? effectiveData.capsLockColor : Theme.warning
            }
            if (root.isComposableAuth && effectiveData) {
                if (effectiveData.isCustomColor) return Qt.hsva(effectiveData.customHue ?? 0, effectiveData.customSat ?? 0, effectiveData.customVal ?? 1, 1.0)
                return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "text")
            }
            return Theme.accent || Theme.danger
        }
        if (!effectiveData) return Theme.text
        if (effectiveData.isCustomColor) return Qt.hsva(effectiveData.customHue ?? 0, effectiveData.customSat ?? 0, effectiveData.customVal ?? 1, 1.0)
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "text")
    }

    LockColorPropertyDriver {
        id: driverTextColor
        propName: "textColor"
        baseColor: root.baseTextColor
        expression: root.getExpr("textColor")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }

    readonly property color objTextColor: root.getExpr("textColor") !== "" ? driverTextColor.value : root.baseTextColor

    readonly property bool objStrokeEnabled: effectiveData ? (effectiveData.strokeEnabled ?? false) : false
    readonly property color objStrokeColor: {
        if (!effectiveData) return "#000000"
        if (effectiveData.isCustomStrokeColor) return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 0, 1.0)
        return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "black")
    }

    readonly property var effectiveFillGradient: effectiveData ? (effectiveData.gradient || null) : null
    readonly property bool hasFillGradient: Boolean(!root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled)
    readonly property var effectiveStrokeGradient: effectiveData ? (effectiveData.strokeGradient || null) : null
    readonly property bool hasStrokeGradient: Boolean(root.objStrokeEnabled && root.effectiveStrokeGradient && root.effectiveStrokeGradient.enabled)
    readonly property var effectiveGlassTintGradient: (root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled) ? root.effectiveFillGradient : null

    // Máscara y Oclusión Individual por Carácter (Smart Depth Cutout)
    property string activeWallpaperMaskPath: ""
    property string depthCutoutMode: "normal"
    property real depthCutoutThreshold: 0.5
    property string charPassMode: "all" // "all" | "under" | "over"
    property var charSplitOverride: null
    property bool surfaceElementsReady: true
    readonly property bool isCharPassFiltered: root.charPassMode === "under" || root.charPassMode === "over"

    TextMetrics {
        id: charPrefixMetrics
        font: timeText.font
    }
    FontMetrics {
        id: charFontMetrics
        font: timeText.font
    }

    property var _charHysteresisMap: ({})
    property var _computedCharDepth: ({ chars: [], anyOver: false, allOver: false, mixed: false, maxOcclusion: 0.0 })
    readonly property var charDepthEvaluation: root.charSplitOverride ? root.charSplitOverride : root._computedCharDepth

    Timer {
        id: charDepthTimer
        interval: 0
        repeat: false
        onTriggered: root.recomputeCharDepthEvaluation()
    }

    function _scheduleCharRecompute() {
        if (root.charSplitOverride) return
        if (root.depthCutoutMode !== "limit_50" || root.activeWallpaperMaskPath === "") {
            if (_computedCharDepth.chars && _computedCharDepth.chars.length > 0) {
                _charHysteresisMap = ({})
                _computedCharDepth = { chars: [], anyOver: false, allOver: false, mixed: false, maxOcclusion: 0.0 }
            }
            return
        }
        if (!charDepthTimer.running) {
            charDepthTimer.start()
        }
    }

    onObjPosXChanged: _scheduleCharRecompute()
    onObjPosYChanged: _scheduleCharRecompute()
    onRenderedFontSizeChanged: _scheduleCharRecompute()
    onObjLetterSpacingChanged: _scheduleCharRecompute()
    onObjRotationChanged: _scheduleCharRecompute()
    onEffScaleXChanged: _scheduleCharRecompute()
    onEffScaleYChanged: _scheduleCharRecompute()
    onObjPerspXChanged: _scheduleCharRecompute()
    onObjPerspYChanged: _scheduleCharRecompute()
    onObjPerspDistChanged: _scheduleCharRecompute()
    onAuthShakeXChanged: _scheduleCharRecompute()
    onDepthCutoutModeChanged: _scheduleCharRecompute()
    onDepthCutoutThresholdChanged: _scheduleCharRecompute()
    onActiveWallpaperMaskPathChanged: _scheduleCharRecompute()
    onWallpaperItemChanged: _scheduleCharRecompute()
    onContentWChanged: _scheduleCharRecompute()
    onContentHChanged: _scheduleCharRecompute()
    onEffectiveHAlignChanged: _scheduleCharRecompute()
    onObjPivotXChanged: _scheduleCharRecompute()
    onObjPivotYChanged: _scheduleCharRecompute()
    onIsViewportConstrainedTextChanged: _scheduleCharRecompute()
    Component.onCompleted: _scheduleCharRecompute()

    Connections {
        target: root.wallpaperItem
        ignoreUnknownSignals: true
        function onStatusChanged() { root._scheduleCharRecompute() }
        function onXChanged() { root._scheduleCharRecompute() }
        function onYChanged() { root._scheduleCharRecompute() }
        function onWidthChanged() { root._scheduleCharRecompute() }
        function onHeightChanged() { root._scheduleCharRecompute() }
    }
    Connections {
        target: WallpaperMaskService
        ignoreUnknownSignals: true
        function onGridVersionChanged() { root._scheduleCharRecompute() }
    }
    Connections {
        target: timeText
        ignoreUnknownSignals: true
        function onImplicitWidthChanged() { root._scheduleCharRecompute() }
        function onImplicitHeightChanged() { root._scheduleCharRecompute() }
    }

    function recomputeCharDepthEvaluation() {
        if (root.charSplitOverride) return
        if (root.depthCutoutMode !== "limit_50" || root.activeWallpaperMaskPath === "" || !root.wallpaperItem || root.wallpaperItem.status === Image.Loading || root.wallpaperItem.width <= 0 || root.wallpaperItem.height <= 0 || typeof WallpaperMaskService === "undefined") {
            _charHysteresisMap = ({})
            _computedCharDepth = { chars: [], anyOver: false, allOver: false, mixed: false, maxOcclusion: 0.0 }
            return
        }
        var s = root.displayString
        if (!s || s.length === 0) {
            _computedCharDepth = { chars: [], anyOver: false, allOver: false, mixed: false, maxOcclusion: 0.0 }
            return
        }
        var lines = s.split("\n")
        var lineCount = Math.max(1, lines.length)
        var totalH = Math.max(8.0, timeText.implicitHeight)
        var lineH = totalH / lineCount
        var blockTopY = (root.contentH - totalH) * 0.5
        var capH = charFontMetrics.capHeight > 2 ? charFontMetrics.capHeight : (root.renderedFontSize * 0.72)
        var inkH = Math.min(lineH, Math.max(8.0, capH * 1.15))

        var ratioX = root.effScaleY > 0 ? (root.effScaleX / root.effScaleY) : 1.0
        var pivX = root.contentW * root.objPivotX
        var rotRad = root.objRotation * (Math.PI / 180.0)
        var cosR = Math.cos(rotRad)
        var sinR = Math.sin(rotRad)
        var halfW = root.contentW * 0.5
        var halfH = root.contentH * 0.5
        var wpX = root.wallpaperItem.x
        var wpY = root.wallpaperItem.y
        var wpW = root.wallpaperItem.width
        var wpH = root.wallpaperItem.height
        var th = root.depthCutoutThreshold

        var chars = []
        var anyOver = false
        var nonSpaceCount = 0
        var overCount = 0
        var maxOcc = 0.0
        var nextHyst = {}

        for (var li = 0; li < lines.length; li++) {
            var lineStr = lines[li]
            charPrefixMetrics.text = lineStr
            var lineW = charPrefixMetrics.advanceWidth
            var lineX0 = root.isViewportConstrainedText
                ? root.getTrackTextX(lineW)
                : (root.effectiveHAlign === Text.AlignLeft ? 0.0 : (root.effectiveHAlign === Text.AlignRight ? (root.contentW - lineW) : (root.contentW - lineW) * 0.5))

            var lineTop = blockTopY + li * lineH
            var inkY0 = lineTop + (lineH - inkH) * 0.5
            var inkY1 = inkY0 + inkH
            var stripY = (lineCount === 1 || li === 0) ? -24.0 : lineTop
            var stripB = (lineCount === 1 || li === lineCount - 1) ? (root.contentH + 24.0) : (lineTop + lineH)

            for (var ci = 0; ci < lineStr.length; ci++) {
                var ch = lineStr.charAt(ci)
                if (ci > 0) {
                    charPrefixMetrics.text = lineStr.slice(0, ci)
                }
                var adv0 = (ci === 0) ? 0.0 : charPrefixMetrics.advanceWidth
                charPrefixMetrics.text = lineStr.slice(0, ci + 1)
                var adv1 = charPrefixMetrics.advanceWidth
                var cx0 = lineX0 + adv0
                var cx1 = lineX0 + adv1
                var stripL = (ci === 0) ? Math.min(cx0 - 24.0, -24.0) : cx0
                var stripR = (ci === lineStr.length - 1) ? Math.max(cx1 + 24.0, root.contentW + 24.0) : cx1

                var isSpace = /\s/.test(ch)
                var occ = 0.0
                var isOver = false
                if (!isSpace && cx1 > cx0 + 0.5) {
                    nonSpaceCount++
                    var ptsX = [cx0, cx1, cx1, cx0]
                    var ptsY = [inkY0, inkY0, inkY1, inkY1]
                    var minSX = 1e9, maxSX = -1e9, minSY = 1e9, maxSY = -1e9
                    for (var k = 0; k < 4; k++) {
                        var sxL = pivX + (ptsX[k] - pivX) * ratioX + root.authShakeX
                        var dx = sxL - halfW
                        var dy = ptsY[k] - halfH
                        var wx = root.objPosX + (dx * cosR - dy * sinR)
                        var wy = root.objPosY + (dx * sinR + dy * cosR)
                        if (wx < minSX) minSX = wx
                        if (wx > maxSX) maxSX = wx
                        if (wy < minSY) minSY = wy
                        if (wy > maxSY) maxSY = wy
                    }
                    var u0 = (minSX - wpX) / wpW
                    var u1 = (maxSX - wpX) / wpW
                    var v0 = (minSY - wpY) / wpH
                    var v1 = (maxSY - wpY) / wpH
                    occ = WallpaperMaskService.getOcclusionRatio(root.activeWallpaperMaskPath, u0, v0, u1, v1)
                    if (occ > maxOcc) maxOcc = occ

                    var hKey = li + "_" + ci
                    var prevState = Boolean(root._charHysteresisMap[hKey])
                    if (occ > th + 0.005) isOver = true
                    else if (occ < th - 0.005) isOver = false
                    else isOver = prevState
                    nextHyst[hKey] = isOver
                    if (isOver) {
                        anyOver = true
                        overCount++
                    }
                }
                chars.push({
                    ch: ch,
                    sx: stripL,
                    sy: stripY,
                    sw: Math.max(1.0, stripR - stripL),
                    sh: Math.max(1.0, stripB - stripY),
                    occ: occ,
                    overLimit: isOver
                })
            }
        }
        _charHysteresisMap = nextHyst
        _computedCharDepth = {
            chars: chars,
            anyOver: anyOver,
            allOver: (nonSpaceCount > 0 && overCount >= nonSpaceCount),
            mixed: (anyOver && overCount < nonSpaceCount),
            maxOcclusion: maxOcc,
            overCount: overCount,
            totalCount: nonSpaceCount
        }
    }

    readonly property bool charDepthAnyOver: Boolean(charDepthEvaluation && charDepthEvaluation.anyOver)
    readonly property bool charDepthAllOver: Boolean(charDepthEvaluation && charDepthEvaluation.allOver)
    readonly property bool charDepthMixed: Boolean(charDepthEvaluation && charDepthEvaluation.mixed)
    readonly property real maxCharOcclusionRatio: (charDepthEvaluation && charDepthEvaluation.maxOcclusion !== undefined) ? charDepthEvaluation.maxOcclusion : 0.0

    // Stencil local de caracteres (compartido por las 4 capas en modo mixto behind/front)
    Item {
        id: charPassStencilSource
        width: root.contentW + 48
        height: root.contentH + 48
        visible: false
        layer.enabled: root.isCharPassFiltered
        layer.smooth: true

        Repeater {
            model: root.isCharPassFiltered ? (root.charDepthEvaluation ? root.charDepthEvaluation.chars : []) : []
            delegate: Rectangle {
                required property var modelData
                readonly property bool showThisChar: (root.charPassMode === "over") ? Boolean(modelData.overLimit) : (!modelData.overLimit)
                visible: showThisChar
                x: Math.round(modelData.sx + 24)
                y: Math.round(modelData.sy + 24)
                width: Math.ceil(modelData.sw)
                height: Math.ceil(modelData.sh)
                color: "#ffffff"
            }
        }
    }

    Component {
        id: fillGradEffectComp
        LockGradientEffect { gradientData: root.effectiveFillGradient }
    }
    Component {
        id: strokeGradEffectComp
        LockGradientEffect { gradientData: root.effectiveStrokeGradient }
    }

    Component {
        id: charPassMaskEffectComp
        LockAlphaMaskEffect {
            maskSource: charPassStencilSource
            inverted: 0.0
        }
    }

    readonly property bool objShadowEnabled: effectiveData ? (effectiveData.shadowEnabled ?? false) : false
    readonly property real _shadowScale: Math.min(root.effScaleX, root.effScaleY) * root.effectiveMonitorScale
    readonly property real objShadowOffsetX: (effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0) * _shadowScale
    readonly property real objShadowOffsetY: (effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0) * _shadowScale
    readonly property real objShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property color objShadowColor: {
        if (!effectiveData) return Qt.rgba(0, 0, 0, 0.85)
        var a = effectiveData.customShadowAlpha ?? 0.85
        if (effectiveData.isCustomShadowColor) return Qt.hsva(effectiveData.customShadowHue ?? 0, effectiveData.customShadowSat ?? 0, effectiveData.customShadowVal ?? 0, a)
        return ColorUtils.resolveColorWithAlpha(effectiveData.shadowColorChoice ?? "black", a)
    }

    visible: {
        if (!root.baseVisible) return false
        if (root.isEditMode && !root.isInteractivePreview) return true
        if (root.isAuthFeedback) return root.conditionVisible && root.displayString !== ""
        return root.conditionVisible
    }

    // 1. CAPA DE SOMBRA EXTERIOR PROYECTADA (Carga Diferida GPU)
    Loader {
        id: shadowLoader
        anchors.fill: parent
        active: root.objShadowEnabled && root.visible && !LockEnv.gamemodeActive
        sourceComponent: Component {
            Item {
                id: shadowContainer
                anchors.fill: parent

                Item {
                    id: shadowOuter
                    x: root.isAnyTransformAnimating ? (root.objPosX + root.objShadowOffsetX - root.contentW / 2) : Math.round(root.objPosX + root.objShadowOffsetX - root.contentW / 2)
                    y: root.isAnyTransformAnimating ? (root.objPosY + root.objShadowOffsetY - root.contentH / 2) : Math.round(root.objPosY + root.objShadowOffsetY - root.contentH / 2)
                    width: root.contentW
                    height: root.contentH
                    rotation: root.objRotation
                    transformOrigin: Item.Center
                    opacity: root.objOpacity
                    visible: root.visible && (root.isEditMode || root.objOpacity > 0.001)

                    Item {
                        id: shadowInner
                        anchors.fill: parent

                        transform: [
                            Scale {
                                xScale: root.effScaleY > 0 ? (root.effScaleX / root.effScaleY) : 1.0
                                yScale: 1.0
                                origin.x: root.contentW * root.objPivotX
                                origin.y: root.contentH * root.objPivotY
                            },
                            PerspectiveTransform {
                                originX: root.contentW * root.objPivotX
                                originY: root.contentH * root.objPivotY
                                perspX: root.objPerspX
                                perspY: root.objPerspY
                                focalDistance: root.objPerspDist
                            },
                            Translate {
                                x: root.authShakeX
                            }
                        ]

                        layer.enabled: root.objShadowBlur > 0.0 && HyprlandConfig.blurEnabled && !LockEnv.gamemodeActive
                        layer.smooth: true
                        layer.effect: MultiEffect {
                            blurEnabled: HyprlandConfig.blurEnabled && root.objShadowBlur > 0.0 && !LockEnv.gamemodeActive
                            blur: root.objShadowBlur
                            blurMax: Math.min(48, HyprlandConfig.quickshellBlurMax)
                        }

                        Item {
                            id: shadowCharMaskWrap
                            x: -24; y: -24
                            width: root.contentW + 48
                            height: root.contentH + 48
                            layer.enabled: root.isCharPassFiltered
                            layer.smooth: true
                            layer.effect: root.isCharPassFiltered ? charPassMaskEffectComp : null

                            Item {
                                x: 24; y: 24
                                width: root.contentW
                                height: root.contentH
                                clip: root.isViewportConstrainedText && root.trackTextOverflows

                                Text {
                                    id: shadowText
                                    anchors.fill: root.isViewportConstrainedText ? undefined : parent
                                    anchors.verticalCenter: root.isViewportConstrainedText ? parent.verticalCenter : undefined
                                    x: root.isViewportConstrainedText ? root.getTrackTextX(shadowText.implicitWidth) : 0
                                    horizontalAlignment: root.isViewportConstrainedText ? Text.AlignLeft : root.effectiveHAlign
                                    verticalAlignment: Text.AlignVCenter
                                    text: root.displayString
                                    color: root.objShadowColor
                                    renderType: Text.CurveRendering

                                    font {
                                        family: root.objFontFamily
                                        pixelSize: root.renderedFontSize
                                        weight: root.objFontWeight
                                        styleName: root.objStyleName
                                        italic: root.objFontItalic
                                        letterSpacing: root.objLetterSpacing
                                    }
                                }

                                Text {
                                    id: shadowTextRepeat
                                    visible: root.isViewportConstrainedText && root.trackTextOverflows
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: root.marqueeOffset + root.marqueeStride
                                    text: root.displayString
                                    color: root.objShadowColor
                                    renderType: Text.CurveRendering
                                    font: shadowText.font
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // 2. EFECTO macOS FROSTED GLASS (Carga Diferida GPU)
    Loader {
        id: frostedGlassLoader
        anchors.fill: parent
        opacity: root.objOpacity
        active: root.visible && root.objBlurEnabled && HyprlandConfig.blurEnabled && !LockEnv.gamemodeActive && (root.sharedBlurredWallpaperSource !== null || root.wallpaperPath !== "" || root.wallpaperItem !== null)
        sourceComponent: Item {
            anchors.fill: parent

            Loader {
                id: standaloneBlurLoader
                anchors.fill: parent
                active: root.sharedBlurredWallpaperSource === null
                sourceComponent: Item {
                    anchors.fill: parent
                    readonly property alias effectItem: blurredWallpaper

                    Item {
                        id: wallpaperSourceItem
                        anchors.fill: parent
                        visible: false
                        clip: true

                        Image {
                            source: root.wallpaperPath !== "" ? root.wallpaperPath : (root.wallpaperItem ? root.wallpaperItem.source : "")
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            asynchronous: true
                            cache: false

                            x: root.wallpaperItem ? root.wallpaperItem.x : 0
                            y: root.wallpaperItem ? root.wallpaperItem.y : 0
                            width: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
                            height: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight
                            sourceSize: (root.wallpaperItem && root.wallpaperItem.sourceSize.width > 0)
                                ? root.wallpaperItem.sourceSize
                                : Qt.size(Math.ceil(root.screenWidth * 1.15), Math.ceil(root.screenHeight * 1.15))
                        }
                    }

                    MultiEffect {
                        id: blurredWallpaper
                        anchors.fill: parent
                        visible: false
                        source: wallpaperSourceItem
                        blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                        blur: root.objBlurAmount
                        blurMax: Math.min(root.objBlurMax, HyprlandConfig.quickshellBlurMax)
                    }
                }
            }

            // Contenedor visible capturado vía hideSource para mantener el layer.effect por carácter vivo y que MultiEffect reciba la máscara filtrada
            Item {
                id: timeTextMaskWrap
                anchors.fill: parent

                Item {
                    id: maskOuter
                    x: root.isAnyTransformAnimating ? (root.objPosX - root.contentW / 2) : Math.round(root.objPosX - root.contentW / 2)
                    y: root.isAnyTransformAnimating ? (root.objPosY - root.contentH / 2) : Math.round(root.objPosY - root.contentH / 2)
                    width: root.contentW
                    height: root.contentH
                    rotation: root.objRotation
                    transformOrigin: Item.Center
                    clip: root.isViewportConstrainedText

                    Item {
                        id: maskInner
                        anchors.fill: parent

                        transform: [
                            Scale {
                                xScale: root.effScaleY > 0 ? (root.effScaleX / root.effScaleY) : 1.0
                                yScale: 1.0
                                origin.x: root.contentW * root.objPivotX
                                origin.y: root.contentH * root.objPivotY
                            },
                            PerspectiveTransform {
                                originX: root.contentW * root.objPivotX
                                originY: root.contentH * root.objPivotY
                                perspX: root.objPerspX
                                perspY: root.objPerspY
                                focalDistance: root.objPerspDist
                            },
                            Translate {
                                x: root.authShakeX
                            }
                        ]

                        Item {
                            id: tmCharMaskLayer
                            x: -24; y: -24
                            width: root.contentW + 48
                            height: root.contentH + 48
                            layer.enabled: root.isCharPassFiltered
                            layer.smooth: true
                            layer.effect: root.isCharPassFiltered ? charPassMaskEffectComp : null

                            Item {
                                x: 24; y: 24
                                width: root.contentW
                                height: root.contentH

                                Text {
                                    id: maskText
                                    anchors.fill: root.isViewportConstrainedText ? undefined : parent
                                    anchors.verticalCenter: root.isViewportConstrainedText ? parent.verticalCenter : undefined
                                    x: root.isViewportConstrainedText ? root.getTrackTextX(maskText.implicitWidth) : 0
                                    horizontalAlignment: root.isViewportConstrainedText ? Text.AlignLeft : root.effectiveHAlign
                                    verticalAlignment: Text.AlignVCenter
                                    text: root.displayString
                                    color: "#ffffff"
                                    renderType: Text.CurveRendering
                                    font {
                                        family: root.objFontFamily
                                        pixelSize: root.renderedFontSize
                                        letterSpacing: root.objLetterSpacing
                                        weight: root.objFontWeight
                                        styleName: root.objStyleName
                                        italic: root.objFontItalic
                                    }
                                }

                                Text {
                                    id: maskTextRepeat
                                    visible: root.isViewportConstrainedText && root.trackTextOverflows
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: root.marqueeOffset + root.marqueeStride
                                    text: root.displayString
                                    color: "#ffffff"
                                    renderType: Text.CurveRendering
                                    font: maskText.font
                                }
                            }
                        }
                    }
                }
            }

            ShaderEffectSource {
                id: timeTextMask
                anchors.fill: parent
                visible: false
                hideSource: true
                live: root.isEditMode || root.isAnyTransformAnimating || root.trackTextOverflows || authShakeAnim.running
                smooth: true
                sourceItem: timeTextMaskWrap
                textureSize: Qt.size(
                    Math.min(2048, Math.max(1, Math.round(root.screenWidth))),
                    Math.min(2048, Math.max(1, Math.round(root.screenHeight)))
                )
                Timer {
                    id: blurMaskSettledTimer
                    interval: 48
                    repeat: false
                    onTriggered: if (!timeTextMask.live && root.visible) timeTextMask.scheduleUpdate()
                }
                function _refreshBlurMask() {
                    if (!live) {
                        Qt.callLater(scheduleUpdate)
                        blurMaskSettledTimer.restart()
                    }
                }
                Component.onCompleted: _refreshBlurMask()
                Connections {
                    target: root
                    enabled: !timeTextMask.live
                    function onDisplayStringChanged() { timeTextMask._refreshBlurMask() }
                    function onRenderedFontSizeChanged() { timeTextMask._refreshBlurMask() }
                    function onObjPosXChanged() { timeTextMask._refreshBlurMask() }
                    function onObjPosYChanged() { timeTextMask._refreshBlurMask() }
                    function onObjRotationChanged() { timeTextMask._refreshBlurMask() }
                    function onObjLetterSpacingChanged() { timeTextMask._refreshBlurMask() }
                    function onObjPerspXChanged() { timeTextMask._refreshBlurMask() }
                    function onObjPerspYChanged() { timeTextMask._refreshBlurMask() }
                    function onObjPerspDistChanged() { timeTextMask._refreshBlurMask() }
                    function onEffScaleXChanged() { timeTextMask._refreshBlurMask() }
                    function onEffScaleYChanged() { timeTextMask._refreshBlurMask() }
                    function onObjTextAlignChanged() { timeTextMask._refreshBlurMask() }
                    function onCharPassModeChanged() { timeTextMask._refreshBlurMask() }
                    function onIsCharPassFilteredChanged() { timeTextMask._refreshBlurMask() }
                    function onCharDepthEvaluationChanged() { timeTextMask._refreshBlurMask() }
                    function onCharSplitOverrideChanged() { timeTextMask._refreshBlurMask() }
                    function onVisibleChanged() { if (root.visible) timeTextMask._refreshBlurMask() }
                    function onObjOpacityChanged() { if (root.objOpacity > 0.001) timeTextMask._refreshBlurMask() }
                    function onSurfaceElementsReadyChanged() { if (root.surfaceElementsReady) timeTextMask._refreshBlurMask() }
                }
            }

            MultiEffect {
                anchors.fill: parent
                source: root.sharedBlurredWallpaperSource !== null
                    ? root.sharedBlurredWallpaperSource
                    : (standaloneBlurLoader.item ? standaloneBlurLoader.item.effectItem : null)
                maskSource: timeTextMask
                maskEnabled: true
            }
        }
    }

    // 2.5. EFECTO LIQUID GLASS (Carga Diferida GPU)
    readonly property real _lqStretchX: (!root.isViewportConstrainedText && root.effScaleY > 0) ? (root.effScaleX / root.effScaleY) : 1.0
    readonly property real _lqMaskW: root.isViewportConstrainedText
        ? root.contentW
        : Math.max(20, Math.ceil(root.contentW * root._lqStretchX))
    readonly property real _lqWorldX: root.isViewportConstrainedText
        ? (root.objPosX - root.contentW / 2)
        : (root.objPosX - root.contentW / 2 + root.contentW * root.objPivotX * (1.0 - root._lqStretchX))

    Loader {
        id: liquidGlassLoader
        anchors.fill: parent
        opacity: root.objOpacity
        active: root.visible && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
        sourceComponent: Item {
            anchors.fill: parent

            // Contenedor visible capturado vía hideSource para que charPassMaskEffectComp filtre caracteres reales en LockLiquidGlass
            Item {
                id: lqMaskWrap
                width: root._lqMaskW
                height: root.contentH
                clip: root.isViewportConstrainedText

                Item {
                    x: root.isViewportConstrainedText ? 0 : (root.contentW * root.objPivotX * (root._lqStretchX - 1.0))
                    y: 0
                    width: root.contentW
                    height: root.contentH
                    transform: [
                        Scale {
                            xScale: root.effScaleY > 0 ? (root.effScaleX / root.effScaleY) : 1.0
                            yScale: 1.0
                            origin.x: root.contentW * root.objPivotX
                            origin.y: root.contentH * root.objPivotY
                        },
                        PerspectiveTransform {
                            originX: root.contentW * root.objPivotX
                            originY: root.contentH * root.objPivotY
                            perspX: root.objPerspX
                            perspY: root.objPerspY
                            focalDistance: root.objPerspDist
                        },
                        Translate {
                            x: root.authShakeX
                        }
                    ]

                    Item {
                        id: lqCharMaskLayer
                        x: -24; y: -24
                        width: root.contentW + 48
                        height: root.contentH + 48
                        layer.enabled: root.isCharPassFiltered
                        layer.smooth: true
                        layer.effect: root.isCharPassFiltered ? charPassMaskEffectComp : null

                        Item {
                            x: 24; y: 24
                            width: root.contentW
                            height: root.contentH

                            Text {
                                id: liquidMaskText
                                anchors.fill: root.isViewportConstrainedText ? undefined : parent
                                anchors.verticalCenter: root.isViewportConstrainedText ? parent.verticalCenter : undefined
                                x: root.isViewportConstrainedText ? root.getTrackTextX(liquidMaskText.implicitWidth) : 0
                                horizontalAlignment: root.isViewportConstrainedText ? Text.AlignLeft : root.effectiveHAlign
                                verticalAlignment: Text.AlignVCenter
                                text: root.displayString
                                color: "#ffffff"
                                renderType: Text.CurveRendering
                                font {
                                    family: root.objFontFamily
                                    pixelSize: root.renderedFontSize
                                    letterSpacing: root.objLetterSpacing
                                    weight: root.objFontWeight
                                    styleName: root.objStyleName
                                    italic: root.objFontItalic
                                }
                            }

                            Text {
                                visible: root.isViewportConstrainedText && root.trackTextOverflows
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.marqueeOffset + root.marqueeStride
                                text: root.displayString
                                color: "#ffffff"
                                renderType: Text.CurveRendering
                                font {
                                    family: root.objFontFamily
                                    pixelSize: root.renderedFontSize
                                    letterSpacing: root.objLetterSpacing
                                    weight: root.objFontWeight
                                    styleName: root.objStyleName
                                    italic: root.objFontItalic
                                }
                            }
                        }
                    }
                }
            }

            ShaderEffectSource {
                id: clockLiquidMask
                width: root._lqMaskW
                height: root.contentH
                visible: false
                hideSource: true
                live: root.isEditMode || root.isAnyTransformAnimating || root.trackTextOverflows || authShakeAnim.running
                smooth: true
                mipmap: true
                sourceRect: Qt.rect(0, 0, root._lqMaskW, root.contentH)
                sourceItem: lqMaskWrap

                Timer {
                    id: lqMaskSettledTimer
                    interval: 48
                    repeat: false
                    onTriggered: if (!clockLiquidMask.live && root.visible) clockLiquidMask.scheduleUpdate()
                }
                function _scheduleMaskRefresh() {
                    if (!live) {
                        Qt.callLater(scheduleUpdate)
                        lqMaskSettledTimer.restart()
                    }
                }
                Component.onCompleted: _scheduleMaskRefresh()
                onWidthChanged: _scheduleMaskRefresh()
                onHeightChanged: _scheduleMaskRefresh()
            }

            Connections {
                target: root
                enabled: !clockLiquidMask.live
                function onDisplayStringChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onRenderedFontSizeChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onObjFontFamilyChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onObjFontWeightChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onObjStyleNameChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onObjFontItalicChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onObjLetterSpacingChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onObjPerspXChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onObjPerspYChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onObjPerspDistChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onEffScaleXChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onEffScaleYChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onObjTextAlignChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onCharPassModeChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onIsCharPassFilteredChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onCharDepthEvaluationChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onCharSplitOverrideChanged() { clockLiquidMask._scheduleMaskRefresh() }
                function onVisibleChanged() { if (root.visible) clockLiquidMask._scheduleMaskRefresh() }
                function onObjOpacityChanged() { if (root.objOpacity > 0.001) clockLiquidMask._scheduleMaskRefresh() }
                function onSurfaceElementsReadyChanged() { if (root.surfaceElementsReady) clockLiquidMask._scheduleMaskRefresh() }
            }

            LockLiquidGlass {
                readonly property real glassX: root.isAnyTransformAnimating ? root._lqWorldX : Math.round(root._lqWorldX)
                x: glassX
                y: root.isAnyTransformAnimating ? (root.objPosY - root.contentH / 2) : Math.round(root.objPosY - root.contentH / 2)
                width: root._lqMaskW
                height: root.contentH
                rotation: root.objRotation
                transformOrigin: Item.Center

                shapeMode: 1.0
                maskSource: clockLiquidMask
                maskSourceIsTexture: true
                sharedSource: root.sharedWallpaperGlassSource
                wallpaperItem: root.wallpaperItem
                centerPos: Qt.point(glassX + root._lqMaskW / 2, root.objPosY)
                screenSize: Qt.size(root.screenWidth, root.screenHeight)

                readonly property real _lqScale: Math.min(root.effScaleX, root.effScaleY) * root.effectiveMonitorScale
                bezel: Math.max(1.0, root.objLiquidBezel * _lqScale)
                thickness: root.objLiquidThickness * _lqScale
                ior: root.objLiquidIor
                dispersion: root.objLiquidDispersion
                frost: root.objLiquidFrost
                saturation: root.objLiquidSaturation
                rim: root.objLiquidRim
                lightAngle: root.objLiquidLightAngle
                tintColor: root.objTextColor
                tintGradient: root.effectiveGlassTintGradient
                tintAmount: root.objLiquidTintAmount
            }
        }
    }

    // 3. TEXTO SUPERIOR (Tinte de Color + Trazado / Borde Vectorial)
    Item {
        anchors.fill: parent
        opacity: root.objOpacity
        visible: root.visible && (root.isEditMode || root.objOpacity > 0.001)

        Item {
            id: timeTextOuter
            x: root.isAnyTransformAnimating ? (root.objPosX - root.contentW / 2) : Math.round(root.objPosX - root.contentW / 2)
            y: root.isAnyTransformAnimating ? (root.objPosY - root.contentH / 2) : Math.round(root.objPosY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            transformOrigin: Item.Center
            clip: root.isViewportConstrainedText

            Item {
                id: timeTextItem
                anchors.fill: parent

                transform: [
                    Scale {
                        xScale: root.effScaleY > 0 ? (root.effScaleX / root.effScaleY) : 1.0
                        yScale: 1.0
                        origin.x: root.contentW * root.objPivotX
                        origin.y: root.contentH * root.objPivotY
                    },
                    PerspectiveTransform {
                        originX: root.contentW * root.objPivotX
                        originY: root.contentH * root.objPivotY
                        perspX: root.objPerspX
                        perspY: root.objPerspY
                        focalDistance: root.objPerspDist
                    },
                    Translate {
                        x: root.authShakeX
                    }
                ]

                // Aislar CurveRendering de la proyección Matrix4x4 no-afín:
                // rasterizar el texto primero como textura, luego proyectar el quad.
                layer.enabled: root.hasPerspective
                layer.smooth: true

                Item {
                    id: timeTextCharMaskWrap
                    x: -24; y: -24
                    width: root.contentW + 48
                    height: root.contentH + 48
                    layer.enabled: root.isCharPassFiltered
                    layer.smooth: true
                    layer.effect: root.isCharPassFiltered ? charPassMaskEffectComp : null

                    Item {
                        x: 24; y: 24
                        width: root.contentW
                        height: root.contentH

                        // Capa independiente de contorno cuando hay degradado en relleno o borde
                        Item {
                            id: strokeTextLayer
                            anchors.fill: parent
                            visible: root.objStrokeEnabled && (root.hasFillGradient || root.hasStrokeGradient)
                            layer.enabled: visible && root.hasStrokeGradient
                            layer.smooth: true
                            layer.effect: root.hasStrokeGradient ? strokeGradEffectComp : null

                            Text {
                                anchors.fill: root.isViewportConstrainedText ? undefined : parent
                                anchors.verticalCenter: root.isViewportConstrainedText ? parent.verticalCenter : undefined
                                x: root.isViewportConstrainedText ? root.getTrackTextX(implicitWidth) : 0
                                horizontalAlignment: root.isViewportConstrainedText ? Text.AlignLeft : root.effectiveHAlign
                                verticalAlignment: Text.AlignVCenter
                                text: root.displayString
                                color: "transparent"
                                renderType: Text.CurveRendering
                                style: Text.Outline
                                styleColor: root.hasStrokeGradient ? "#ffffff" : root.objStrokeColor
                                font: timeText.font
                            }

                            Text {
                                visible: root.isViewportConstrainedText && root.trackTextOverflows
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.marqueeOffset + root.marqueeStride
                                text: root.displayString
                                color: "transparent"
                                renderType: Text.CurveRendering
                                style: Text.Outline
                                styleColor: root.hasStrokeGradient ? "#ffffff" : root.objStrokeColor
                                font: timeText.font
                            }
                        }

                        // Capa de relleno principal (sólido o degradado)
                        Item {
                            id: fillTextLayer
                            anchors.fill: parent
                            opacity: (root.hasFillGradient && root.objBlurEnabled) ? root.objGlassTintOpacity : 1.0
                            layer.enabled: root.hasFillGradient
                            layer.smooth: true
                            layer.effect: root.hasFillGradient ? fillGradEffectComp : null

                            Text {
                                id: timeText
                                anchors.fill: root.isViewportConstrainedText ? undefined : parent
                                anchors.verticalCenter: root.isViewportConstrainedText ? parent.verticalCenter : undefined
                                x: root.isViewportConstrainedText ? root.getTrackTextX(timeText.implicitWidth) : 0
                                horizontalAlignment: root.isViewportConstrainedText ? Text.AlignLeft : root.effectiveHAlign
                                verticalAlignment: Text.AlignVCenter
                                text: root.displayString
                                color: root.objLiquidGlassEnabled
                                    ? "transparent"
                                    : (root.hasFillGradient
                                        ? "#ffffff"
                                        : (root.objBlurEnabled
                                            ? Qt.hsva(root.objTextColor.hsvHue,
                                                      root.objTextColor.hsvSaturation,
                                                      root.objTextColor.hsvValue,
                                                      root.objGlassTintOpacity)
                                            : root.objTextColor))
                                renderType: Text.CurveRendering

                                style: (root.objStrokeEnabled && !root.hasFillGradient && !root.hasStrokeGradient) ? Text.Outline : Text.Normal
                                styleColor: root.objStrokeColor

                                font {
                                    family: root.objFontFamily
                                    pixelSize: root.renderedFontSize
                                    letterSpacing: root.objLetterSpacing
                                    weight: root.objFontWeight
                                    styleName: root.objStyleName
                                    italic: root.objFontItalic
                                }
                            }

                            Text {
                                id: timeTextRepeat
                                visible: root.isViewportConstrainedText && root.trackTextOverflows
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.marqueeOffset + root.marqueeStride
                                text: root.displayString
                                color: timeText.color
                                renderType: Text.CurveRendering

                                style: timeText.style
                                styleColor: timeText.styleColor
                                font: timeText.font
                            }
                        }
                    }
                }
            }
        }
    }

}

