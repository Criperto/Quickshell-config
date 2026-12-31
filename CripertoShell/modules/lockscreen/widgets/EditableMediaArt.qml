// EditableMediaArt.qml — Portada / Carátula de Álbum MPRIS para el Lockscreen.
//
// Muestra la imagen de portada activa de MPRIS con soporte para esquinas redondeadas,
// bordes, sombras, desenfoque y perspectiva 3D. Si no hay portada activa, muestra un
// placeholder personalizable o se auto-oculta según la opción hideWhenNoCover.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var shapeData: null
    property alias mediaArtData: root.shapeData
    property alias innerCard: innerCard
    objectData: shapeData


    // Override para pruebas unitarias (hereda playerOverride/player/hasPlayer de WidgetWrapper)
    readonly property string coverUrl: (player && player.trackArtUrl) ? player.trackArtUrl : LockEnv.mediaArtUrl
    readonly property bool hasEffectiveCover: coverUrl !== "" || (playerOverride === undefined && LockEnv.hasCover)
    readonly property bool showCoverImage: coverUrl !== "" && coverImage.status !== Image.Error

    readonly property bool hideWhenNoCover: effectiveData ? (effectiveData.hideWhenNoCover ?? false) : false
    readonly property bool hideWhenNoMedia: effectiveData ? (effectiveData.hideWhenNoMedia ?? false) : false

    baseContentWidth: effectiveData ? (effectiveData.baseWidth ?? 160) : 160
    baseContentHeight: effectiveData ? (effectiveData.baseHeight ?? 160) : 160

    // Dimensiones
    readonly property real baseW: driverWidth.value
    readonly property real baseH: driverHeight.value
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(20, (root.isPositionAnimating || root.isSizeAnimating) ? (baseW * effScaleX) : Math.round(baseW * effScaleX))
    contentHeight: Math.max(20, (root.isPositionAnimating || root.isSizeAnimating) ? (baseH * effScaleY) : Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    // Esquinas redondeadas
    readonly property real baseRadiusUniform: effectiveData ? (effectiveData.radiusUniform ?? 16.0) : 16.0
    readonly property bool radiusIndependent: effectiveData ? (effectiveData.radiusIndependent ?? false) : false
    readonly property real baseRadiusTopLeft: effectiveData ? (effectiveData.radiusTopLeft ?? baseRadiusUniform) : baseRadiusUniform
    readonly property real baseRadiusTopRight: effectiveData ? (effectiveData.radiusTopRight ?? baseRadiusUniform) : baseRadiusUniform
    readonly property real baseRadiusBottomRight: effectiveData ? (effectiveData.radiusBottomRight ?? baseRadiusUniform) : baseRadiusUniform
    readonly property real baseRadiusBottomLeft: effectiveData ? (effectiveData.radiusBottomLeft ?? baseRadiusUniform) : baseRadiusUniform

    readonly property string exprRadiusUniform: root.getExpr("radiusUniform")
    readonly property string exprRadiusTopLeft: root.getExpr("radiusTopLeft")
    readonly property string exprRadiusTopRight: root.getExpr("radiusTopRight")
    readonly property string exprRadiusBottomRight: root.getExpr("radiusBottomRight")
    readonly property string exprRadiusBottomLeft: root.getExpr("radiusBottomLeft")

    LockPropertyDriver {
        id: driverRadiusUniform
        propName: "radiusUniform"
        baseValue: root.baseRadiusUniform
        expression: root.exprRadiusUniform
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverRadiusTopLeft
        propName: "radiusTopLeft"
        baseValue: root.baseRadiusTopLeft
        expression: root.exprRadiusTopLeft
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverRadiusTopRight
        propName: "radiusTopRight"
        baseValue: root.baseRadiusTopRight
        expression: root.exprRadiusTopRight
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverRadiusBottomRight
        propName: "radiusBottomRight"
        baseValue: root.baseRadiusBottomRight
        expression: root.exprRadiusBottomRight
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverRadiusBottomLeft
        propName: "radiusBottomLeft"
        baseValue: root.baseRadiusBottomLeft
        expression: root.exprRadiusBottomLeft
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }

    readonly property real radiusUniform: root.exprRadiusUniform !== "" ? driverRadiusUniform.value : root.baseRadiusUniform
    readonly property real radiusTopLeft: root.exprRadiusTopLeft !== "" ? driverRadiusTopLeft.value : root.baseRadiusTopLeft
    readonly property real radiusTopRight: root.exprRadiusTopRight !== "" ? driverRadiusTopRight.value : root.baseRadiusTopRight
    readonly property real radiusBottomRight: root.exprRadiusBottomRight !== "" ? driverRadiusBottomRight.value : root.baseRadiusBottomRight
    readonly property real radiusBottomLeft: root.exprRadiusBottomLeft !== "" ? driverRadiusBottomLeft.value : root.baseRadiusBottomLeft

    readonly property real radiusScaleFactor: Math.min(root.effScaleX, root.effScaleY)
    readonly property real effRadiusUniform: Math.max(0, root.isAnyTransformAnimating ? (root.radiusUniform * radiusScaleFactor) : Math.round(root.radiusUniform * radiusScaleFactor))
    readonly property real effRadiusTopLeft: Math.max(0, root.isAnyTransformAnimating ? ((root.radiusIndependent ? root.radiusTopLeft : root.radiusUniform) * radiusScaleFactor) : Math.round((root.radiusIndependent ? root.radiusTopLeft : root.radiusUniform) * radiusScaleFactor))
    readonly property real effRadiusTopRight: Math.max(0, root.isAnyTransformAnimating ? ((root.radiusIndependent ? root.radiusTopRight : root.radiusUniform) * radiusScaleFactor) : Math.round((root.radiusIndependent ? root.radiusTopRight : root.radiusUniform) * radiusScaleFactor))
    readonly property real effRadiusBottomRight: Math.max(0, root.isAnyTransformAnimating ? ((root.radiusIndependent ? root.radiusBottomRight : root.radiusUniform) * radiusScaleFactor) : Math.round((root.radiusIndependent ? root.radiusBottomRight : root.radiusUniform) * radiusScaleFactor))
    readonly property real effRadiusBottomLeft: Math.max(0, root.isAnyTransformAnimating ? ((root.radiusIndependent ? root.radiusBottomLeft : root.radiusUniform) * radiusScaleFactor) : Math.round((root.radiusIndependent ? root.radiusBottomLeft : root.radiusUniform) * radiusScaleFactor))

    // Colores del placeholder
    readonly property color coverPlaceholderColor: {
        if (!effectiveData) return Theme.surface
        if (effectiveData.isCustomColor || effectiveData.isCustomCoverColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "surface")
    }

    readonly property color placeholderIconColor: {
        if (!effectiveData) return Theme.text
        if (effectiveData.isCustomStrokeColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customStrokeHex, effectiveData.customStrokeHue, effectiveData.customStrokeSat, effectiveData.customStrokeVal)
        }
        return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "text")
    }

    // Bordes y Trazo
    readonly property bool strokeEnabled: effectiveData ? (effectiveData.strokeEnabled ?? false) : false
    readonly property real baseStrokeWidth: effectiveData ? (effectiveData.strokeWidth ?? 1.5) : 1.5
    readonly property string exprStrokeWidth: root.getExpr("strokeWidth")
    LockPropertyDriver {
        id: driverStrokeWidth
        propName: "strokeWidth"
        baseValue: root.baseStrokeWidth
        expression: root.exprStrokeWidth
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }
    readonly property real strokeWidth: Math.max(0.0, root.exprStrokeWidth !== "" ? driverStrokeWidth.value : root.baseStrokeWidth)
    readonly property color strokeColor: {
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomStrokeColor) {
            return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 1, 1.0)
        }
        return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
    }
    readonly property var effectiveFillGradient: effectiveData ? (effectiveData.gradient || null) : null
    readonly property bool hasFillGradient: Boolean(!root.hasEffectiveCover && root.effectiveFillGradient && root.effectiveFillGradient.enabled)
    readonly property var effectiveStrokeGradient: effectiveData ? (effectiveData.strokeGradient || null) : null
    readonly property bool hasStrokeGradient: Boolean(root.strokeEnabled && root.effectiveStrokeGradient && root.effectiveStrokeGradient.enabled)

    // Sombras
    readonly property bool objShadowEnabled: effectiveData ? (effectiveData.shadowEnabled ?? false) : false
    readonly property real _shadowScale: Math.min(root.effScaleX, root.effScaleY)
    readonly property real objShadowOffsetX: (effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0) * _shadowScale
    readonly property real objShadowOffsetY: (effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0) * _shadowScale
    readonly property real objShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property color objShadowColor: {
        if (!effectiveData) return "#000000"
        var a = effectiveData.customShadowAlpha ?? 0.85
        if (effectiveData.isCustomShadowColor) {
            return Qt.hsva(effectiveData.customShadowHue ?? 0, effectiveData.customShadowSat ?? 0, effectiveData.customShadowVal ?? 0, a)
        }
        return ColorUtils.resolveColorWithAlpha(effectiveData.shadowColorChoice ?? "black", a)
    }

    // Contenedor Visual Principal
    Item {
        id: visualContainer
        x: root.isAnyTransformAnimating ? (root.objPosX - root.contentWidth / 2) : Math.round(root.objPosX - root.contentWidth / 2)
        y: root.isAnyTransformAnimating ? (root.objPosY - root.contentHeight / 2) : Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        opacity: root.objOpacity
        transformOrigin: Item.Center

        transform: PerspectiveTransform {
            originX: root.contentWidth * root.objPivotX
            originY: root.contentHeight * root.objPivotY
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        layer.enabled: root.objShadowEnabled && root.visible && !LockEnv.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: root.objShadowEnabled && !LockEnv.gamemodeActive
            shadowColor: root.objShadowColor
            shadowBlur: HyprlandConfig.blurEnabled ? root.objShadowBlur : 0.0
            blurMax: Math.min(48, HyprlandConfig.quickshellBlurMax)
            shadowHorizontalOffset: root.objShadowOffsetX
            shadowVerticalOffset: root.objShadowOffsetY
        }

        // Contenedor con clipping real a radio de esquinas para portada y placeholder
        ClippingRectangle {
            id: innerCard
            anchors.fill: parent
            radius: root.radiusIndependent ? 0 : root.effRadiusUniform
            topLeftRadius: root.effRadiusTopLeft
            topRightRadius: root.effRadiusTopRight
            bottomRightRadius: root.effRadiusBottomRight
            bottomLeftRadius: root.effRadiusBottomLeft
            color: (root.showCoverImage || root.hasFillGradient) ? "transparent" : root.coverPlaceholderColor
            border.color: root.hasStrokeGradient ? "transparent" : root.strokeColor
            border.width: (!root.hasStrokeGradient && root.strokeEnabled) ? Math.max(1, Math.round(root.strokeWidth)) : 0

            // 0. Fondo degradado cuando no hay portada (carga diferida)
            Loader {
                anchors.fill: parent
                active: root.hasFillGradient && root.visible && !root.showCoverImage
                sourceComponent: LockGradientFill {
                    anchors.fill: parent
                    gradientData: root.effectiveFillGradient
                }
            }

            // 1. Imagen de Portada activa (sourceSize estable en cubetas de 256px para evitar recargas y parpadeos al animar)
            Image {
                id: coverImage
                anchors.fill: parent
                visible: root.showCoverImage
                source: root.coverUrl
                readonly property int desiredTexDim: Math.min(512, Math.max(256, Math.ceil((Math.max(width, height) * 2.0) / 256.0) * 256))
                property int stableTexDim: 256
                onDesiredTexDimChanged: {
                    if (!root.isAnyTransformAnimating && desiredTexDim > stableTexDim) {
                        stableTexDim = desiredTexDim
                    }
                }
                Connections {
                    target: root
                    function onIsAnyTransformAnimatingChanged() {
                        if (!root.isAnyTransformAnimating && coverImage.desiredTexDim > coverImage.stableTexDim) {
                            coverImage.stableTexDim = coverImage.desiredTexDim
                        }
                    }
                }
                Component.onCompleted: stableTexDim = desiredTexDim
                sourceSize: Qt.size(stableTexDim, stableTexDim)
                fillMode: Image.PreserveAspectCrop
                mipmap: true
                smooth: true
                asynchronous: true
                cache: false
            }

            // 2. Placeholder cuando no hay carátula disponible
            Item {
                id: placeholderContainer
                anchors.fill: parent
                visible: !root.showCoverImage

                CrispSvgIcon {
                    anchors.centerIn: parent
                    width: Math.max(8, Math.round(parent.width * 0.40))
                    height: width
                    source: Theme.iconsPath + (effectiveData && effectiveData.iconName ? effectiveData.iconName : "music-note.svg")
                    colorizationColor: root.placeholderIconColor
                    colorizeEnabled: true
                }
            }
        }

        // Borde con degradado independiente encima de innerCard
        Rectangle {
            anchors.fill: parent
            visible: root.hasStrokeGradient
            color: "transparent"
            radius: root.radiusIndependent ? 0 : root.effRadiusUniform
            topLeftRadius: root.effRadiusTopLeft
            topRightRadius: root.effRadiusTopRight
            bottomRightRadius: root.effRadiusBottomRight
            bottomLeftRadius: root.effRadiusBottomLeft
            border.color: "#ffffff"
            border.width: root.strokeEnabled ? Math.max(1, Math.round(root.strokeWidth)) : 0
            layer.enabled: root.hasStrokeGradient && root.visible
            layer.smooth: true
            layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
        }
    }

    Component {
        id: strokeGradEffectComp
        LockGradientEffect {
            gradientData: root.effectiveStrokeGradient
        }
    }
}
