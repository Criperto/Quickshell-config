import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var clockData: null
    objectData: clockData

    property var context: null
    property alias timeTextItem: timeTextItem

    readonly property bool isAuthFeedback: root.objType === "auth_feedback"
    readonly property bool isWrongPassword: root.context ? (root.context.showFailure ?? false) : false
    readonly property bool isCapsLockOn: root.context ? (root.context.capsLockActive ?? false) : false
    readonly property string pendingPowerAction: root.context ? (root.context.pendingPowerAction ?? "") : ""
    readonly property bool hasPendingPowerAction: pendingPowerAction !== ""

    property real authShakeX: 0

    Connections {
        target: root.context
        function onShowFailureChanged() {
            if (root.isAuthFeedback && root.context && root.context.showFailure) {
                var doShake = effectiveData ? (effectiveData.shakeOnFail !== false) : true
                if (doShake && Theme.animationsEnabled) {
                    authShakeAnim.restart()
                }
            }
        }
    }

    SequentialAnimation {
        id: authShakeAnim
        NumberAnimation { target: root; property: "authShakeX"; to: -10; duration: 50; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "authShakeX"; to:  10; duration: 50; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "authShakeX"; to:  -8; duration: 50; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "authShakeX"; to:   8; duration: 50; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "authShakeX"; to:  -4; duration: 40; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "authShakeX"; to:   0; duration: 40; easing.type: Easing.InQuad }
    }

    readonly property var effectiveData: (root.isSelected && root.stateRef) ? root.stateRef : (clockData ? clockData : null)

    // ── MPRIS & Reproductor Multimedia ──
    property var playerOverride: undefined
    readonly property var player: playerOverride !== undefined ? playerOverride : LockEnv.player
    readonly property bool hasPlayer: Boolean(player)
    readonly property bool isPlaying: hasPlayer && (player.playbackState === 1 || (typeof MprisPlaybackState !== "undefined" && player.playbackState === MprisPlaybackState.Playing))
    readonly property bool isMediaText: objType === "media_title" || objType === "media_artist" || objType === "media_position" || objType === "media_duration"

    property int _posTick: 0
    Timer {
        id: positionTimer
        interval: 1000
        running: Boolean(root.visible && root.objType === "media_position" && root.isPlaying)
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


    // ── Formateador de Fecha Localizada (Reutiliza languages/<lang>/common.json) ──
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
        var ofWord = I18n.t("common.calendar.of") || "de"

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

    // ── Texto / Contenido a Renderizar según Tipo de Objeto ──
    readonly property string objType: root.clockData ? (root.clockData.type ?? "clock") : (effectiveData ? (effectiveData.type ?? effectiveData.objectType ?? "clock") : "clock")

    readonly property string displayString: {
        if (objType === "date") {
            var df = effectiveData ? (effectiveData.dateFormat ?? 0) : 0
            return root.getLocalizedDateString(root.currentDate, df)
        }
        if (objType === "custom_text") {
            var _ = root._cmdRev
            var rawTxt = effectiveData ? (effectiveData.customContent ?? effectiveData.customText ?? "Quickshell Lockscreen") : "Quickshell Lockscreen"
            var withMacros = LockExpressionEngine.interpolateMacros(rawTxt)
            return LockExpressionEngine.interpolateCommands(withMacros)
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
            if (root.isEditMode) {
                var pState = effectiveData ? (effectiveData.previewState ?? "fail") : "fail"
                if (pState === "caps") {
                    return (effectiveData && effectiveData.capsLockText && effectiveData.capsLockText !== "")
                        ? effectiveData.capsLockText
                        : I18n.t("lockscreen.capslock_on", "⇪ Bloq Mayús activado")
                }
                if (pState === "action") {
                    return (effectiveData && effectiveData.actionRequiredText && effectiveData.actionRequiredText !== "")
                        ? effectiveData.actionRequiredText
                        : I18n.t("lockscreen.action_auth_shutdown", "Ingrese la contraseña para apagar el equipo")
                }
                return (effectiveData && effectiveData.wrongPasswordText && effectiveData.wrongPasswordText !== "")
                    ? effectiveData.wrongPasswordText
                    : I18n.t("lockscreen.wrong_password", "Contraseña incorrecta")
            }
            if (root.isWrongPassword) {
                return (effectiveData && effectiveData.wrongPasswordText && effectiveData.wrongPasswordText !== "")
                    ? effectiveData.wrongPasswordText
                    : I18n.t("lockscreen.wrong_password", "Contraseña incorrecta")
            }
            if (root.hasPendingPowerAction) {
                if (effectiveData && effectiveData.actionRequiredText && effectiveData.actionRequiredText !== "") {
                    return effectiveData.actionRequiredText
                }
                var act = root.pendingPowerAction
                if (act === "shutdown") return I18n.t("lockscreen.action_auth_shutdown", "Ingrese la contraseña para apagar el equipo")
                if (act === "reboot") return I18n.t("lockscreen.action_auth_reboot", "Ingrese la contraseña para reiniciar")
                if (act === "suspend") return I18n.t("lockscreen.action_auth_suspend", "Ingrese la contraseña para suspender")
                if (act === "logout") return I18n.t("lockscreen.action_auth_logout", "Ingrese la contraseña para cerrar sesión")
                return I18n.t("lockscreen.action_auth_generic", "Ingrese su contraseña para continuar")
            }
            if (root.isCapsLockOn) {
                return (effectiveData && effectiveData.capsLockText && effectiveData.capsLockText !== "")
                    ? effectiveData.capsLockText
                    : I18n.t("lockscreen.capslock_on", "⇪ Bloq Mayús activado")
            }
            return ""
        }
        if (objType === "media_title") {
            if (root.hasPlayer) {
                return (root.player.trackTitle && root.player.trackTitle !== "") ? root.player.trackTitle : I18n.t("lockscreen.media_no_playback", "Sin Reproducción")
            }
            if (root.isEditMode) return "Never Gonna Give You Up"
            return I18n.t("lockscreen.media_no_playback", "Sin Reproducción")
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
    readonly property real renderedFontSize: Math.max(8, root.isSizeAnimating ? (effBaseFontSize * effScaleY * effectiveMonitorScale) : Math.round(effBaseFontSize * effScaleY * effectiveMonitorScale))

    // ── Dimensiones del Contenido (Base Desacoplada & Renderizada) ──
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

    readonly property real contentW: isViewportConstrainedText
        ? Math.max(20, (root.isPositionAnimating || root.isSizeAnimating) ? (unscaledContentW * effScaleX * effectiveMonitorScale) : Math.round(unscaledContentW * effScaleX * effectiveMonitorScale))
        : Math.max(40, (root.isPositionAnimating || root.isSizeAnimating) ? (timeText.implicitWidth + (24 * effScaleY * effectiveMonitorScale)) : Math.ceil(timeText.implicitWidth + (24 * effScaleY * effectiveMonitorScale)))
    readonly property real contentH: isViewportConstrainedText
        ? Math.max(14, (root.isPositionAnimating || root.isSizeAnimating) ? (unscaledContentH * effScaleY * effectiveMonitorScale) : Math.round(unscaledContentH * effScaleY * effectiveMonitorScale))
        : Math.max(20, (root.isPositionAnimating || root.isSizeAnimating) ? (timeText.implicitHeight + (14 * effScaleY * effectiveMonitorScale)) : Math.ceil(timeText.implicitHeight + (14 * effScaleY * effectiveMonitorScale)))

    contentWidth: contentW
    contentHeight: contentH
    unscaledContentWidth: unscaledContentW
    unscaledContentHeight: unscaledContentH
    touchWidth: Math.max(20, (root.isPositionAnimating || root.isSizeAnimating) ? (root.isViewportConstrainedText ? root.contentW : (root.contentW * (root.effScaleX / root.effScaleY))) : Math.round(root.isViewportConstrainedText ? root.contentW : (root.contentW * (root.effScaleX / root.effScaleY))))
    touchHeight: Math.max(14, (root.isPositionAnimating || root.isSizeAnimating) ? root.contentH : Math.round(root.contentH))
    objectDisplayName: (root.clockData && root.clockData.name) ? root.clockData.name : (root.clockData ? (root.clockData.type === "date" ? "Fecha" : (root.clockData.type === "custom_text" ? "Texto" : (root.clockData.type === "weather_temp" ? "Temperatura" : (root.clockData.type === "auth_feedback" ? "Mensaje de Autenticación" : (root.clockData.type === "media_title" ? "Título de Canción" : (root.clockData.type === "media_artist" ? "Artista" : (root.clockData.type === "media_position" ? "Tiempo Actual" : (root.clockData.type === "media_duration" ? "Duración" : "Reloj")))))))) : "Reloj")


    // ── Marquee para Título, Artista y Fecha cuando el texto desborda el viewport ──
    readonly property bool trackTextOverflows: isViewportConstrainedText && (timeText.implicitWidth > (root.contentW - 4))
    readonly property real marqueeGap: 36
    readonly property real marqueeStride: timeText.implicitWidth + marqueeGap
    property real marqueeOffset: 0

    SequentialAnimation {
        id: trackMarqueeAnim
        running: root.trackTextOverflows && !LockEnv.gamemodeActive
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
    }

    function getTrackTextX(implicitW) {
        if (root.trackTextOverflows) return root.marqueeOffset
        if (root.objTextAlign === "left") return 0
        if (root.objTextAlign === "right") return Math.max(0, root.contentW - implicitW)
        return Math.max(0, Math.round((root.contentW - implicitW) / 2))
    }


    // ── Tipografía y Estilo ──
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
    readonly property real objLetterSpacing: root.exprLetterSpacing !== "" ? driverLetterSpacing.value : root.baseLetterSpacing
    readonly property string objTextAlign: effectiveData ? (effectiveData.textAlign ?? "center") : "center"
    readonly property int effectiveHAlign: {
        if (objTextAlign === "left") return Text.AlignLeft
        if (objTextAlign === "right") return Text.AlignRight
        if (objTextAlign === "justify") return Text.AlignJustify
        return Text.AlignHCenter
    }

    // ── Colores ──
    readonly property color baseTextColor: {
        if (root.isAuthFeedback) {
            if (root.isEditMode) {
                var pState = effectiveData ? (effectiveData.previewState ?? "fail") : "fail"
                if (pState === "caps") {
                    return effectiveData && effectiveData.capsLockColor ? effectiveData.capsLockColor : Theme.warning
                }
                if (pState === "action") {
                    return effectiveData && effectiveData.actionRequiredColor ? effectiveData.actionRequiredColor : (Theme.warning || Theme.accent)
                }
                return effectiveData && effectiveData.wrongPasswordColor ? effectiveData.wrongPasswordColor : Theme.danger
            }
            if (root.isWrongPassword) {
                return effectiveData && effectiveData.wrongPasswordColor ? effectiveData.wrongPasswordColor : Theme.danger
            }
            if (root.hasPendingPowerAction) {
                return effectiveData && effectiveData.actionRequiredColor ? effectiveData.actionRequiredColor : (Theme.warning || Theme.accent)
            }
            if (root.isCapsLockOn) {
                return effectiveData && effectiveData.capsLockColor ? effectiveData.capsLockColor : Theme.warning
            }
            return Theme.danger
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

    readonly property bool objShadowEnabled: effectiveData ? (effectiveData.shadowEnabled ?? false) : false
    readonly property real objShadowOffsetX: effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0
    readonly property real objShadowOffsetY: effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0
    readonly property real objShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property color objShadowColor: {
        if (!effectiveData) return Qt.rgba(0, 0, 0, 0.85)
        var a = effectiveData.customShadowAlpha ?? 0.85
        if (effectiveData.isCustomShadowColor) return Qt.hsva(effectiveData.customShadowHue ?? 0, effectiveData.customShadowSat ?? 0, effectiveData.customShadowVal ?? 0, a)
        return ColorUtils.resolveColorWithAlpha(effectiveData.shadowColorChoice ?? "black", a)
    }

    readonly property bool objBlurEnabled: effectiveData ? (effectiveData.blurEnabled ?? false) : false
    readonly property real objBlurAmount: effectiveData ? (effectiveData.blurAmount ?? 0.85) : 0.85
    readonly property real objBlurMax: effectiveData ? (effectiveData.blurMax ?? 48.0) : 48.0
    readonly property real objGlassTintOpacity: effectiveData ? (effectiveData.glassTintOpacity ?? 0.35) : 0.35

    visible: {
        var baseVis = clockData ? (clockData.visible !== false) : (effectiveData ? (effectiveData.visible !== false) : true)
        if (!baseVis) return false
        if (root.isEditMode) return true
        if (root.isAuthFeedback) return (root.isWrongPassword || root.isCapsLockOn || root.hasPendingPowerAction)
        return root.conditionVisible
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 1. CAPA DE SOMBRA EXTERIOR PROYECTADA (Vectorial Nítida con misma distorsión)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: shadowContainer
        anchors.fill: parent
        visible: root.objShadowEnabled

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
            clip: root.isViewportConstrainedText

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

                layer.enabled: root.objShadowBlur > 0.0
                layer.smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48
                }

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

    // ─────────────────────────────────────────────────────────────────────────
    // 2. EFECTO macOS FROSTED GLASS (Carga Diferida GPU)
    // ─────────────────────────────────────────────────────────────────────────
    Loader {
        id: frostedGlassLoader
        anchors.fill: parent
        active: root.objBlurEnabled && HyprlandConfig.blurEnabled && !LockEnv.gamemodeActive && (root.wallpaperPath !== "" || root.wallpaperItem !== null)
        sourceComponent: Item {
            anchors.fill: parent

            Item {
                id: wallpaperSourceItem
                anchors.fill: parent
                visible: false
                clip: true

                Image {
                    source: root.wallpaperPath
                    fillMode: Image.PreserveAspectCrop
                    smooth: true

                    x: root.wallpaperItem ? root.wallpaperItem.x : 0
                    y: root.wallpaperItem ? root.wallpaperItem.y : 0
                    width: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
                    height: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight
                    sourceSize: root.wallpaperItem ? root.wallpaperItem.sourceSize : Qt.size(Math.ceil(root.screenWidth * 1.15), Math.ceil(root.screenHeight * 1.15))
                }
            }

            MultiEffect {
                id: blurredWallpaper
                anchors.fill: parent
                visible: false
                source: wallpaperSourceItem
                blurEnabled: true
                blur: root.objBlurAmount
                blurMax: root.objBlurMax
            }

            Item {
                id: timeTextMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true

                Item {
                    id: maskOuter
                    x: Math.round(root.objPosX - root.contentW / 2)
                    y: Math.round(root.objPosY - root.contentH / 2)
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
                                origin.x: root.contentW / 2
                                origin.y: root.contentH / 2
                            },
                            PerspectiveTransform {
                                originX: root.contentW / 2
                                originY: root.contentH / 2
                                perspX: root.objPerspX
                                perspY: root.objPerspY
                                focalDistance: root.objPerspDist
                            },
                            Translate {
                                x: root.authShakeX
                            }
                        ]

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

            MultiEffect {
                anchors.fill: parent
                source: blurredWallpaper
                maskSource: timeTextMask
                maskEnabled: true
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2.5. EFECTO LIQUID GLASS (Carga Diferida GPU)
    // ─────────────────────────────────────────────────────────────────────────
    Loader {
        id: liquidGlassLoader
        anchors.fill: parent
        active: root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
        sourceComponent: Item {
            anchors.fill: parent

            Item {
                id: clockLiquidMask
                width: root.contentW
                height: root.contentH
                visible: false
                layer.enabled: true
                layer.smooth: true
                layer.mipmap: true
                clip: root.isViewportConstrainedText

                Item {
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

                    Text {
                        anchors.fill: root.isViewportConstrainedText ? undefined : parent
                        anchors.verticalCenter: root.isViewportConstrainedText ? parent.verticalCenter : undefined
                        x: root.isViewportConstrainedText ? root.getTrackTextX(implicitWidth) : 0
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

            LockLiquidGlass {
                x: root.isAnyTransformAnimating ? (root.objPosX - root.contentW / 2) : Math.round(root.objPosX - root.contentW / 2)
                y: root.isAnyTransformAnimating ? (root.objPosY - root.contentH / 2) : Math.round(root.objPosY - root.contentH / 2)
                width: root.contentW
                height: root.contentH
                rotation: root.objRotation
                transformOrigin: Item.Center

                shapeMode: 1.0
                maskSource: clockLiquidMask
                sharedSource: root.sharedWallpaperGlassSource
                wallpaperItem: root.wallpaperItem
                centerPos: Qt.point(root.objPosX, root.objPosY)
                screenSize: Qt.size(root.screenWidth, root.screenHeight)

                bezel: root.objLiquidBezel
                thickness: root.objLiquidThickness
                ior: root.objLiquidIor
                dispersion: root.objLiquidDispersion
                frost: root.objLiquidFrost
                saturation: root.objLiquidSaturation
                rim: root.objLiquidRim
                lightAngle: root.objLiquidLightAngle
                tintColor: root.objTextColor
                tintAmount: root.objLiquidTintAmount
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. TEXTO SUPERIOR (Tinte de Color + Trazado / Borde Vectorial)
    // ─────────────────────────────────────────────────────────────────────────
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
                        : (root.objBlurEnabled
                            ? Qt.hsva(root.objTextColor.hsvHue,
                                      root.objTextColor.hsvSaturation,
                                      root.objTextColor.hsvValue,
                                      root.objGlassTintOpacity)
                            : root.objTextColor)
                    renderType: Text.CurveRendering

                    style: root.objStrokeEnabled ? Text.Outline : Text.Normal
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

