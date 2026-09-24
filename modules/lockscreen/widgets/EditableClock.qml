import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import quickshell 1.0
import ".."

Item {
    id: root
    anchors.fill: parent
    width: root.screenWidth
    height: root.screenHeight

    property var clockData: null
    property alias objectData: root.clockData
    property bool isEditMode: false
    property var stateRef: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property real monitorScaleFactor: 1.0
    property var screen: null
    property var context: null
    property alias timeTextItem: timeTextItem

    readonly property bool isAuthFeedback: root.objType === "auth_feedback"
    readonly property bool isWrongPassword: root.context ? (root.context.showFailure ?? false) : false
    readonly property bool isCapsLockOn: root.context ? (root.context.capsLockActive ?? false) : false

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
    readonly property var player: playerOverride !== undefined ? playerOverride : (typeof MediaPrefs !== "undefined" ? MediaPrefs.pick(Mpris.players.values) : null)
    readonly property bool hasPlayer: player !== null
    readonly property bool isPlaying: hasPlayer && (player.playbackState === 1 || player.playbackState === MprisPlaybackState.Playing)
    readonly property bool isMediaText: objType === "media_title" || objType === "media_artist" || objType === "media_position" || objType === "media_duration"

    property int _posTick: 0
    Timer {
        id: positionTimer
        interval: 1000
        running: root.visible && root.objType === "media_position" && root.isPlaying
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

    // ── Texto / Contenido a Renderizar según Tipo de Objeto ──
    readonly property string objType: root.clockData ? (root.clockData.type ?? "clock") : (effectiveData ? (effectiveData.type ?? effectiveData.objectType ?? "clock") : "clock")

    readonly property string displayString: {
        if (objType === "date") {
            var df = effectiveData ? (effectiveData.dateFormat ?? 0) : 0
            return root.getLocalizedDateString(root.currentDate, df)
        }
        if (objType === "custom_text") {
            return effectiveData ? (effectiveData.customContent ?? "Quickshell Lockscreen") : "Quickshell Lockscreen"
        }
        if (objType === "auth_feedback") {
            if (root.isEditMode) {
                var pState = effectiveData ? (effectiveData.previewState ?? "fail") : "fail"
                if (pState === "caps") {
                    return (effectiveData && effectiveData.capsLockText && effectiveData.capsLockText !== "")
                        ? effectiveData.capsLockText
                        : I18n.t("lockscreen.capslock_on", "⇪ Bloq Mayús activado")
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

    // Parallax del fondo de pantalla
    property real wallpaperParallaxX: 0
    property real wallpaperParallaxY: 0
    property real wallpaperZoomFactor: 1.0
    // Controlled by LockSurface.effectiveParallaxEnabled — gates both scale and
    // position simultaneously so zoom + displacement animate in parallel
    property bool parallaxEnabled: true

    readonly property var _objectsRef: (root.stateRef && root.stateRef.objects) ? root.stateRef.objects : []
    readonly property var parentGroup: {
        var _ = _objectsRef
        if (!effectiveData || !effectiveData.groupId || !root.stateRef) return null
        return root.stateRef.getObjectById(effectiveData.groupId)
    }
    readonly property bool isParentGroupSelected: root.stateRef && effectiveData && root.stateRef.selectedObjectId === effectiveData.groupId

    // ── Bloqueo de Posición (heredado del grupo si aplica) ──
    readonly property bool isParentGroupLocked: isParentGroupSelected ? (root.stateRef.locked ?? false) : (parentGroup ? (parentGroup.locked ?? false) : false)
    readonly property bool isEffectivelyLocked: (effectiveData ? (effectiveData.locked ?? false) : false) || isParentGroupLocked

    // ── Parallax & Zoom radial alrededor del centro (heredado del grupo si aplica) ──
    readonly property bool isParentGroupParallax: isParentGroupSelected ? (root.stateRef.parallaxFollow ?? false) : (parentGroup ? (parentGroup.parallaxFollow ?? false) : false)
    readonly property real parentGroupParallaxFactor: isParentGroupSelected ? (root.stateRef.parallaxFactor ?? 1.0) : (parentGroup ? (parentGroup.parallaxFactor ?? 1.0) : 1.0)
    readonly property bool parallaxFollow: isParentGroupParallax || (effectiveData ? (effectiveData.parallaxFollow ?? false) : false)
    readonly property real parallaxFactor: isParentGroupParallax ? parentGroupParallaxFactor : (effectiveData ? (effectiveData.parallaxFactor ?? 1.0) : 1.0)

    readonly property bool isParallaxActive: parallaxFollow && root.parallaxEnabled && (!root.stateRef || !root.stateRef.isInteracting)
    readonly property real targetParallaxScale: isParallaxActive ? (1.0 + (root.wallpaperZoomFactor - 1.0) * root.parallaxFactor) : 1.0
    property real effectiveParallaxScale: 1.0
    Binding { target: root; property: "effectiveParallaxScale"; value: root.targetParallaxScale }

    function getGroupWorldPos(grp) {
        if (!grp) return { x: Math.round(root.screenWidth * 0.5), y: Math.round(root.screenHeight * 0.5), rot: 0.0, scaleX: 1.0, scaleY: 1.0 }
        var isGrpSel = root.stateRef && root.stateRef.selectedObjectId === grp.id
        if (grp.groupId && root.stateRef) {
            var p = root.stateRef.getObjectById(grp.groupId)
            if (p) {
                var pPos = getGroupWorldPos(p)
                var offX = (isGrpSel ? root.stateRef.groupOffsetX : (grp.groupOffsetX ?? 0)) * pPos.scaleX
                var offY = (isGrpSel ? root.stateRef.groupOffsetY : (grp.groupOffsetY ?? 0)) * pPos.scaleY
                var rad = pPos.rot * (Math.PI / 180.0)
                var wx = pPos.x + Math.round(offX * Math.cos(rad) - offY * Math.sin(rad))
                var wy = pPos.y + Math.round(offX * Math.sin(rad) + offY * Math.cos(rad))
                var myRot = pPos.rot + (isGrpSel ? (root.stateRef.rotation ?? 0.0) : (grp.rotation ?? 0.0))
                var mySx = pPos.scaleX * ((isGrpSel ? (root.stateRef.scaleX ?? 1.0) : (grp.scaleX ?? 1.0)) * (isGrpSel ? (root.stateRef.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0)))
                var mySy = pPos.scaleY * ((isGrpSel ? (root.stateRef.scaleY ?? 1.0) : (grp.scaleY ?? 1.0)) * (isGrpSel ? (root.stateRef.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0)))
                return { x: wx, y: wy, rot: myRot, scaleX: mySx, scaleY: mySy }
            }
        }
        var rx = isGrpSel ? root.stateRef.posX_ratio : (grp.posX_ratio ?? 0.5)
        var ry = isGrpSel ? root.stateRef.posY_ratio : (grp.posY_ratio ?? 0.5)
        var rot = isGrpSel ? (root.stateRef.rotation ?? 0.0) : (grp.rotation ?? 0.0)
        var sx = (isGrpSel ? (root.stateRef.scaleX ?? 1.0) : (grp.scaleX ?? 1.0)) * (isGrpSel ? (root.stateRef.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0))
        var sy = (isGrpSel ? (root.stateRef.scaleY ?? 1.0) : (grp.scaleY ?? 1.0)) * (isGrpSel ? (root.stateRef.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0))
        return { x: Math.round(rx * root.screenWidth), y: Math.round(ry * root.screenHeight), rot: rot, scaleX: sx, scaleY: sy }
    }

    readonly property var parentGroupWorldPos: getGroupWorldPos(parentGroup)
    readonly property real groupRatioX: isParentGroupSelected ? root.stateRef.posX_ratio : (parentGroup ? (parentGroup.posX_ratio ?? 0.5) : 0.5)
    readonly property real groupRatioY: isParentGroupSelected ? root.stateRef.posY_ratio : (parentGroup ? (parentGroup.posY_ratio ?? 0.5) : 0.5)

    readonly property real parentGroupScaleX: isParentGroupSelected ? (root.stateRef.scaleX ?? 1.0) : (parentGroup ? (parentGroup.scaleX ?? 1.0) : 1.0)
    readonly property real parentGroupScaleY: isParentGroupSelected ? (root.stateRef.scaleY ?? 1.0) : (parentGroup ? (parentGroup.scaleY ?? 1.0) : 1.0)
    readonly property real parentGroupUniformScale: isParentGroupSelected ? (root.stateRef.uniformScale ?? 1.0) : (parentGroup ? (parentGroup.uniformScale ?? 1.0) : 1.0)
    readonly property real parentGroupRotation: parentGroup ? parentGroupWorldPos.rot : 0.0
    readonly property real parentGroupPerspX: isParentGroupSelected ? (root.stateRef.perspectiveX ?? 0.0) : (parentGroup ? (parentGroup.perspectiveX ?? 0.0) : 0.0)
    readonly property real parentGroupPerspY: isParentGroupSelected ? (root.stateRef.perspectiveY ?? 0.0) : (parentGroup ? (parentGroup.perspectiveY ?? 0.0) : 0.0)
    readonly property real parentGroupPerspDist: isParentGroupSelected ? (root.stateRef.perspectiveDistance ?? 800.0) : (parentGroup ? (parentGroup.perspectiveDistance ?? 800.0) : 800.0)
    readonly property real effGroupScaleX: parentGroup ? parentGroupWorldPos.scaleX : 1.0
    readonly property real effGroupScaleY: parentGroup ? parentGroupWorldPos.scaleY : 1.0

    readonly property real basePosX: {
        if (parentGroup) {
            var grpX = parentGroupWorldPos.x
            var unrotX = (effectiveData.groupOffsetX ?? 0) * effGroupScaleX
            var unrotY = (effectiveData.groupOffsetY ?? 0) * effGroupScaleY
            var rad = parentGroupRotation * (Math.PI / 180.0)
            var rotX = unrotX * Math.cos(rad) - unrotY * Math.sin(rad)
            return grpX + Math.round(rotX)
        }
        return effectiveData ? Math.round((effectiveData.posX_ratio ?? 0.5) * root.screenWidth) : Math.round(root.screenWidth / 2)
    }
    readonly property real basePosY: {
        if (parentGroup) {
            var grpY = parentGroupWorldPos.y
            var unrotX = (effectiveData.groupOffsetX ?? 0) * effGroupScaleX
            var unrotY = (effectiveData.groupOffsetY ?? 0) * effGroupScaleY
            var rad = parentGroupRotation * (Math.PI / 180.0)
            var rotY = unrotX * Math.sin(rad) + unrotY * Math.cos(rad)
            return grpY + Math.round(rotY)
        }
        return effectiveData ? Math.round((effectiveData.posY_ratio ?? 0.38) * root.screenHeight) : Math.round(root.screenHeight * 0.38)
    }

    // Objetivo instantáneo de parallax (desplazamiento del wallpaper + expansión radial por zoom alrededor del centro)
    readonly property real zoomOffsetX: (basePosX - root.screenWidth / 2) * (root.wallpaperZoomFactor - 1.0)
    readonly property real zoomOffsetY: (basePosY - root.screenHeight / 2) * (root.wallpaperZoomFactor - 1.0)

    readonly property real targetParallaxX: isParallaxActive ? ((wallpaperParallaxX + zoomOffsetX) * parallaxFactor) : 0
    readonly property real targetParallaxY: isParallaxActive ? ((wallpaperParallaxY + zoomOffsetY) * parallaxFactor) : 0

    // Propiedad animable (recibe el target via Binding con suavizado en lockstep)
    property real effectiveParallaxX: 0
    property real effectiveParallaxY: 0

    Binding { target: root; property: "effectiveParallaxX"; value: root.targetParallaxX }
    Binding { target: root; property: "effectiveParallaxY"; value: root.targetParallaxY }

    readonly property real objPosX: basePosX + effectiveParallaxX
    readonly property real objPosY: basePosY + effectiveParallaxY

    readonly property real objScaleX: effectiveData ? (effectiveData.scaleX ?? 1.0) : 1.0
    readonly property real objScaleY: effectiveData ? (effectiveData.scaleY ?? 1.0) : 1.0
    readonly property real objUniformScale: effectiveData ? (effectiveData.uniformScale ?? 1.0) : 1.0
    readonly property real objRotation: (effectiveData ? (effectiveData.rotation ?? 0.0) : 0.0) + (parentGroup ? parentGroupRotation : 0.0)
    readonly property real objPerspX: (effectiveData ? (effectiveData.perspectiveX ?? 0.0) : 0.0) + (parentGroup ? parentGroupPerspX : 0.0)
    readonly property real objPerspY: (effectiveData ? (effectiveData.perspectiveY ?? 0.0) : 0.0) + (parentGroup ? parentGroupPerspY : 0.0)
    readonly property real objPerspDist: parentGroup ? parentGroupPerspDist : (effectiveData ? (effectiveData.perspectiveDistance ?? 800.0) : 800.0)
    readonly property bool hasPerspective: Math.abs(objPerspX) > 0.01 || Math.abs(objPerspY) > 0.01
    readonly property real objOpacity: effectiveData ? (effectiveData.elementOpacity ?? 1.0) : 1.0

    readonly property bool responsiveScale: {
        if (isParentGroupSelected) return root.stateRef.responsiveScale ?? false
        if (parentGroup) return parentGroup.responsiveScale ?? false
        return effectiveData ? (effectiveData.responsiveScale ?? true) : true
    }
    readonly property real effectiveMonitorScale: responsiveScale ? root.monitorScaleFactor : 1.0
    readonly property bool isMediaTrackInfo: objType === "media_title" || objType === "media_artist" || objType === "media_position" || objType === "media_duration"
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effGroupScaleY * effectiveParallaxScale)
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effGroupScaleX * effectiveParallaxScale)
    readonly property int renderedFontSize: Math.max(8, Math.round((effectiveData ? (effectiveData.baseFontSize ?? (objType === "date" ? 32 : (root.isMediaTrackInfo ? (objType === "media_title" ? 13 : 11) : (root.isMediaText ? 18 : 110)))) : 110) * effScaleY * effectiveMonitorScale))

    // ── Dimensiones del Contenido (Base Desacoplada & Renderizada) ──
    readonly property real unscaledContentW: isMediaTrackInfo
        ? Math.max(20, effectiveData ? (effectiveData.baseWidth ?? (objType === "media_position" || objType === "media_duration" ? 60 : 218)) : (objType === "media_position" || objType === "media_duration" ? 60 : 218))
        : Math.max(40, Math.ceil((timeText.implicitWidth / (effScaleY * effectiveMonitorScale)) + 24))
    readonly property real unscaledContentH: isMediaTrackInfo
        ? Math.max(14, effectiveData ? (effectiveData.baseHeight ?? (objType === "media_artist" || objType === "media_position" || objType === "media_duration" ? 18 : 20)) : (objType === "media_artist" || objType === "media_position" || objType === "media_duration" ? 18 : 20))
        : Math.max(20, Math.ceil((timeText.implicitHeight / (effScaleY * effectiveMonitorScale)) + 14))

    readonly property real contentW: isMediaTrackInfo
        ? Math.max(20, Math.round(unscaledContentW * effScaleX * effectiveMonitorScale))
        : Math.max(40, Math.ceil(timeText.implicitWidth + (24 * effScaleY * effectiveMonitorScale)))
    readonly property real contentH: isMediaTrackInfo
        ? Math.max(14, Math.round(unscaledContentH * effScaleY * effectiveMonitorScale))
        : Math.max(20, Math.ceil(timeText.implicitHeight + (14 * effScaleY * effectiveMonitorScale)))

    // ── Marquee para Título y Artista cuando el texto desborda el viewport ──
    readonly property bool trackTextOverflows: isMediaTrackInfo && (timeText.implicitWidth > (root.contentW - 4))
    readonly property real marqueeGap: 36
    readonly property real marqueeStride: timeText.implicitWidth + marqueeGap
    property real marqueeOffset: 0

    SequentialAnimation {
        id: trackMarqueeAnim
        running: root.trackTextOverflows && (!GamemodeService || !GamemodeService.gamemodeActive)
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
        if (root.isMediaTrackInfo) {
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

    readonly property bool isSelected: root.clockData ? (root.stateRef && root.stateRef.selectedObjectId === root.clockData.id && root.visible) : true

    onUnscaledContentWChanged: {
        if (root.isSelected && root.stateRef && root.visible) {
            root.stateRef.activeContentWidth = root.unscaledContentW
        }
    }
    onUnscaledContentHChanged: {
        if (root.isSelected && root.stateRef && root.visible) {
            root.stateRef.activeContentHeight = root.unscaledContentH
        }
    }
    onIsSelectedChanged: {
        if (root.isSelected && root.stateRef && root.visible) {
            root.stateRef.activeContentWidth = root.unscaledContentW
            root.stateRef.activeContentHeight = root.unscaledContentH
        }
    }
    Component.onCompleted: {
        if (root.isSelected && root.stateRef && root.visible) {
            root.stateRef.activeContentWidth = root.unscaledContentW
            root.stateRef.activeContentHeight = root.unscaledContentH
        }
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
    readonly property real objLetterSpacing: effectiveData ? (effectiveData.letterSpacing ?? 0.0) : 0.0
    readonly property string objTextAlign: effectiveData ? (effectiveData.textAlign ?? "center") : "center"
    readonly property int effectiveHAlign: {
        if (objTextAlign === "left") return Text.AlignLeft
        if (objTextAlign === "right") return Text.AlignRight
        if (objTextAlign === "justify") return Text.AlignJustify
        return Text.AlignHCenter
    }

    // ── Colores ──
    readonly property color objTextColor: {
        if (root.isAuthFeedback) {
            if (root.isEditMode) {
                var pState = effectiveData ? (effectiveData.previewState ?? "fail") : "fail"
                if (pState === "caps") {
                    return effectiveData && effectiveData.capsLockColor ? effectiveData.capsLockColor : Theme.warning
                }
                return effectiveData && effectiveData.wrongPasswordColor ? effectiveData.wrongPasswordColor : Theme.danger
            }
            if (root.isWrongPassword) {
                return effectiveData && effectiveData.wrongPasswordColor ? effectiveData.wrongPasswordColor : Theme.danger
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
        if (root.isAuthFeedback) return (root.isWrongPassword || root.isCapsLockOn)
        if (root.isMediaText && effectiveData && effectiveData.hideWhenNoMedia) {
            if (!root.hasPlayer || !root.player.trackTitle) return false
        }
        return true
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
            x: Math.round(root.objPosX + root.objShadowOffsetX - root.contentW / 2)
            y: Math.round(root.objPosY + root.objShadowOffsetY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            transformOrigin: Item.Center
            opacity: root.objOpacity
            clip: root.isMediaTrackInfo

            Item {
                id: shadowInner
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

                layer.enabled: root.objShadowBlur > 0.0 || root.hasPerspective
                layer.smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: root.objShadowBlur
                    blurMax: 48
                }

                Text {
                    id: shadowText
                    anchors.fill: root.isMediaTrackInfo ? undefined : parent
                    anchors.verticalCenter: root.isMediaTrackInfo ? parent.verticalCenter : undefined
                    x: root.isMediaTrackInfo ? root.getTrackTextX(shadowText.implicitWidth) : 0
                    horizontalAlignment: root.isMediaTrackInfo ? Text.AlignLeft : root.effectiveHAlign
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
                    visible: root.isMediaTrackInfo && root.trackTextOverflows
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
    // 2. EFECTO macOS FROSTED GLASS (Arquitectura Desacoplada de 2 Etapas)
    // ─────────────────────────────────────────────────────────────────────────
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
        blurEnabled: root.objBlurEnabled && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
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
            clip: root.isMediaTrackInfo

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
                    anchors.fill: root.isMediaTrackInfo ? undefined : parent
                    anchors.verticalCenter: root.isMediaTrackInfo ? parent.verticalCenter : undefined
                    x: root.isMediaTrackInfo ? root.getTrackTextX(maskText.implicitWidth) : 0
                    horizontalAlignment: root.isMediaTrackInfo ? Text.AlignLeft : root.effectiveHAlign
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
                    visible: root.isMediaTrackInfo && root.trackTextOverflows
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
        visible: root.objBlurEnabled && (root.wallpaperPath !== "" || root.wallpaperItem !== null)
        source: blurredWallpaper
        maskSource: timeTextMask
        maskEnabled: true
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. TEXTO SUPERIOR (Tinte de Color + Trazado / Borde Vectorial)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        opacity: root.objOpacity

        Item {
            id: timeTextOuter
            x: Math.round(root.objPosX - root.contentW / 2)
            y: Math.round(root.objPosY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            transformOrigin: Item.Center
            clip: root.isMediaTrackInfo

            Item {
                id: timeTextItem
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

                // Aislar CurveRendering de la proyección Matrix4x4 no-afín:
                // rasterizar el texto primero como textura, luego proyectar el quad.
                layer.enabled: root.hasPerspective
                layer.smooth: true

                Text {
                    id: timeText
                    anchors.fill: root.isMediaTrackInfo ? undefined : parent
                    anchors.verticalCenter: root.isMediaTrackInfo ? parent.verticalCenter : undefined
                    x: root.isMediaTrackInfo ? root.getTrackTextX(timeText.implicitWidth) : 0
                    horizontalAlignment: root.isMediaTrackInfo ? Text.AlignLeft : root.effectiveHAlign
                    verticalAlignment: Text.AlignVCenter
                    text: root.displayString
                    color: root.objBlurEnabled
                        ? Qt.hsva(root.objTextColor.hsvHue,
                                  root.objTextColor.hsvSaturation,
                                  root.objTextColor.hsvValue,
                                  root.objGlassTintOpacity)
                        : root.objTextColor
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
                    visible: root.isMediaTrackInfo && root.trackTextOverflows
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

    // ─────────────────────────────────────────────────────────────────────────
    // 4. ÁREA TÁCTIL LOCAL DE SELECCIÓN (Con Hover y Drill-Down Estilo Figma)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: clockTouchArea
        x: Math.round(root.objPosX - (root.isMediaTrackInfo ? root.contentW : (root.contentW * (root.effScaleX / root.effScaleY))) / 2)
        y: Math.round(root.objPosY - root.contentH / 2)
        width: Math.max(20, Math.round(root.isMediaTrackInfo ? root.contentW : (root.contentW * (root.effScaleX / root.effScaleY))))
        height: Math.max(14, Math.round(root.contentH))
        rotation: root.objRotation
        transformOrigin: Item.Center

        transform: PerspectiveTransform {
            originX: clockTouchArea.width / 2
            originY: clockTouchArea.height / 2
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        readonly property bool isSelected: root.stateRef && root.stateRef.isObjectSelected(root.clockData.id)

        // Contorno sutil al pasar el cursor (Hover Figma Style)
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            border.width: 1
            radius: 4
            visible: clockMA.containsMouse && !clockTouchArea.isSelected && root.isEditMode && root.stateRef.hudVisible
        }

        // Etiqueta flotante con el nombre de la capa
        Rectangle {
            visible: clockMA.containsMouse && !clockTouchArea.isSelected && root.isEditMode && root.stateRef.hudVisible
            anchors.bottom: parent.top
            anchors.bottomMargin: 4
            anchors.left: parent.left
            height: 18
            implicitWidth: clockNameTxt.implicitWidth + 10
            radius: 4
            color: Theme.accent

            Text {
                id: clockNameTxt
                anchors.centerIn: parent
                text: root.clockData.name || (root.clockData.type === "date" ? "Fecha" : (root.clockData.type === "custom_text" ? "Texto" : (root.clockData.type === "auth_feedback" ? "Mensaje de Autenticación" : (root.clockData.type === "media_title" ? "Título de Canción" : (root.clockData.type === "media_artist" ? "Artista" : (root.clockData.type === "media_position" ? "Tiempo Actual" : (root.clockData.type === "media_duration" ? "Duración" : "Reloj")))))))
                color: Theme.surface
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            }
        }

        MouseArea {
            id: clockMA
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            enabled: root.clockData !== null && root.stateRef.hudVisible && !root.isEffectivelyLocked && !(root.stateRef && root.stateRef.spacePressed)
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => {
                if (root.screen && root.stateRef) {
                    root.stateRef.setActiveScreenDirectly(root.screen)
                }
                if (root.clockData) {
                    if (mouse.button === Qt.RightButton) {
                        if (!root.stateRef.isObjectSelected(root.clockData.id)) {
                            root.stateRef.selectObject(root.clockData.id, false)
                        }
                        var gPos = mapToItem(null, mouse.x, mouse.y)
                        root.stateRef.showContextMenu(gPos.x, gPos.y, root.clockData.id)
                        mouse.accepted = true
                        return
                    }
                    var isMulti = !!((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed))
                    if (!isMulti && root.clockData.groupId && (!root.stateRef.selectedObjectId || (root.stateRef.selectedObjectId !== root.clockData.groupId && root.stateRef.selectedObjectId !== root.clockData.id))) {
                        root.stateRef.selectObject(root.clockData.groupId, false)
                    } else {
                        root.stateRef.selectObject(root.clockData.id, isMulti)
                    }
                    root.stateRef.requestEditorFocus()
                }
                mouse.accepted = true
            }
            onDoubleClicked: mouse => {
                if (root.clockData && root.stateRef) {
                    root.stateRef.selectObject(root.clockData.id, false)
                }
                mouse.accepted = true
            }
            onPositionChanged: {
                if (root.stateRef && root.stateRef.altPressed) {
                    root.stateRef.computeAltMeasure(root.clockData.id, root.screenWidth, root.screenHeight)
                }
            }
            onExited: {
                if (root.stateRef) {
                    root.stateRef.clearAltMeasure()
                }
            }
        }
    }
}
