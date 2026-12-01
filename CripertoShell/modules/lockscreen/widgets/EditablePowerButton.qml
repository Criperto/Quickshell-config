import QtQuick
import QtQuick.Effects
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var buttonData: null
    property var context: null

    signal actionTriggered(string action)

    objectData: buttonData

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 44) : 44
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 44) : 44
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(16, Math.round(baseW * effScaleX))
    contentHeight: Math.max(16, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH
    visualGraphicWidth: Math.max(12, Math.round(Math.min(contentWidth, contentHeight)))
    visualGraphicHeight: Math.max(12, Math.round(Math.min(contentWidth, contentHeight)))

    readonly property string powerAction: {
        if (effectiveData && effectiveData.powerAction) return effectiveData.powerAction
        var t = effectiveData ? effectiveData.type : ""
        if (t === "power_shutdown") return "shutdown"
        if (t === "power_reboot") return "reboot"
        if (t === "power_suspend") return "suspend"
        if (t === "power_logout") return "logout"
        return "shutdown"
    }

    readonly property string defaultIcon: {
        if (powerAction === "shutdown") return "shutdown.svg"
        if (powerAction === "reboot") return "reboot.svg"
        if (powerAction === "suspend") return "suspend.svg"
        if (powerAction === "logout") return "logout.svg"
        return "shutdown.svg"
    }

    readonly property string iconName: (effectiveData && effectiveData.iconName) ? effectiveData.iconName : defaultIcon
    readonly property bool hasUniformScaleExpr: root.getExpr("uniformScale") !== ""
    readonly property bool hoverPressEffects: effectiveData ? (effectiveData.hoverPressEffects ?? true) : true
    isInteractivelyHovered: !root.isEditMode && !root.hasActions && btnArea.containsMouse
    isInteractivelyPressed: !root.isEditMode && !root.hasActions && btnArea.pressed

    // Estado activo cuando esta acción de energía está pendiente de autenticación
    readonly property bool isActionPending: (!root.isEditMode && root.context && root.context.pendingPowerAction === root.powerAction)

    readonly property color baseColor: {
        if (isActionPending) return Theme.warning || Theme.accent
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "accent")
    }

    LockColorPropertyDriver {
        id: driverTextColor
        propName: "textColor"
        baseColor: root.baseColor
        expression: root.getExpr("textColor")
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }

    readonly property color effectiveColor: root.getExpr("textColor") !== "" ? driverTextColor.value : root.baseColor
    readonly property var effectiveGradient: (!root.isActionPending && effectiveData) ? (effectiveData.gradient || null) : null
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

    function triggerAction() {
        if (root.context && !root.context.unlockInProgress) {
            root.actionTriggered(root.powerAction)
            root.context.requestPowerAction(root.powerAction)
        }
    }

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

        // Icono SVG con Súper-Resolución y Mipmapping
        Loader {
            anchors.fill: parent
            active: root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
            sourceComponent: LockLiquidGlass {
                anchors.fill: parent
                shapeMode: 1.0
                maskSource: iconBuffer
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
                visible: !root.objLiquidGlassEnabled
                source: Theme.iconsPath + root.iconName
                sourceSize: Qt.size(iconBuffer.baseSize, iconBuffer.baseSize)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true

                scale: {
                    if (root.isActionPending) return 1.15
                    if (root.isRuntimeInteractive && !root.hasUniformScaleExpr) {
                        return root.isWidgetPressed ? 0.90 : (root.isWidgetHovered ? 1.08 : 1.0)
                    }
                    return 1.0
                }
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                layer.enabled: root.visible
                layer.smooth: true
                layer.mipmap: true
                layer.effect: root.hasGradient ? powerGradEffectComp : powerSolidEffectComp

                Component {
                    id: powerSolidEffectComp
                    MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.effectiveColor
                        brightness: root.isActionPending ? 0.25 : ((root.isRuntimeInteractive && root.hoverPressEffects && root.isWidgetHovered) ? 0.15 : 0.0)
                    }
                }
                Component {
                    id: powerGradEffectComp
                    LockGradientEffect {
                        gradientData: root.effectiveGradient
                    }
                }
            }
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            enabled: root.isRuntimeInteractive && !root.hasActions
            hoverEnabled: enabled && (root.hoverPressEffects || root.isActionPending || root.hasInteractiveExpr)
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.triggerAction()
            }
        }
    }
}
