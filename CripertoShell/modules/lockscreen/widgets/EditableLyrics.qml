import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import ".."
import "."

WidgetWrapper {
    id: root

    property var lyricsData: null
    objectData: lyricsData

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 320) : 320
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 42) : 42
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real minScale: Math.min(effScaleX, effScaleY)

    contentWidth: Math.max(40, Math.round(baseW * effScaleX))
    contentHeight: Math.max(18, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    readonly property string rawLyric: {
        var lyr = LockEnv.currentLyric || ""
        if (lyr !== "") return lyr
        if (LockEnv.hasMedia && LockEnv.mediaTitle) return "♪ " + LockEnv.mediaTitle
        if (root.isEditMode) return I18n.t("lockscreen.widgets.lyrics_preview", "♪ Live synced lyrics")
        return ""
    }

    readonly property color baseTextColor: {
        if (!effectiveData) return Theme.text
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "text")
    }

    readonly property string exprTextColor: root.getExpr("textColor")
    LockColorPropertyDriver {
        id: driverTextCol
        propName: "textColor"
        baseColor: root.baseTextColor
        expression: root.exprTextColor
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
        scopeId: (root.effectiveData && root.effectiveData.groupId) ? root.effectiveData.groupId : "@"
        objId: root.effectiveData ? (root.effectiveData.id || "") : ""
    }

    readonly property color finalTextColor: {
        var col = root.exprTextColor !== "" ? driverTextCol.value : root.baseTextColor
        var fa = effectiveData ? Math.max(0.0, Math.min(1.0, effectiveData.fillAlpha ?? 1.0)) : 1.0
        return Qt.rgba(col.r, col.g, col.b, col.a * fa)
    }

    readonly property bool objShadowEnabled: effectiveData ? (effectiveData.shadowEnabled ?? false) : false
    readonly property real objShadowOffsetX: (effectiveData ? (effectiveData.shadowOffsetX ?? 2.0) : 2.0) * root.minScale
    readonly property real objShadowOffsetY: (effectiveData ? (effectiveData.shadowOffsetY ?? 4.0) : 4.0) * root.minScale
    readonly property real objShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property color objShadowColor: {
        if (!effectiveData) return "#000000"
        var a = effectiveData.customShadowAlpha ?? 0.85
        if (effectiveData.isCustomShadowColor) {
            return Qt.hsva(effectiveData.customShadowHue ?? 0, effectiveData.customShadowSat ?? 0, effectiveData.customShadowVal ?? 0, a)
        }
        return ColorUtils.resolveColorWithAlpha(effectiveData.shadowColorChoice ?? "black", a)
    }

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
        opacity: (root.rawLyric === "" && !root.isEditMode) ? 0.0 : root.objOpacity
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
            active: root.visible && root.rawLyric !== "" && root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
            sourceComponent: LockLiquidGlass {
                anchors.fill: parent
                shapeMode: 0.0
                radiusTopLeft: Math.min(root.contentWidth, root.contentHeight) * 0.35
                radiusTopRight: radiusTopLeft
                radiusBottomRight: radiusTopLeft
                radiusBottomLeft: radiusTopLeft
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
                tintColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.35)
                tintGradient: null
                tintAmount: root.objLiquidTintAmount
            }
        }

        Text {
            id: lyricText
            anchors.fill: parent
            anchors.margins: 4
            text: root.rawLyric
            color: root.finalTextColor
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
            maximumLineCount: 2
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: {
                var a = effectiveData ? (effectiveData.textAlign || "center") : "center"
                if (a === "left") return Text.AlignLeft
                if (a === "right") return Text.AlignRight
                return Text.AlignHCenter
            }
            font {
                family: root.resolvedFontFamily
                pixelSize: Math.max(5, Math.round((effectiveData ? (effectiveData.baseFontSize ?? 16) : 16) * root.minScale))
                weight: effectiveData ? (effectiveData.fontWeight ?? Font.Medium) : Font.Medium
                italic: effectiveData ? Boolean(effectiveData.fontItalic) : false
                letterSpacing: effectiveData ? (effectiveData.letterSpacing ?? 0.0) : 0.0
            }

            layer.enabled: root.objShadowEnabled && root.visible && root.rawLyric !== "" && !LockEnv.gamemodeActive
            layer.smooth: true
            layer.effect: (root.objShadowEnabled && root.visible && root.rawLyric !== "" && !LockEnv.gamemodeActive) ? lyricShadowComp : null
        }
    }

    Component {
        id: lyricShadowComp
        MultiEffect {
            shadowEnabled: !LockEnv.gamemodeActive
            shadowColor: root.objShadowColor
            shadowHorizontalOffset: root.objShadowOffsetX
            shadowVerticalOffset: root.objShadowOffsetY
            shadowBlur: HyprlandConfig.blurEnabled ? root.objShadowBlur : 0.0
            blurMax: Math.min(48, HyprlandConfig.quickshellBlurMax)
        }
    }
}
