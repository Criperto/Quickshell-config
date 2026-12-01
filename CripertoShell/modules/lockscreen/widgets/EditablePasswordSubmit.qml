import QtQuick
import QtQuick.Effects
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var submitData: null
    property var context: null

    signal submitClicked()

    function triggerSubmit() {
        if (!root.context || root.context.unlockInProgress) return
        if (root._showFingerprintMode) {
            if (typeof root.context.triggerFingerprintScan === "function") {
                root.context.triggerFingerprintScan()
            }
            return
        }
        root.context.tryUnlock()
    }

    objectData: submitData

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

    readonly property string iconName: (effectiveData && effectiveData.iconName) ? effectiveData.iconName : "send.svg"
    readonly property bool _fpAutoEnabled: effectiveData ? (effectiveData.autoFingerprintIcon !== false) : true
    readonly property int _fpTextLen: (root.context && root.context.currentText !== undefined && String(root.context.currentText).length > 0)
        ? String(root.context.currentText).length
        : (LockEnv.hasSimOverride("passwordLength") ? LockEnv.passwordLength : 0)
    readonly property bool _fpAvail: LockEnv.hasSimOverride("fingerprintAvailable")
        ? LockEnv.fingerprintAvailable
        : (root.context ? !!root.context.fingerprintAvailable : false)
    readonly property bool _showFingerprintMode: _fpAutoEnabled && _fpAvail && _fpTextLen === 0
    readonly property string effectiveIconName: _showFingerprintMode
        ? ((LockEnv.fingerprintState === "error") ? "fingerprint-off.svg" : "fingerprint.svg")
        : root.iconName
    readonly property bool _fpScanningActive: _showFingerprintMode && LockEnv.fingerprintScanning
    readonly property bool hoverPressEffects: effectiveData ? (effectiveData.hoverPressEffects ?? true) : true
    isInteractivelyHovered: !root.isEditMode && !root.hasActions && btnArea.containsMouse
    isInteractivelyPressed: !root.isEditMode && !root.hasActions && btnArea.pressed

    readonly property color effectiveColor: {
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "accent")
    }
    readonly property var effectiveGradient: effectiveData ? (effectiveData.gradient || null) : null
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
        // Para evitar pixelación al reducir tamaño o aplicar zoom en el editor:
        // Renderizamos el SVG en un buffer vectorial de alta resolución (256x256 base)
        // con mipmapping activado, y lo escalamos suavemente al tamaño del botón.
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
                source: Theme.iconsPath + root.effectiveIconName
                sourceSize: Qt.size(iconBuffer.baseSize, iconBuffer.baseSize)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true

                SequentialAnimation on opacity {
                    running: root._fpScanningActive && root.visible && LockEnv.animationsAllowed && !root.objLiquidGlassEnabled
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 0.45; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.45; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                    onRunningChanged: {
                        if (!running) iconImage.opacity = 1.0
                    }
                }

                scale: (root.isRuntimeInteractive && root.hoverPressEffects)
                    ? (root.isWidgetPressed ? 0.90 : (root.isWidgetHovered ? 1.08 : 1.0))
                    : 1.0
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                layer.enabled: root.visible
                layer.smooth: true
                layer.mipmap: true
                layer.effect: root.hasGradient ? submitGradEffectComp : submitSolidEffectComp

                Component {
                    id: submitSolidEffectComp
                    MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.effectiveColor
                        brightness: (root.isRuntimeInteractive && root.hoverPressEffects && root.isWidgetHovered) ? 0.15 : 0.0
                    }
                }
                Component {
                    id: submitGradEffectComp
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
            hoverEnabled: enabled && (root.hoverPressEffects || root.hasInteractiveExpr)
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.submitClicked()
                root.triggerSubmit()
            }
        }
    }
}
