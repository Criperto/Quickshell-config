// EditableMediaButton.qml — Botón Modular de Control MPRIS para el Lockscreen.
//
// Soporta 5 acciones multimedia: "prev", "play_pause", "next", "shuffle" y "loop".
// Presenta iconos dinámicos (play/pause, repeat/repeat-one), estado activo resaltado
// para shuffle/loop, feedback táctil/hover y compatibilidad con transformaciones 3D.
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var buttonData: null
    property alias mediaButtonData: root.buttonData
    objectData: buttonData

    // Estado multimedia
    readonly property bool isPlaying: (hasPlayer || LockEnv.hasMedia) && (player ? (player.playbackState === 1 || player.playbackState === MprisPlaybackState.Playing) : LockEnv.isAudioPlaying)
    readonly property bool hideWhenNoMedia: effectiveData ? (effectiveData.hideWhenNoMedia ?? false) : false

    signal actionTriggered(string action)

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 44) : 44
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 44) : 44
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(8, Math.round(baseW * effScaleX))
    contentHeight: Math.max(8, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH
    visualGraphicWidth: Math.max(6, Math.round(Math.min(contentWidth, contentHeight) * 0.55))
    visualGraphicHeight: Math.max(6, Math.round(Math.min(contentWidth, contentHeight) * 0.55))

    readonly property string mediaAction: {
        if (effectiveData && effectiveData.mediaAction) return effectiveData.mediaAction
        var t = effectiveData ? effectiveData.type : ""
        if (t === "media_prev") return "prev"
        if (t === "media_next") return "next"
        if (t === "media_shuffle") return "shuffle"
        if (t === "media_loop") return "loop"
        return "play_pause"
    }

    readonly property string currentIconName: {
        if (mediaAction === "play_pause") return isPlaying ? "pause.svg" : "play.svg"
        if (mediaAction === "loop") {
            var isTrack = hasPlayer ? (player.loopState === 2 || player.loopState === MprisLoopState.Track) : (LockEnv.isLoop === 2)
            return isTrack ? "repeat-one.svg" : "repeat.svg"
        }
        if (mediaAction === "shuffle") return "shuffle.svg"
        if (mediaAction === "prev") return "skip-back.svg"
        if (mediaAction === "next") return "skip-forward.svg"
        return (effectiveData && effectiveData.iconName) ? effectiveData.iconName : "play.svg"
    }

    readonly property bool isActive: {
        if (!hasPlayer && !LockEnv.hasMedia) return false
        if (mediaAction === "shuffle") return player ? player.shuffle === true : (LockEnv.isShuffle === 1)
        if (mediaAction === "loop") return player ? (player.loopState !== 0 && player.loopState !== MprisLoopState.None) : (LockEnv.isLoop > 0)
        return false
    }

    readonly property bool hoverPressEffects: effectiveData ? (effectiveData.hoverPressEffects ?? true) : true
    isInteractivelyHovered: !root.isEditMode && !root.hasActions && btnMouse.containsMouse
    isInteractivelyPressed: !root.isEditMode && !root.hasActions && btnMouse.pressed

    readonly property color baseTextColor: {
        if (isActive) return Theme.accent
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
        objId: root.stableObjId
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
    }

    readonly property color effectiveColor: root.isActive
        ? Theme.accent
        : (root.getExpr("textColor") !== "" ? driverTextColor.value : root.baseTextColor)
    readonly property var effectiveGradient: (!root.isActive && effectiveData) ? (effectiveData.gradient || null) : null
    readonly property bool hasGradient: Boolean(root.effectiveGradient && root.effectiveGradient.enabled)

    readonly property real effectiveOpacity: {
        var baseOp = root.objOpacity
        if (!root.isEditMode && hasPlayer) {
            if (mediaAction === "prev" && player.canGoPrevious === false) return baseOp * 0.40
            if (mediaAction === "next" && player.canGoNext === false) return baseOp * 0.40
            if (mediaAction === "shuffle" && player.shuffleSupported === false) return baseOp * 0.40
            if (mediaAction === "loop" && player.loopSupported === false) return baseOp * 0.40
        }
        return baseOp
    }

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
        root.actionTriggered(root.mediaAction)
        if (player) {
            if (mediaAction === "play_pause") {
                if (player.canTogglePlaying !== false && typeof player.togglePlaying === "function") {
                    player.togglePlaying()
                }
            } else if (mediaAction === "prev") {
                if (player.canGoPrevious !== false && typeof player.previous === "function") {
                    player.previous()
                }
            } else if (mediaAction === "next") {
                if (player.canGoNext !== false && typeof player.next === "function") {
                    player.next()
                }
            } else if (mediaAction === "shuffle") {
                if (player.shuffleSupported !== false) {
                    player.shuffle = !player.shuffle
                }
            } else if (mediaAction === "loop") {
                if (player.loopSupported !== false) {
                    if (player.loopState === 0 || player.loopState === MprisLoopState.None) {
                        player.loopState = (typeof MprisLoopState !== "undefined" ? MprisLoopState.Playlist : 1)
                    } else if (player.loopState === 1 || player.loopState === MprisLoopState.Playlist) {
                        player.loopState = (typeof MprisLoopState !== "undefined" ? MprisLoopState.Track : 2)
                    } else {
                        player.loopState = (typeof MprisLoopState !== "undefined" ? MprisLoopState.None : 0)
                    }
                }
            }
        } else if (root.isInteractivePreview) {
            if (mediaAction === "play_pause") {
                LockEnv.setSimOverride("isPlaying", !LockEnv.isAudioPlaying)
            } else if (mediaAction === "shuffle") {
                LockEnv.setSimOverride("isShuffle", LockEnv.isShuffle === 1 ? 0 : 1)
            } else if (mediaAction === "loop") {
                LockEnv.setSimOverride("isLoop", (LockEnv.isLoop + 1) % 3)
            }
        }
    }

    onTapped: root.triggerAction()

    // Visual Container
    Item {
        id: visualContainer
        x: root.isAnyTransformAnimating ? (root.objPosX - root.contentWidth / 2) : Math.round(root.objPosX - root.contentWidth / 2)
        y: root.isAnyTransformAnimating ? (root.objPosY - root.contentHeight / 2) : Math.round(root.objPosY - root.contentHeight / 2)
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

        Item {
            id: buttonBody
            anchors.fill: parent

            scale: (root.hoverPressEffects && root.isWidgetPressed && root.isRuntimeInteractive) ? 0.90 : ((root.hoverPressEffects && root.isWidgetHovered && root.isRuntimeInteractive) ? 1.08 : 1.0)
            Behavior on scale {
                enabled: LockEnv.animationsAllowed
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }

            Loader {
                id: mediaShadowLoader
                anchors.fill: buttonIcon
                active: root.objShadowEnabled && root.visible && !LockEnv.gamemodeActive
                sourceComponent: SvgIconShadow {
                    source: Theme.iconsPath + root.currentIconName
                    graphicWidth: root.visualGraphicWidth
                    graphicHeight: root.visualGraphicHeight
                    shadowColor: root.objShadowColor
                    shadowAlpha: root.objShadowAlpha
                    shadowOffsetX: root.objShadowOffsetX
                    shadowOffsetY: root.objShadowOffsetY
                    shadowBlur: root.objShadowBlur
                }
            }

            Loader {
                anchors.fill: buttonIcon
                active: root.visible && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
                sourceComponent: LockLiquidGlass {
                    anchors.fill: parent
                    shapeMode: 1.0
                    maskSource: buttonIcon.maskItem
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
                id: buttonIcon
                anchors.centerIn: parent
                width: root.visualGraphicWidth
                height: root.visualGraphicHeight
                source: Theme.iconsPath + root.currentIconName
                colorizationColor: root.effectiveColor
                gradientData: root.hasGradient ? root.effectiveGradient : null
                colorizeEnabled: true
                glassMaskOnly: root.objLiquidGlassEnabled
            }

            MouseArea {
                id: btnMouse
                anchors.centerIn: parent
                width: Math.max(parent.width, root.touchWidth)
                height: Math.max(parent.height, root.touchHeight)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                enabled: root.isRuntimeInteractive && !root.hasActions && root.hitboxEffectiveEnabled && root.effectiveOpacity > 0.01 && root.objOpacity > 0.01

                onClicked: root.triggerAction()
            }
        }
    }
}
