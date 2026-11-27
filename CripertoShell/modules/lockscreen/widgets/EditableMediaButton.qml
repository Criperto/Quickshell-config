// EditableMediaButton.qml — Botón Modular de Control MPRIS para el Lockscreen.
//
// Soporta 5 acciones multimedia: "prev", "play_pause", "next", "shuffle" y "loop".
// Presenta iconos dinámicos (play/pause, repeat/repeat-one), estado activo resaltado
// para shuffle/loop, feedback táctil/hover y compatibilidad con transformaciones 3D.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var buttonData: null
    property alias mediaButtonData: root.buttonData
    objectData: buttonData

    property real monitorScaleFactor: 1.0
    property bool isEditMode: false

    // Override para pruebas unitarias
    property var playerOverride: undefined
    readonly property var player: playerOverride !== undefined ? playerOverride : LockEnv.player
    readonly property bool hasPlayer: Boolean(player) || (LockEnv.hasMedia)
    readonly property bool isPlaying: hasPlayer && (player ? (player.playbackState === 1 || player.playbackState === MprisPlaybackState.Playing) : LockEnv.isAudioPlaying)
    readonly property bool hideWhenNoMedia: effectiveData ? (effectiveData.hideWhenNoMedia ?? false) : false

    signal actionTriggered(string action)

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 44) : 44
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 44) : 44
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(16, Math.round(baseW * effScaleX))
    contentHeight: Math.max(16, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH
    visualGraphicWidth: Math.max(12, Math.round(Math.min(contentWidth, contentHeight) * 0.55))
    visualGraphicHeight: Math.max(12, Math.round(Math.min(contentWidth, contentHeight) * 0.55))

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
            var isTrack = hasPlayer && (player.loopState === 2 || player.loopState === MprisLoopState.Track)
            return isTrack ? "repeat-one.svg" : "repeat.svg"
        }
        if (mediaAction === "shuffle") return "shuffle.svg"
        if (mediaAction === "prev") return "skip-back.svg"
        if (mediaAction === "next") return "skip-forward.svg"
        return (effectiveData && effectiveData.iconName) ? effectiveData.iconName : "play.svg"
    }

    readonly property bool isActive: {
        if (!hasPlayer) return false
        if (mediaAction === "shuffle") return player ? player.shuffle === true : (LockEnv.isShuffle === 1)
        if (mediaAction === "loop") return player ? (player.loopState !== 0 && player.loopState !== MprisLoopState.None) : (LockEnv.isLoop > 0)
        return false
    }

    readonly property bool hoverPressEffects: effectiveData ? (effectiveData.hoverPressEffects ?? true) : true
    isInteractivelyHovered: !root.isEditMode && !root.hasActions && btnMouse.containsMouse
    isInteractivelyPressed: !root.isEditMode && !root.hasActions && btnMouse.pressed

    readonly property color effectiveColor: {
        if (isActive) return Theme.accent
        if (!effectiveData) return Theme.text
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "text")
    }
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
    readonly property real objShadowOffsetX: effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0
    readonly property real objShadowOffsetY: effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0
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
    onDriverTapRequested: root.triggerAction()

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

        layer.enabled: root.objShadowEnabled && root.visible
        layer.effect: MultiEffect {
            shadowEnabled: root.objShadowEnabled
            shadowColor: Qt.hsva(root.objShadowColor.hsvHue, root.objShadowColor.hsvSaturation, root.objShadowColor.hsvValue, root.objShadowAlpha)
            shadowBlur: root.objShadowBlur
            shadowHorizontalOffset: root.objShadowOffsetX
            shadowVerticalOffset: root.objShadowOffsetY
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
                anchors.fill: parent
                active: root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
                sourceComponent: LockLiquidGlass {
                    anchors.fill: parent
                    shapeMode: 1.0
                    maskSource: buttonIcon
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
                id: buttonIcon
                anchors.centerIn: parent
                visible: !root.objLiquidGlassEnabled
                width: root.visualGraphicWidth
                height: root.visualGraphicHeight
                source: Theme.iconsPath + root.currentIconName
                sourceSize: Qt.size(Math.max(64, root.visualGraphicWidth * 2), Math.max(64, root.visualGraphicHeight * 2))
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true

                layer.enabled: root.visible
                layer.smooth: true
                layer.mipmap: true
                layer.effect: root.hasGradient ? mediaGradEffectComp : mediaSolidEffectComp

                Component {
                    id: mediaSolidEffectComp
                    MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.effectiveColor
                    }
                }
                Component {
                    id: mediaGradEffectComp
                    LockGradientEffect {
                        gradientData: root.effectiveGradient
                    }
                }
            }

            MouseArea {
                id: btnMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                enabled: root.isRuntimeInteractive && !root.hasActions && root.hitboxEffectiveEnabled && root.effectiveOpacity > 0.01

                onClicked: root.triggerAction()
            }
        }
    }
}
