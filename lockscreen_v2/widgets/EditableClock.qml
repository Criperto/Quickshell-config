import QtQuick
import QtQuick.Effects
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

    readonly property var effectiveData: clockData ? clockData : root.stateRef

    property var currentDate: new Date()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.currentDate = new Date()
    }

    // ── Formateador de Fecha Localizada (Reutiliza languages/<lang>/common.json) ──
    function getLocalizedDateString(d, formatIdx) {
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
    readonly property string objType: effectiveData ? (effectiveData.type ?? "clock") : "clock"

    readonly property string displayString: {
        if (objType === "date") {
            var df = effectiveData ? (effectiveData.dateFormat ?? 0) : 0
            return root.getLocalizedDateString(root.currentDate, df)
        }
        if (objType === "custom_text") {
            return effectiveData ? (effectiveData.customContent ?? "Quickshell Lockscreen") : "Quickshell Lockscreen"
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

    readonly property bool parallaxFollow: effectiveData ? (effectiveData.parallaxFollow ?? false) : false
    readonly property real parallaxFactor: effectiveData ? (effectiveData.parallaxFactor ?? 1.0) : 1.0

    readonly property bool isParallaxActive: parallaxFollow && parallaxEnabled && root.stateRef && !root.stateRef.isInteracting
    readonly property real targetParallaxScale: isParallaxActive ? (1.0 + (root.wallpaperZoomFactor - 1.0) * root.parallaxFactor) : 1.0
    property real effectiveParallaxScale: 1.0
    Binding { target: root; property: "effectiveParallaxScale"; value: root.targetParallaxScale }
    Behavior on effectiveParallaxScale {
        enabled: !root.isParallaxActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }

    // ── Propiedades de Posición y Transformación ──
    readonly property real basePosX: effectiveData ? (clockData ? Math.round((clockData.posX_ratio ?? 0.5) * root.screenWidth) : root.stateRef.posX) : Math.round(root.screenWidth / 2)
    readonly property real basePosY: effectiveData ? (clockData ? Math.round((clockData.posY_ratio ?? 0.38) * root.screenHeight) : root.stateRef.posY) : Math.round(root.screenHeight * 0.38)

    // Objetivo instantáneo de parallax (desplazamiento del wallpaper + expansión radial por zoom alrededor del centro)
    readonly property real zoomOffsetX: (basePosX - root.screenWidth / 2) * (root.wallpaperZoomFactor - 1.0)
    readonly property real zoomOffsetY: (basePosY - root.screenHeight / 2) * (root.wallpaperZoomFactor - 1.0)

    readonly property real targetParallaxX: isParallaxActive ? ((wallpaperParallaxX + zoomOffsetX) * parallaxFactor) : 0
    readonly property real targetParallaxY: isParallaxActive ? ((wallpaperParallaxY + zoomOffsetY) * parallaxFactor) : 0

    // Propiedad animable (recibe el target via Binding con suavizado)
    property real effectiveParallaxX: 0
    property real effectiveParallaxY: 0

    Binding { target: root; property: "effectiveParallaxX"; value: root.targetParallaxX }
    Binding { target: root; property: "effectiveParallaxY"; value: root.targetParallaxY }

    // Behavior solo activo cuando parallax está APAGADO:
    //   - ON  → tracking en tiempo real sin lag adicional (el wallpaper provee su propia animación)
    //   - OFF → anima suavemente de vuelta a neutral (escala=1, desplazamiento=0)
    Behavior on effectiveParallaxX {
        enabled: !root.isParallaxActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }
    Behavior on effectiveParallaxY {
        enabled: !root.isParallaxActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }

    readonly property real objPosX: basePosX + effectiveParallaxX
    readonly property real objPosY: basePosY + effectiveParallaxY

    readonly property real objScaleX: effectiveData ? (effectiveData.scaleX ?? 1.0) : 1.0
    readonly property real objScaleY: effectiveData ? (effectiveData.scaleY ?? 1.0) : 1.0
    readonly property real objUniformScale: effectiveData ? (effectiveData.uniformScale ?? 1.0) : 1.0
    readonly property real objRotation: effectiveData ? (effectiveData.rotation ?? 0.0) : 0.0
    readonly property real objOpacity: effectiveData ? (effectiveData.elementOpacity ?? 1.0) : 1.0

    // ── Escalas efectivas para Renderizado Vectorial Nítido ──
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale)
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale)
    readonly property int renderedFontSize: Math.max(12, Math.round((effectiveData ? (effectiveData.baseFontSize ?? (objType === "date" ? 32 : 110)) : 110) * effScaleY))

    // ── Dimensiones del Contenido (Base Desacoplada & Renderizada) ──
    readonly property real unscaledContentW: Math.max(40, Math.ceil((timeText.implicitWidth / effScaleY) + 24))
    readonly property real unscaledContentH: Math.max(20, Math.ceil((timeText.implicitHeight / effScaleY) + 14))

    readonly property real contentW: Math.max(40, Math.ceil(timeText.implicitWidth + (24 * effScaleY)))
    readonly property real contentH: Math.max(20, Math.ceil(timeText.implicitHeight + (14 * effScaleY)))

    readonly property bool isSelected: root.clockData ? (root.stateRef && root.stateRef.selectedObjectId === root.clockData.id) : true

    onUnscaledContentWChanged: {
        if (root.isSelected && root.stateRef) {
            root.stateRef.activeContentWidth = root.unscaledContentW
        }
    }
    onUnscaledContentHChanged: {
        if (root.isSelected && root.stateRef) {
            root.stateRef.activeContentHeight = root.unscaledContentH
        }
    }
    onIsSelectedChanged: {
        if (root.isSelected && root.stateRef) {
            root.stateRef.activeContentWidth = root.unscaledContentW
            root.stateRef.activeContentHeight = root.unscaledContentH
        }
    }
    Component.onCompleted: {
        if (root.isSelected && root.stateRef) {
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

    // ── Colores ──
    readonly property color objTextColor: {
        if (!effectiveData) return Theme.text
        if (effectiveData.isCustomColor) return Qt.hsva(effectiveData.customHue ?? 0, effectiveData.customSat ?? 0, effectiveData.customVal ?? 1, 1.0)
        var tc = effectiveData.textColorChoice ?? "text"
        if (tc === "accent") return Theme.accent
        if (tc === "color1") return Theme.color1
        if (tc === "color2") return Theme.color2
        if (tc === "color7") return Theme.color7
        if (tc === "white") return "#ffffff"
        return Theme.text
    }

    readonly property bool objStrokeEnabled: effectiveData ? (effectiveData.strokeEnabled ?? false) : false
    readonly property color objStrokeColor: {
        if (!effectiveData) return "#000000"
        if (effectiveData.isCustomStrokeColor) return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 0, 1.0)
        var sc = effectiveData.strokeColorChoice ?? "black"
        if (sc === "black") return "#000000"
        if (sc === "white") return "#ffffff"
        if (sc === "accent") return Theme.accent
        if (sc === "text") return Theme.text
        return "#000000"
    }

    readonly property bool objShadowEnabled: effectiveData ? (effectiveData.shadowEnabled ?? false) : false
    readonly property real objShadowOffsetX: effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0
    readonly property real objShadowOffsetY: effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0
    readonly property real objShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property color objShadowColor: {
        if (!effectiveData) return Qt.rgba(0, 0, 0, 0.85)
        var a = effectiveData.customShadowAlpha ?? 0.85
        if (effectiveData.isCustomShadowColor) return Qt.hsva(effectiveData.customShadowHue ?? 0, effectiveData.customShadowSat ?? 0, effectiveData.customShadowVal ?? 0, a)
        var shc = effectiveData.shadowColorChoice ?? "black"
        if (shc === "black") return Qt.rgba(0, 0, 0, a)
        if (shc === "accent") return Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, a)
        if (shc === "color1") return Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue, a)
        if (shc === "color2") return Qt.hsva(Theme.color2.hsvHue, Theme.color2.hsvSaturation, Theme.color2.hsvValue, a)
        if (shc === "color7") return Qt.hsva(Theme.color7.hsvHue, Theme.color7.hsvSaturation, Theme.color7.hsvValue, a)
        if (shc === "white") return Qt.rgba(1, 1, 1, a)
        return Qt.rgba(0, 0, 0, a)
    }

    readonly property bool objBlurEnabled: effectiveData ? (effectiveData.blurEnabled ?? false) : false
    readonly property real objBlurAmount: effectiveData ? (effectiveData.blurAmount ?? 0.85) : 0.85
    readonly property real objBlurMax: effectiveData ? (effectiveData.blurMax ?? 48.0) : 48.0
    readonly property real objGlassTintOpacity: effectiveData ? (effectiveData.glassTintOpacity ?? 0.35) : 0.35

    visible: effectiveData ? (effectiveData.visible !== false) : true

    // ─────────────────────────────────────────────────────────────────────────
    // 1. CAPA DE SOMBRA EXTERIOR PROYECTADA (Vectorial Nítida)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: shadowContainer
        anchors.fill: parent
        visible: root.objShadowEnabled

        Item {
            x: Math.round(root.objPosX + root.objShadowOffsetX - root.contentW / 2)
            y: Math.round(root.objPosY + root.objShadowOffsetY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            transformOrigin: Item.Center
            opacity: root.objOpacity

            Text {
                id: shadowText
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.displayString
                color: root.objShadowColor
                scale: root.effScaleX / root.effScaleY
                transformOrigin: Item.Center
                renderType: Text.CurveRendering

                font {
                    family: root.objFontFamily
                    pixelSize: root.renderedFontSize
                    weight: root.objFontWeight
                    styleName: root.objStyleName
                    italic: root.objFontItalic
                    letterSpacing: root.objLetterSpacing * root.effScaleY
                }
            }

            layer.enabled: root.objShadowBlur > 0.0
            layer.smooth: true
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: root.objShadowBlur
                blurMax: 48
            }

            Text {
                anchors.centerIn: parent
                text: root.displayString
                color: root.objShadowColor
                renderType: Text.CurveRendering
                font {
                    family: root.objFontFamily
                    pixelSize: root.renderedFontSize
                    letterSpacing: root.objLetterSpacing
                    weight: root.objFontWeight
                    italic: root.objFontItalic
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
        blurEnabled: root.objBlurEnabled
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
            x: Math.round(root.objPosX - root.contentW / 2)
            y: Math.round(root.objPosY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            transformOrigin: Item.Center

            transform: Scale {
                xScale: root.effScaleY > 0 ? (root.effScaleX / root.effScaleY) : 1.0
                yScale: 1.0
                origin.x: root.contentW / 2
                origin.y: root.contentH / 2
            }

            Text {
                anchors.centerIn: parent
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
            x: Math.round(root.objPosX - root.contentW / 2)
            y: Math.round(root.objPosY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            transformOrigin: Item.Center

            transform: Scale {
                xScale: root.effScaleY > 0 ? (root.effScaleX / root.effScaleY) : 1.0
                yScale: 1.0
                origin.x: root.contentW / 2
                origin.y: root.contentH / 2
            }

            Text {
                id: timeText
                anchors.centerIn: parent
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
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 4. ÁREA TÁCTIL LOCAL DE SELECCIÓN (Únicamente sobre los límites del elemento)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        x: Math.round(root.objPosX - (root.contentW * (root.effScaleX / root.effScaleY)) / 2)
        y: Math.round(root.objPosY - root.contentH / 2)
        width: Math.max(40, Math.round(root.contentW * (root.effScaleX / root.effScaleY)))
        height: Math.max(20, Math.round(root.contentH))
        rotation: root.objRotation
        transformOrigin: Item.Center

        MouseArea {
            anchors.fill: parent
            enabled: root.clockData !== null && root.stateRef.hudVisible && !root.clockData.locked
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => {
                if (root.clockData) {
                    root.stateRef.selectObject(root.clockData.id)
                }
                mouse.accepted = false
            }
        }
    }
}
