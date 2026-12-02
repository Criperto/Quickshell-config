import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var batteryData: null
    objectData: batteryData

    // Dimensiones efectivas
    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 190) : 190
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 64) : 64
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(20, Math.round(baseW * effScaleX))
    contentHeight: Math.max(20, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    // Datos de Batería (unificados en LockEnv con soporte de simulación en Editor/Test)
    readonly property bool hasRealBattery: BatteryState.hasBattery
    readonly property real batteryPct: LockEnv.batteryPercentage
    readonly property int batteryState: LockEnv.isCharging ? 1 : (hasRealBattery ? BatteryState.state : (root.isEditMode ? 1 : 4))
    readonly property bool isCharging: LockEnv.isCharging
    readonly property bool isFull: !isCharging && batteryState === 4

    // Colores semánticos reactivos
    readonly property color statusColor: {
        if (isCharging) return Theme.accent
        if (batteryPct <= 20) return Theme.danger ?? "#ef4444"
        if (batteryPct <= 40) return Theme.warning ?? "#f5a97f"
        return Theme.success ?? "#22c55e"
    }

    readonly property color cardBgColor: {
        if (!effectiveData) return Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.82)
        if (effectiveData.isCustomColor) return Qt.hsva(effectiveData.customHue ?? 0, effectiveData.customSat ?? 0, effectiveData.customVal ?? 1, effectiveData.fillAlpha ?? 0.85)
        return ColorUtils.resolveColorWithAlpha(effectiveData.textColorChoice ?? "surface", effectiveData.fillAlpha ?? 0.85)
    }

    readonly property color borderCol: {
        if (!effectiveData) return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        if (effectiveData.strokeEnabled) {
            if (effectiveData.isCustomStrokeColor) return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 0, 1.0)
            return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
        }
        return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
    }

    readonly property real borderW: (effectiveData && effectiveData.strokeEnabled) ? (effectiveData.strokeWidth ?? 1.5) : 1.0
    readonly property var effectiveFillGradient: effectiveData ? (effectiveData.gradient || null) : null
    readonly property bool hasFillGradient: Boolean(!root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled)
    readonly property var effectiveStrokeGradient: effectiveData ? (effectiveData.strokeGradient || null) : null
    readonly property bool hasStrokeGradient: Boolean(effectiveData && effectiveData.strokeEnabled && root.effectiveStrokeGradient && root.effectiveStrokeGradient.enabled)
    readonly property var effectiveGlassTintGradient: (root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled) ? root.effectiveFillGradient : null

    // Tarjeta Visual de Batería
    Item {
        x: Math.round(root.objPosX - root.contentWidth / 2)
        y: Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        opacity: root.objOpacity
        transformOrigin: Item.Center

        transform: PerspectiveTransform {
            originX: root.contentWidth * root.objPivotX
            originY: root.contentHeight * root.objPivotY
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
                radiusTopLeft: Math.min(root.contentWidth, root.contentHeight) * 0.28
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
                tintColor: root.cardBgColor
                tintGradient: root.effectiveGlassTintGradient
                tintAmount: root.objLiquidTintAmount
            }
        }

        Rectangle {
            id: batteryCard
            anchors.fill: parent
            radius: Math.min(width, height) * 0.28
            color: (root.objLiquidGlassEnabled || root.hasFillGradient) ? "transparent" : root.cardBgColor
            border.color: root.hasStrokeGradient ? "transparent" : root.borderCol
            border.width: root.hasStrokeGradient ? 0 : root.borderW

            Rectangle {
                anchors.fill: parent
                radius: batteryCard.radius
                visible: root.hasFillGradient
                color: "#ffffff"
                layer.enabled: root.hasFillGradient && root.visible
                layer.smooth: true
                layer.effect: (root.hasFillGradient && root.visible) ? fillGradEffectComp : null
            }

            Rectangle {
                anchors.fill: parent
                radius: batteryCard.radius
                visible: root.hasStrokeGradient
                color: "transparent"
                border.color: "#ffffff"
                border.width: root.borderW
                layer.enabled: root.hasStrokeGradient && root.visible
                layer.smooth: true
                layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Math.round(14 * root.effScaleX)
                anchors.rightMargin: Math.round(14 * root.effScaleX)
                spacing: Math.round(10 * root.effScaleX)

                // Ícono de Píldora de Batería
                Item {
                    Layout.preferredWidth: Math.round(36 * root.effScaleX)
                    Layout.preferredHeight: Math.round(20 * root.effScaleY)
                    Layout.alignment: Qt.AlignVCenter

                    Rectangle {
                        id: batteryPill
                        anchors.fill: parent
                        anchors.rightMargin: Math.round(3 * root.effScaleX)
                        radius: 5
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                        border.color: root.statusColor
                        border.width: 1.5

                        // Nivel de carga interior
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.margins: 2.5
                            radius: 3
                            width: Math.max(0, (parent.width - 5) * (Math.min(100, Math.max(5, root.batteryPct)) / 100.0))
                            color: root.statusColor

                            Behavior on width {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
                            }
                        }
                    }

                    // Terminal derecho de la pila (+ polo)
                    Rectangle {
                        width: Math.max(2, Math.round(3 * root.effScaleX))
                        height: Math.max(4, Math.round(8 * root.effScaleY))
                        radius: 1
                        anchors.left: batteryPill.right
                        anchors.verticalCenter: batteryPill.verticalCenter
                        color: root.statusColor
                    }
                }

                // Texto Porcentual y Estado
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 1

                    RowLayout {
                        spacing: 4
                        Text {
                            text: Math.round(root.batteryPct) + "%"
                            color: Theme.text
                            font {
                                family: Theme.fontFamily
                                pixelSize: Math.max(5, Math.round(16 * root.effScaleY))
                                bold: true
                            }
                        }

                        // Ícono de rayo cargando
                        Text {
                            visible: root.isCharging
                            text: "⚡"
                            color: Theme.accent
                            font {
                                family: Theme.fontFamily
                                pixelSize: Math.max(5, Math.round(13 * root.effScaleY))
                            }
                        }
                    }

                    Text {
                        text: {
                            var _lang = I18n.currentLanguage
                            if (root.isCharging) return I18n.t("applets.battery.charging")
                            if (root.isFull) return I18n.t("applets.battery.full")
                            return I18n.t("common.devices.battery", "Battery")
                        }
                        color: Theme.muted
                        font {
                            family: Theme.fontFamily
                            pixelSize: Math.max(4, Math.round(10 * root.effScaleY))
                        }
                    }
                }
            }
        }
    }

    Component {
        id: fillGradEffectComp
        LockGradientEffect {
            gradientData: root.effectiveFillGradient
        }
    }

    Component {
        id: strokeGradEffectComp
        LockGradientEffect {
            gradientData: root.effectiveStrokeGradient
        }
    }
}
