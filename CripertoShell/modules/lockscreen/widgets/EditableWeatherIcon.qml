// EditableWeatherIcon.qml — Elemento Visual de Icono Meteorológico en Lockscreen.
//
// Muestra el icono de la condición meteorológica actual (Open-Meteo).
// Sigue la configuración de weather.conf (WeatherConfig.useColoredIcons):
// Modo Color: Renderiza los SVGs ilustrados a color sin alterar su paleta.
// Modo Monocromático: Permite colorización personalizada vía MultiEffect y Theme/Pywal.
// Elemento puramente visual derivado de WidgetWrapper, sin interactividad táctil/ratón.
import QtQuick
import QtQuick.Effects
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var iconData: null
    property alias weatherIconData: root.iconData
    objectData: iconData

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 36) : 36
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 36) : 36
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(16, Math.round(baseW * effScaleX))
    contentHeight: Math.max(16, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH
    visualGraphicWidth: Math.max(12, Math.round(Math.min(contentWidth, contentHeight)))
    visualGraphicHeight: Math.max(12, Math.round(Math.min(contentWidth, contentHeight)))
    touchWidth: Math.max(16, Math.round(contentWidth))
    touchHeight: Math.max(16, Math.round(contentHeight))
    objectDisplayName: (root.iconData && root.iconData.name) ? root.iconData.name : I18n.t("lockscreen.widgets.unnamed_weather_icon", "Weather Icon")

    readonly property bool isColorMode: WeatherConfig.useColoredIcons

    readonly property color effectiveColor: {
        if (!effectiveData) return Theme.text
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "text")
    }
    readonly property var effectiveGradient: (!root.isColorMode && effectiveData) ? (effectiveData.gradient || null) : null
    readonly property bool hasGradient: Boolean(root.effectiveGradient && root.effectiveGradient.enabled)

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

    readonly property bool hasPerspective: Math.abs(objPerspX) > 0.01 || Math.abs(objPerspY) > 0.01

    // Visual Container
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

        transform: PerspectiveTransform {
            originX: root.contentWidth * root.objPivotX
            originY: root.contentHeight * root.objPivotY
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        layer.enabled: root.objShadowEnabled && root.visible && !LockEnv.gamemodeActive
        layer.smooth: true
        layer.effect: MultiEffect {
            shadowEnabled: root.objShadowEnabled && !LockEnv.gamemodeActive
            shadowHorizontalOffset: root.objShadowOffsetX
            shadowVerticalOffset: root.objShadowOffsetY
            shadowBlur: root.objShadowBlur
            shadowColor: Qt.hsva(root.objShadowColor.hsvHue, root.objShadowColor.hsvSaturation, root.objShadowColor.hsvValue, root.objShadowAlpha)
        }

        Loader {
            anchors.fill: parent
            active: root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
            sourceComponent: LockLiquidGlass {
                anchors.fill: parent
                shapeMode: 1.0
                maskSource: iconImage
                sharedSource: root.sharedWallpaperGlassSource
                wallpaperItem: root.wallpaperItem
                centerPos: Qt.point(root.objPosX, root.objPosY)
                screenSize: Qt.size(root.screenWidth, root.screenHeight)
                rotation: root.objRotation

                bezel: root.objLiquidBezel
                thickness: root.objLiquidThickness
                ior: root.objLiquidIor
                dispersion: root.objLiquidDispersion
                frost: root.objLiquidFrost
                saturation: root.objLiquidSaturation
                rim: root.objLiquidRim
                lightAngle: root.objLiquidLightAngle
                tintColor: root.effectiveColor
                tintGradient: root.hasGradient ? root.effectiveGradient : null
                tintAmount: root.objLiquidTintAmount
            }
        }

        Image {
            id: iconImage
            anchors.centerIn: parent
            visible: !root.objLiquidGlassEnabled
            width: root.visualGraphicWidth
            height: root.visualGraphicHeight
            source: WeatherService.iconPath
            sourceSize: Qt.size(Math.max(32, Math.round(root.visualGraphicWidth * 2)), Math.max(32, Math.round(root.visualGraphicHeight * 2)))
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true

            layer.enabled: (!root.isColorMode) && root.visible
            layer.smooth: true
            layer.mipmap: true
            layer.effect: root.hasGradient ? weatherGradEffectComp : weatherSolidEffectComp

            Component {
                id: weatherSolidEffectComp
                MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.effectiveColor
                }
            }
            Component {
                id: weatherGradEffectComp
                LockGradientEffect {
                    gradientData: root.effectiveGradient
                }
            }
        }
    }
}
