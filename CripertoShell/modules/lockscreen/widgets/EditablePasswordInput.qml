// EditablePasswordInput — Campo de entrada visual de contraseña para el Lockscreen.
//
// Muestra placeholder localizado cuando está vacío y glifos animados (círculos o
// formas vectoriales personalizadas) al escribir la contraseña con soporte para
// auto-scroll horizontal al desbordar el tamaño del widget.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "."
import ".."
import "../LockAuthMessages.js" as LockAuthMessages

WidgetWrapper {
    id: root

    /** Datos del widget provenientes de EditorState */
    property var passwordData: null

    /** Contexto de autenticación PAM (LockContext) */
    property var context: null

    /** Señal emitida al hacer clic para enfocar la entrada en modo producción */
    signal inputClicked()

    objectData: passwordData

    // Dimensiones base y escala
    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 280) : 280
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 44) : 44
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(20, Math.round(baseW * effScaleX))
    contentHeight: Math.max(10, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    // Estado de Contraseña y Reactividad
    readonly property string passwordText: root.context ? root.context.currentText : ""
    readonly property bool placeholderVisible: passwordText.length === 0
    readonly property int dotsCount: passwordText.length

    ListModel {
        id: dotsModel
    }

    function syncDotsModel() {
        var targetCount = root.passwordText.length
        if (targetCount === 0) {
            dotsModel.clear()
            return
        }
        while (dotsModel.count < targetCount) {
            dotsModel.append({ charIndex: dotsModel.count })
        }
        while (dotsModel.count > targetCount) {
            dotsModel.remove(dotsModel.count - 1)
        }
    }

    onPasswordTextChanged: syncDotsModel()
    Component.onCompleted: syncDotsModel()

    readonly property bool isCustomShapesActive: {
        if (!effectiveData) return false
        return (effectiveData.useCustomShapes === true) && !!effectiveData.glyphGroupId
    }

    readonly property var glyphList: (isCustomShapesActive && root.stateRef && effectiveData && effectiveData.glyphGroupId)
        ? root.stateRef.resolvePasswordGlyphs(effectiveData.glyphGroupId)
        : []
    readonly property int glyphCount: glyphList.length

    readonly property real baseGlyphSize: effectiveData ? (effectiveData.glyphSize ?? 14) : 14
    readonly property string exprGlyphSize: root.getExpr("glyphSize")
    LockPropertyDriver {
        id: driverGlyphSize
        propName: "glyphSize"
        baseValue: root.baseGlyphSize
        expression: root.exprGlyphSize
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real effGlyphSizeRaw: root.exprGlyphSize !== "" ? driverGlyphSize.value : root.baseGlyphSize

    readonly property real effectiveGlyphSize: isCustomShapesActive
        ? Math.max(3, Math.round(effGlyphSizeRaw * effScaleY))
        : Math.max(3, Math.round(root.renderedFontSize * 0.45))

    readonly property real baseGlyphSpacing: effectiveData ? (effectiveData.glyphSpacing ?? 10) : 10
    readonly property string exprGlyphSpacing: root.getExpr("glyphSpacing")
    LockPropertyDriver {
        id: driverGlyphSpacing
        propName: "glyphSpacing"
        baseValue: root.baseGlyphSpacing
        expression: root.exprGlyphSpacing
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real effGlyphSpacingRaw: root.exprGlyphSpacing !== "" ? driverGlyphSpacing.value : root.baseGlyphSpacing

    readonly property alias dotsRowRef: dotsRow

    // Propiedades Tipográficas
    readonly property string fontFamily: {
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

    readonly property real baseRawFontSize: effectiveData ? (effectiveData.baseFontSize ?? 20) : 20
    readonly property string exprFontSize: root.getExpr("baseFontSize")
    LockPropertyDriver {
        id: driverFontSize
        propName: "baseFontSize"
        baseValue: root.baseRawFontSize
        expression: root.exprFontSize
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real baseFontSize: root.exprFontSize !== "" ? driverFontSize.value : root.baseRawFontSize
    readonly property real renderedFontSize: Math.max(4, Math.round(baseFontSize * effScaleY))

    readonly property int effectiveFontWeight: effectiveData ? (effectiveData.fontWeight ?? Font.Normal) : Font.Normal
    readonly property bool effectiveFontItalic: effectiveData ? (effectiveData.fontItalic ?? false) : false

    readonly property real baseLetterSpacing: effectiveData ? (effectiveData.letterSpacing ?? 3.0) : 3.0
    readonly property string exprLetterSpacing: root.getExpr("letterSpacing")
    LockPropertyDriver {
        id: driverLetterSpacing
        propName: "letterSpacing"
        baseValue: root.baseLetterSpacing
        expression: root.exprLetterSpacing
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real minScale: Math.min(root.effScaleX, root.effScaleY)
    readonly property real effectiveLetterSpacing: (root.exprLetterSpacing !== "" ? driverLetterSpacing.value : root.baseLetterSpacing) * root.effScaleX

    readonly property color baseTextColor: {
        if (!effectiveData) return Theme.text
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "text")
    }

    LockColorPropertyDriver {
        id: driverTextColor
        propName: "textColor"
        baseColor: root.baseTextColor
        expression: root.getExpr("textColor")
        scopeId: root.scopeId
        objId: root.effectiveData ? (root.effectiveData.id ?? "") : ""
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }

    readonly property color effectiveTextColor: root.getExpr("textColor") !== "" ? driverTextColor.value : root.baseTextColor
    readonly property var effectiveFillGradient: effectiveData ? (effectiveData.gradient || null) : null
    readonly property bool hasFillGradient: Boolean(root.effectiveFillGradient && root.effectiveFillGradient.enabled)

    readonly property string objTextAlign: effectiveData ? (effectiveData.textAlign ?? "center") : "center"
    readonly property int effectiveHAlign: {
        if (objTextAlign === "left") return Text.AlignLeft
        if (objTextAlign === "right") return Text.AlignRight
        if (objTextAlign === "justify") return Text.AlignJustify
        return Text.AlignHCenter
    }

    readonly property real effectiveOpacity: root.objOpacity

    // Sombras
    readonly property bool objShadowEnabled: effectiveData ? (effectiveData.shadowEnabled ?? false) : false
    readonly property real _shadowScale: Math.min(root.effScaleX, root.effScaleY)
    readonly property real objShadowOffsetX: (effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0) * _shadowScale
    readonly property real objShadowOffsetY: (effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0) * _shadowScale
    readonly property real objShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property color objShadowColor: {
        if (!effectiveData) return "#000000"
        if (effectiveData.isCustomShadowColor) return effectiveData.customShadowHex || "#000000"
        return ColorUtils.resolveColor(effectiveData.shadowColorChoice ?? "black")
    }
    readonly property real objShadowAlpha: effectiveData ? (effectiveData.customShadowAlpha ?? 0.85) : 0.85

    // Contenedor Principal con Transformaciones
    Item {
        id: visualContainer
        x: Math.round(root.objPosX - root.contentWidth / 2)
        y: Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        transformOrigin: Item.Center
        opacity: root.effectiveOpacity
        visible: root.visible && (root.isEditMode || root.effectiveOpacity > 0.001)

        transform: [
            PerspectiveTransform {
                originX: root.contentWidth * root.objPivotX
                originY: root.contentHeight * root.objPivotY
                perspX: root.objPerspX
                perspY: root.objPerspY
                focalDistance: root.objPerspDist
            },
            Translate {
                id: shakeTranslate
                x: visualContainer._shakeRawX * root.minScale
            }
        ]
        property real _shakeRawX: 0

        // Aislar CurveRendering de proyección no afín
        layer.enabled: root.objShadowEnabled && root.visible && !LockEnv.gamemodeActive
        layer.smooth: true
        layer.effect: (root.objShadowEnabled && root.visible && !LockEnv.gamemodeActive) ? inputShadowComp : null

        Component {
            id: inputShadowComp
            MultiEffect {
                shadowEnabled: !LockEnv.gamemodeActive
                shadowHorizontalOffset: root.objShadowOffsetX
                shadowVerticalOffset: root.objShadowOffsetY
                shadowBlur: HyprlandConfig.blurEnabled ? root.objShadowBlur : 0.0
                blurMax: Math.min(48, HyprlandConfig.quickshellBlurMax)
                shadowColor: Qt.hsva(root.objShadowColor.hsvHue, root.objShadowColor.hsvSaturation, root.objShadowColor.hsvValue, root.objShadowAlpha)
            }
        }

        // Shake animado al fallar contraseña (deshabilitado por defecto; configurable en shakeOnFail)
        Connections {
            target: root.context
            function onShowFailureChanged() {
                var doShake = root.effectiveData ? (root.effectiveData.shakeOnFail === true) : false
                if (doShake && root.context && root.context.showFailure && LockEnv.animationsAllowed && !LockEnv.gamemodeActive) {
                    shakeAnim.restart()
                }
            }
        }

        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: visualContainer; property: "_shakeRawX"; to: -10; duration: 50; easing.type: Easing.OutQuad }
            NumberAnimation { target: visualContainer; property: "_shakeRawX"; to:  10; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: visualContainer; property: "_shakeRawX"; to:  -8; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: visualContainer; property: "_shakeRawX"; to:   8; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: visualContainer; property: "_shakeRawX"; to:  -4; duration: 40; easing.type: Easing.InOutQuad }
            NumberAnimation { target: visualContainer; property: "_shakeRawX"; to:   0; duration: 40; easing.type: Easing.InQuad }
        }

        Loader {
            anchors.fill: parent
            active: root.visible && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
            sourceComponent: LockLiquidGlass {
                anchors.fill: parent
                shapeMode: 0.0
                radiusTopLeft: Math.round(12 * root.minScale)
                radiusTopRight: Math.round(12 * root.minScale)
                radiusBottomRight: Math.round(12 * root.minScale)
                radiusBottomLeft: Math.round(12 * root.minScale)
                sharedSource: root.sharedWallpaperGlassSource
                wallpaperItem: root.wallpaperItem
                centerPos: Qt.point(root.objPosX, root.objPosY)
                screenSize: Qt.size(root.screenWidth, root.screenHeight)
                rotation: root.objRotation

                bezel: Math.max(1.0, root.objLiquidBezel * root.minScale)
                thickness: root.objLiquidThickness * root.minScale
                ior: root.objLiquidIor
                dispersion: root.objLiquidDispersion
                frost: root.objLiquidFrost
                saturation: root.objLiquidSaturation
                rim: root.objLiquidRim
                lightAngle: root.objLiquidLightAngle
                tintColor: root.effectiveTextColor
                tintGradient: root.hasFillGradient ? root.effectiveFillGradient : null
                tintAmount: root.objLiquidTintAmount
            }
        }

        // Contenedor con Recorte (Clip a las dimensiones del gizmo)
        Item {
            id: contentClipItem
            anchors.fill: parent
            clip: true

            // 1. placeholder cuando está vacío
            Text {
                id: placeholderText
                anchors.fill: parent
                anchors.leftMargin: Math.round(8 * effScaleX)
                anchors.rightMargin: Math.round(8 * effScaleX)
                visible: root.placeholderVisible
                text: {
                    var _lang = I18n.currentLanguage
                    if (root.context && root.context.pendingPowerAction && root.context.pendingPowerAction !== "") {
                        return LockAuthMessages.formatActionMessage(root.context.pendingPowerAction, "", I18n)
                    }
                    return I18n.t("common.auth.password_placeholder")
                }
                color: root.hasFillGradient ? "#ffffff" : root.effectiveTextColor
                opacity: 0.45
                layer.enabled: root.hasFillGradient && root.visible && root.placeholderVisible
                layer.smooth: true
                layer.effect: (root.hasFillGradient && root.visible && root.placeholderVisible) ? fillGradEffectComp : null
                font {
                    family: root.fontFamily
                    pixelSize: root.renderedFontSize
                    weight: root.effectiveFontWeight
                    italic: root.effectiveFontItalic
                    letterSpacing: root.effectiveLetterSpacing
                }
                horizontalAlignment: root.effectiveHAlign
                verticalAlignment: Text.AlignVCenter
                renderType: Text.CurveRendering
                elide: Text.ElideRight
            }

            // Pool de Arquetipos de Glifos (Offscreen)
            // Renderiza exactamente UNA instancia por figura o subgrupo del grupo de contraseña.
            // Puntos animados al escribir la contraseña
            Item {
                id: dotsContainer
                anchors.fill: parent
                anchors.leftMargin: Math.round(8 * effScaleX)
                anchors.rightMargin: Math.round(8 * effScaleX)
                visible: !root.placeholderVisible

                Row {
                    id: dotsRow
                    spacing: root.isCustomShapesActive
                        ? Math.round(root.effGlyphSpacingRaw * effScaleX)
                        : Math.max(2, Math.round(root.renderedFontSize * 0.35))
                    anchors.verticalCenter: parent.verticalCenter

                    // Posicionamiento horizontal según textAlign y auto-scroll cuando desborda:
                    x: {
                        var availW = dotsContainer.width
                        var dotsW = dotsRow.implicitWidth
                        if (dotsW <= availW) {
                            if (root.objTextAlign === "left") return 0
                            if (root.objTextAlign === "right") return availW - dotsW
                            return Math.round((availW - dotsW) / 2)
                        } else {
                            // Al desbordar el tamaño del gizmo, mantener visible el extremo de escritura
                            return availW - dotsW
                        }
                    }

                    Behavior on x {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
                    }

                    Repeater {
                        id: dotsRepeater
                        model: dotsModel

                        delegate: Item {
                            id: glyphDelegate
                            required property int index
                            required property int charIndex

                            readonly property int archeIndex: {
                                if (!root.glyphCount) return 0
                                if (effectiveData && effectiveData.glyphDistribution === "random") {
                                    return Math.floor(Math.abs(Math.sin(glyphDelegate.charIndex + 1) * 10000)) % root.glyphCount
                                }
                                return glyphDelegate.charIndex % root.glyphCount
                            }

                            readonly property var targetObj: (root.glyphList && root.glyphList.length > 0) ? (root.glyphList[archeIndex] ?? null) : null

                            width: root.effectiveGlyphSize
                            height: root.effectiveGlyphSize
                            scale: 1.0

                            Component.onCompleted: {
                                if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                                    glyphDelegate.scale = 0.0
                                    glyphAnim.start()
                                }
                            }

                            // Regla Global: NumberAnimation en property "scale", NUNCA ScaleAnimator
                            NumberAnimation {
                                id: glyphAnim
                                target: glyphDelegate
                                property: "scale"
                                from: 0.0
                                to: 1.0
                                duration: 220
                                easing.type: Easing.OutBack
                                easing.overshoot: 2.5
                            }

                            // 1. Forma por defecto: círculo simple
                            Rectangle {
                                anchors.fill: parent
                                visible: !root.isCustomShapesActive || !glyphDelegate.targetObj
                                radius: width / 2
                                color: root.hasFillGradient ? "#ffffff" : root.effectiveTextColor
                                antialiasing: true
                                smooth: true
                                layer.enabled: root.hasFillGradient && root.visible && !root.placeholderVisible && (!root.isCustomShapesActive || !glyphDelegate.targetObj)
                                layer.smooth: true
                                layer.effect: (root.hasFillGradient && root.visible && !root.placeholderVisible && (!root.isCustomShapesActive || !glyphDelegate.targetObj)) ? fillGradEffectComp : null
                            }

                            // 2. Glifo vectorial independiente con soporte de morphing e intro
                            Loader {
                                anchors.fill: parent
                                visible: root.isCustomShapesActive && Boolean(glyphDelegate.targetObj)
                                active: visible
                                sourceComponent: (glyphDelegate.targetObj && glyphDelegate.targetObj.type === "group")
                                    ? compositeComp
                                    : microShapeComp

                                Component {
                                    id: microShapeComp
                                    MicroShapeRenderer {
                                        shapeData: glyphDelegate.targetObj
                                        stateRef: root.stateRef
                                        scopeId: (effectiveData && effectiveData.glyphGroupId) ? effectiveData.glyphGroupId : root.scopeId
                                        glyphWidth: root.effectiveGlyphSize
                                        glyphHeight: root.effectiveGlyphSize
                                        fallbackColor: root.effectiveTextColor
                                    }
                                }

                                Component {
                                    id: compositeComp
                                    CompositeGlyphRenderer {
                                        groupData: glyphDelegate.targetObj
                                        stateRef: root.stateRef
                                        scopeId: (effectiveData && effectiveData.glyphGroupId) ? effectiveData.glyphGroupId : root.scopeId
                                        glyphWidth: root.effectiveGlyphSize
                                        glyphHeight: root.effectiveGlyphSize
                                        fallbackColor: root.effectiveTextColor
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Indicador visual de modo prueba activo en el editor
        Rectangle {
            anchors.fill: parent
            radius: Math.round(8 * root.minScale)
            color: "transparent"
            border.color: Theme.accent
            border.width: Math.max(1, 1.5 * root.minScale)
            opacity: (root.isEditMode && root.stateRef && root.stateRef.passwordTestingActive) ? 0.85 : 0.0
            visible: opacity > 0

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150 }
            }
        }

        // Interacción en Lockscreen Normal y Test de Modo Editor
        MouseArea {
            anchors.fill: parent
            enabled: !root.isEditMode || root.isInteractivePreview || (root.stateRef && root.stateRef.selectedObjectId === (root.objectData ? root.objectData.id : ""))
            cursorShape: Qt.IBeamCursor
            onClicked: {
                if (!root.isEditMode) {
                    root.inputClicked()
                } else if (root.stateRef) {
                    root.stateRef.passwordTestingActive = true
                }
            }
        }
    }

    Component {
        id: fillGradEffectComp
        LockGradientEffect {
            gradientData: root.effectiveFillGradient
        }
    }
}
