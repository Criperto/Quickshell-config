import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import CripertoShell 1.0
import ".."
import "."

WidgetWrapper {
    id: root

    property var avatarData: null
    objectData: avatarData

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 88) : 88
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 88) : 88
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real minScale: Math.min(effScaleX, effScaleY)
    readonly property real side: Math.max(24, Math.min(Math.round(baseW * effScaleX), Math.round(baseH * effScaleY)))

    contentWidth: side
    contentHeight: side
    unscaledContentWidth: Math.min(baseW, baseH)
    unscaledContentHeight: Math.min(baseW, baseH)

    readonly property string avatarSource: (typeof UserInfo !== "undefined" && UserInfo.avatarPath) ? String(UserInfo.avatarPath) : ""
    readonly property string avatarInitial: (typeof UserInfo !== "undefined" && UserInfo.initial) ? String(UserInfo.initial) : "U"

    readonly property color baseBgCol: {
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "accent")
    }

    readonly property string exprTextColor: root.getExpr("textColor")
    LockColorPropertyDriver {
        id: driverBgCol
        propName: "textColor"
        baseColor: root.baseBgCol
        expression: root.exprTextColor
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
        scopeId: (root.effectiveData && root.effectiveData.groupId) ? root.effectiveData.groupId : "@"
        objId: root.effectiveData ? (root.effectiveData.id || "") : ""
    }

    readonly property color resolvedBgCol: {
        var col = root.exprTextColor !== "" ? driverBgCol.value : root.baseBgCol
        var fa = effectiveData ? Math.max(0.0, Math.min(1.0, effectiveData.fillAlpha ?? 1.0)) : 1.0
        return Qt.rgba(col.r, col.g, col.b, col.a * fa)
    }

    readonly property color borderCol: {
        if (!effectiveData || effectiveData.strokeEnabled === false) return "transparent"
        if (effectiveData.isCustomStrokeColor) return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 1, 1.0)
        return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
    }
    readonly property real borderW: (effectiveData && effectiveData.strokeEnabled !== false) ? Math.max(0.5, (effectiveData.strokeWidth ?? 2.0) * root.minScale) : 0.0

    Item {
        x: Math.round(root.objPosX - root.side / 2)
        y: Math.round(root.objPosY - root.side / 2)
        width: root.side
        height: root.side
        rotation: root.objRotation
        opacity: root.objOpacity
        transformOrigin: Item.Center

        transform: PerspectiveTransform {
            originX: root.side * root.objPivotX
            originY: root.side * root.objPivotY
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        Loader {
            anchors.fill: parent
            active: root.visible && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
            sourceComponent: LockLiquidGlass {
                anchors.fill: parent
                shapeMode: 0.0
                radiusTopLeft: parent.width * 0.5
                radiusTopRight: radiusTopLeft
                radiusBottomRight: radiusTopLeft
                radiusBottomLeft: radiusTopLeft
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
                tintColor: root.resolvedBgCol
                tintGradient: null
                tintAmount: root.objLiquidTintAmount
            }
        }

        ClippingRectangle {
            anchors.fill: parent
            anchors.margins: root.borderW
            radius: width * 0.5
            color: root.objLiquidGlassEnabled ? "transparent" : root.resolvedBgCol

            Image {
                id: avatarImg
                anchors.fill: parent
                source: root.avatarSource
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                mipmap: true
                smooth: true
                readonly property int avatarTexBucket: root.side * 2 <= 128 ? 128 : (root.side * 2 <= 256 ? 256 : 512)
                sourceSize: Qt.size(avatarTexBucket, avatarTexBucket)
                visible: status === Image.Ready && root.avatarSource !== ""
            }

            Text {
                anchors.centerIn: parent
                visible: !avatarImg.visible
                text: root.avatarInitial.toUpperCase()
                color: Theme.textOn(root.resolvedBgCol)
                font {
                    family: Theme.fontFamilyDisplay || Theme.fontFamily
                    pixelSize: Math.max(12, Math.round(parent.width * 0.42))
                    bold: true
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: width * 0.5
            color: "transparent"
            border.color: root.borderCol
            border.width: root.borderW
        }
    }
}
