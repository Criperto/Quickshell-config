// ─────────────────────────────────────────────────────────────────────────────
// EditableWeatherIcon.qml — Elemento Visual de Icono Meteorológico en Lockscreen.
//
// Muestra el icono de la condición meteorológica actual (Open-Meteo).
// Sigue la configuración de weather.conf (WeatherConfig.useColoredIcons):
//   - Modo Color: Renderiza los SVGs ilustrados a color sin alterar su paleta.
//   - Modo Monocromático: Permite colorización personalizada vía MultiEffect y Theme/Pywal.
// Elemento puramente visual derivado de WidgetWrapper, sin interactividad táctil/ratón.
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import QtQuick.Effects
import quickshell 1.0
import ".."

WidgetWrapper {
    id: root

    property var iconData: null
    property alias weatherIconData: root.iconData
    objectData: iconData

    property var screen: null
    property real screenWidth: 1920
    property real screenHeight: 1080
    property real monitorScaleFactor: 1.0
    property bool isEditMode: false

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 36) : 36
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 36) : 36
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(16, Math.round(baseW * effScaleX))
    contentHeight: Math.max(16, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH
    touchWidth: Math.max(16, Math.round(contentWidth))
    touchHeight: Math.max(16, Math.round(contentHeight))
    objectDisplayName: (root.iconData && root.iconData.name) ? root.iconData.name : "Icono de Clima"

    readonly property bool isColorMode: WeatherConfig.useColoredIcons

    readonly property color effectiveColor: {
        if (!effectiveData) return Theme.text
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "text")
    }

    readonly property real effectiveOpacity: effectiveData ? (effectiveData.elementOpacity ?? 1.0) : 1.0

    // ── Sombras ──
    readonly property bool objShadowEnabled: effectiveData ? (effectiveData.shadowEnabled ?? false) : false
    readonly property real objShadowOffsetX: effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0
    readonly property real objShadowOffsetY: effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0
    readonly property real objShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property color objShadowColor: {
        if (!effectiveData) return "#000000"
        if (effectiveData.isCustomShadowColor) return effectiveData.customShadowHex || "#000000"
        return ColorUtils.resolveColor(effectiveData.shadowColorChoice ?? "black")
    }
    readonly property real objShadowAlpha: effectiveData ? (effectiveData.customShadowAlpha ?? 0.85) : 0.85

    readonly property bool hasPerspective: Math.abs(objPerspX) > 0.01 || Math.abs(objPerspY) > 0.01

    // ── Visual Container ──
    Item {
        id: visualContainer
        x: Math.round(root.objPosX - root.contentWidth / 2)
        y: Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        transformOrigin: Item.Center
        opacity: root.effectiveOpacity

        transform: PerspectiveTransform {
            originX: root.contentWidth / 2
            originY: root.contentHeight / 2
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        layer.enabled: (root.hasPerspective || root.objShadowEnabled) && root.visible
        layer.smooth: true
        layer.effect: MultiEffect {
            shadowEnabled: root.objShadowEnabled
            shadowHorizontalOffset: root.objShadowOffsetX
            shadowVerticalOffset: root.objShadowOffsetY
            shadowBlur: root.objShadowBlur
            shadowColor: Qt.hsva(root.objShadowColor.hsvHue, root.objShadowColor.hsvSaturation, root.objShadowColor.hsvValue, root.objShadowAlpha)
        }

        // ── Icono SVG con Súper-Resolución y Mipmapping ──
        Item {
            id: iconBuffer
            readonly property real baseSize: Math.max(256, Math.min(parent.width, parent.height))
            width: baseSize
            height: baseSize
            anchors.centerIn: parent
            scale: Math.min(parent.width, parent.height) / baseSize
            transformOrigin: Item.Center

            Image {
                id: iconImage
                anchors.fill: parent
                source: WeatherService.iconPath
                sourceSize: Qt.size(iconBuffer.baseSize, iconBuffer.baseSize)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true

                layer.enabled: (!root.isColorMode) && root.visible
                layer.smooth: true
                layer.mipmap: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.effectiveColor
                }
            }
        }
    }
}
