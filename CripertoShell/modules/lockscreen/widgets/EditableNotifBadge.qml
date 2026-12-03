import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import ".."
import "."

WidgetWrapper {
    id: root

    property var badgeData: null
    objectData: badgeData

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 72) : 72
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 34) : 34
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real minScale: Math.min(effScaleX, effScaleY)

    contentWidth: Math.max(24, Math.round(baseW * effScaleX))
    contentHeight: Math.max(18, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    readonly property int count: LockEnv.notifCount
    readonly property bool isDnd: LockEnv.isDnd
    readonly property bool hideWhenEmpty: effectiveData ? Boolean(effectiveData.hideWhenEmpty) : false
    readonly property bool collapsedOut: !root.isEditMode && root.hideWhenEmpty && root.count <= 0 && !root.isDnd

    readonly property color baseCardCol: {
        if (!effectiveData) return Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.85)
        if (effectiveData.isCustomColor) {
            return Qt.hsva(effectiveData.customHue ?? 0, effectiveData.customSat ?? 0, effectiveData.customVal ?? 1, effectiveData.fillAlpha ?? 0.88)
        }
        return ColorUtils.resolveColorWithAlpha(effectiveData.textColorChoice ?? "surface", effectiveData.fillAlpha ?? 0.88)
    }

    readonly property string exprTextColor: root.getExpr("textColor")
    LockColorPropertyDriver {
        id: driverBadgeCol
        propName: "textColor"
        baseColor: root.baseCardCol
        expression: root.exprTextColor
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
        scopeId: (root.effectiveData && root.effectiveData.groupId) ? root.effectiveData.groupId : "@"
        objId: root.effectiveData ? (root.effectiveData.id || "") : ""
    }
    readonly property color cardCol: root.exprTextColor !== "" ? driverBadgeCol.value : root.baseCardCol

    readonly property color borderCol: {
        if (!effectiveData) return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
        if (effectiveData.strokeEnabled) {
            if (effectiveData.isCustomStrokeColor) return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 0, 1.0)
            return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
        }
        return root.count > 0 ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
    }
    readonly property real borderW: (effectiveData && effectiveData.strokeEnabled) ? Math.max(0.5, (effectiveData.strokeWidth ?? 1.5) * root.minScale) : Math.max(0.5, 1.0 * root.minScale)

    readonly property color accentTint: root.isDnd ? Theme.muted : (root.count > 0 ? Theme.accent : Theme.text)

    readonly property string resolvedFontFamily: {
        if (!effectiveData) return Theme.fontFamily
        if (effectiveData.useSystemFont && effectiveData.customFontFamily) return effectiveData.customFontFamily
        var fc = effectiveData.fontChoice ?? 0
        if (fc === 0) return Theme.fontFamilyDisplay || Theme.fontFamily
        if (fc === 2) return Theme.fontFamilyRounded || Theme.fontFamily
        if (fc === 3) return "monospace"
        return Theme.fontFamily
    }

    Item {
        x: Math.round(root.objPosX - root.contentWidth / 2)
        y: Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        opacity: root.collapsedOut ? 0.0 : root.objOpacity
        transformOrigin: Item.Center

        Behavior on opacity {
            enabled: LockEnv.animationsAllowed
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        transform: PerspectiveTransform {
            originX: root.contentWidth * root.objPivotX
            originY: root.contentHeight * root.objPivotY
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        Loader {
            anchors.fill: parent
            active: root.visible && !root.collapsedOut && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
            sourceComponent: LockLiquidGlass {
                anchors.fill: parent
                shapeMode: 0.0
                radiusTopLeft: Math.min(root.contentWidth, root.contentHeight) * 0.5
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
                tintColor: root.cardCol
                tintGradient: null
                tintAmount: root.objLiquidTintAmount
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Math.min(width, height) * 0.5
            color: root.objLiquidGlassEnabled ? "transparent" : root.cardCol
            border.color: root.borderCol
            border.width: root.borderW

            RowLayout {
                anchors.centerIn: parent
                spacing: Math.max(4, Math.round(6 * root.minScale))

                CrispSvgIcon {
                    readonly property int iconPx: Math.max(6, Math.round(Math.min(root.contentHeight * 0.52, 16 * root.minScale)))
                    Layout.preferredWidth: iconPx
                    Layout.preferredHeight: iconPx
                    width: iconPx
                    height: iconPx
                    source: Theme.iconsPath + (root.isDnd ? "notifications-off.svg" : (root.count > 0 ? "notifications-unread.svg" : "notifications.svg"))
                    colorizationColor: root.accentTint
                    colorizeEnabled: true
                }

                Text {
                    text: root.isDnd ? "DND" : String(root.count)
                    color: root.count > 0 ? Theme.text : Theme.muted
                    font {
                        family: root.resolvedFontFamily
                        pixelSize: Math.max(5, Math.round((effectiveData ? (effectiveData.baseFontSize ?? 12) : 12) * root.minScale))
                        weight: effectiveData ? (effectiveData.fontWeight ?? Font.Bold) : Font.Bold
                        italic: effectiveData ? Boolean(effectiveData.fontItalic) : false
                    }
                }
            }
        }
    }
}
