import QtQuick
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

    contentWidth: Math.max(8, Math.round(baseW * effScaleX))
    contentHeight: Math.max(8, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH
    visualGraphicWidth: Math.max(6, Math.round(Math.min(contentWidth, contentHeight)))
    visualGraphicHeight: Math.max(6, Math.round(Math.min(contentWidth, contentHeight)))

    readonly property string iconName: (effectiveData && effectiveData.iconName) ? effectiveData.iconName : "send.svg"
    readonly property bool _fpAutoEnabled: effectiveData ? (effectiveData.autoFingerprintIcon !== false) : true
    readonly property int _fpTextLen: (root.context && root.context.currentText !== undefined && String(root.context.currentText).length > 0)
        ? String(root.context.currentText).length
        : (LockEnv.hasSimOverride("passwordLength") ? LockEnv.passwordLength : 0)
    readonly property bool _fpAvail: LockEnv.hasSimOverride("fingerprintAvailable")
        ? LockEnv.fingerprintAvailable
        : (root.context ? !!root.context.fingerprintAvailable : false)
    readonly property bool _showFingerprintMode: _fpAutoEnabled && _fpAvail && _fpTextLen === 0
    readonly property string _fpState: LockEnv.hasSimOverride("fingerprintState")
        ? LockEnv.fingerprintState
        : (root.context ? (root.context.fingerprintState || "idle") : LockEnv.fingerprintState)
    readonly property string effectiveIconName: _showFingerprintMode
        ? ((_fpState === "error") ? "fingerprint-off.svg" : "fingerprint.svg")
        : root.iconName
    readonly property bool _fpScanningActive: _showFingerprintMode && (LockEnv.hasSimOverride("fingerprintScanning")
        ? LockEnv.fingerprintScanning
        : (root.context ? !!root.context.fingerprintScanning : LockEnv.fingerprintScanning))
    readonly property bool hoverPressEffects: effectiveData ? (effectiveData.hoverPressEffects ?? true) : true
    isInteractivelyHovered: !root.isEditMode && !root.hasActions && btnArea.containsMouse
    isInteractivelyPressed: !root.isEditMode && !root.hasActions && btnArea.pressed

    readonly property color baseTextColor: {
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "accent")
    }

    LockColorPropertyDriver {
        id: driverTextColor
        propName: "textColor"
        baseColor: root.baseTextColor
        expression: root.getExpr("textColor")
        scopeId: root.scopeId
        objId: root.stableObjId
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }

    readonly property color effectiveColor: root.getExpr("textColor") !== "" ? driverTextColor.value : root.baseTextColor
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

        Loader {
            id: submitShadowLoader
            anchors.fill: submitIcon
            opacity: submitIcon.opacity
            active: root.objShadowEnabled && root.visible && !LockEnv.gamemodeActive
            sourceComponent: SvgIconShadow {
                source: Theme.iconsPath + root.effectiveIconName
                graphicWidth: root.visualGraphicWidth
                graphicHeight: root.visualGraphicHeight
                iconScale: submitIcon.iconScale
                animateScale: submitIcon.animateScale
                iconScaleDuration: submitIcon.iconScaleDuration
                shadowColor: root.objShadowColor
                shadowAlpha: root.objShadowAlpha
                shadowOffsetX: root.objShadowOffsetX
                shadowOffsetY: root.objShadowOffsetY
                shadowBlur: root.objShadowBlur
            }
        }

        Loader {
            anchors.fill: submitIcon
            active: root.visible && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
            sourceComponent: LockLiquidGlass {
                anchors.fill: parent
                shapeMode: 1.0
                maskSource: submitIcon.maskItem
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

        CrispSvgIcon {
            id: submitIcon
            anchors.centerIn: parent
            width: root.visualGraphicWidth
            height: root.visualGraphicHeight
            source: Theme.iconsPath + root.effectiveIconName
            colorizationColor: root.effectiveColor
            gradientData: root.hasGradient ? root.effectiveGradient : null
            brightness: (root.isRuntimeInteractive && root.hoverPressEffects && root.isWidgetHovered) ? 0.15 : 0.0
            colorizeEnabled: true
            glassMaskOnly: root.objLiquidGlassEnabled
            animateScale: true
            iconScale: (root.isRuntimeInteractive && root.hoverPressEffects)
                ? (root.isWidgetPressed ? 0.90 : (root.isWidgetHovered ? 1.08 : 1.0))
                : 1.0

            SequentialAnimation on opacity {
                running: root._fpScanningActive && root.visible && LockEnv.animationsAllowed && !root.objLiquidGlassEnabled
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 0.45; duration: 650; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.45; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                onRunningChanged: {
                    if (!running) submitIcon.opacity = 1.0
                }
            }
        }

        Connections {
            target: root
            function onTapped() {
                root.submitClicked()
                root.triggerSubmit()
            }
        }

        MouseArea {
            id: btnArea
            anchors.centerIn: parent
            width: Math.max(parent.width, root.touchWidth)
            height: Math.max(parent.height, root.touchHeight)
            enabled: root.isRuntimeInteractive && !root.hasActions && root.hitboxEffectiveEnabled && root.objOpacity > 0.01
            hoverEnabled: enabled && (root.hoverPressEffects || root.hasInteractiveExpr)
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.submitClicked()
                root.triggerSubmit()
            }
        }
    }
}
