import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import ".."
import "."

WidgetWrapper {
    id: root

    property var statusData: null
    objectData: statusData

    readonly property string statusKind: effectiveData ? (effectiveData.statusKind ?? "wifi") : "wifi"
    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 136) : 136
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 32) : 32
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real minScale: Math.min(effScaleX, effScaleY)

    contentWidth: Math.max(32, Math.round(baseW * effScaleX))
    contentHeight: Math.max(18, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    readonly property var statusInfo: {
        if (statusKind === "wifi") {
            var hasWifiSim = LockEnv.hasSimOverride("isWifiConnected") || LockEnv.hasSimOverride("wifiSignal") || LockEnv.hasSimOverride("wifiSsid")
            if (!hasWifiSim && (typeof WifiState !== "undefined") && !!WifiState.ethernetConnected) {
                return { icon: "ethernet.svg", label: "ETH", active: true }
            }
            if (LockEnv.isWifiConnected) {
                var lvl = Number(LockEnv.wifiSignal) || 0
                var ic = lvl >= 66 ? "wifi-3.svg" : (lvl >= 33 ? "wifi-2.svg" : "wifi-1.svg")
                var ssid = LockEnv.wifiSsid ? String(LockEnv.wifiSsid) : "Wi-Fi"
                return { icon: ic, label: ssid, active: true }
            }
            return { icon: "wifi-off.svg", label: I18n.t("lockscreen.widgets.status_offline", "Offline"), active: false }
        }
        if (statusKind === "kbd" || statusKind === "keyboard") {
            var kl = LockEnv.keyboardLayoutShort || ""
            return { icon: "keyboard.svg", label: kl !== "" ? kl : "KB", active: kl !== "" }
        }
        if (statusKind === "bluetooth") {
            var btConn = (typeof BluetoothState !== "undefined") && !!BluetoothState.hasConnectedDevice
            if (btConn) {
                var devName = BluetoothState.firstConnectedDeviceName ? String(BluetoothState.firstConnectedDeviceName) : I18n.t("lockscreen.widgets.status_bt_on", "BT On")
                return { icon: "bluetooth-connected.svg", label: devName, active: true }
            }
            var btOn = (typeof BluetoothState !== "undefined") && !!BluetoothState.enabled
            return { icon: btOn ? "bluetooth.svg" : "bluetooth-off.svg", label: btOn ? I18n.t("lockscreen.widgets.status_bt_on", "BT On") : I18n.t("lockscreen.widgets.status_bt_off", "BT Off"), active: btOn }
        }
        if (statusKind === "battery") {
            var pct = Math.round(Number(LockEnv.batteryPercentage) || 0)
            var chg = !!LockEnv.isCharging
            var bic = chg ? "bolt.svg" : (pct >= 90 ? "battery-full.svg" : ("battery-" + Math.max(0, Math.min(6, Math.round(pct / 16.6))) + ".svg"))
            return { icon: bic, label: pct + "%", active: chg || pct > 20 }
        }
        if (statusKind === "recording") {
            var rec = !!LockEnv.isRecording
            var recTxt = (rec && typeof RecordingState !== "undefined" && RecordingState.elapsedFormatted) ? String(RecordingState.elapsedFormatted) : (rec ? I18n.t("lockscreen.widgets.status_rec_short", "REC") : I18n.t("lockscreen.widgets.status_recording", "Recording"))
            return { icon: "screen-record.svg", label: recTxt, active: rec }
        }
        if (statusKind === "mic") {
            var mic = !!LockEnv.isMicActive
            return { icon: mic ? "microphone.svg" : "microphone-off.svg", label: mic ? I18n.t("lockscreen.widgets.status_mic_on", "MIC ON") : I18n.t("lockscreen.widgets.status_mic_off", "MIC"), active: mic }
        }
        var dnd = !!LockEnv.isDnd
        return { icon: dnd ? "notifications-off.svg" : "notifications.svg", label: dnd ? I18n.t("lockscreen.widgets.status_dnd", "DND") : I18n.t("lockscreen.widgets.status_notifs", "Notifs"), active: dnd }
    }

    readonly property color baseCardCol: {
        if (!effectiveData) return Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.85)
        if (effectiveData.isCustomColor) {
            return Qt.hsva(effectiveData.customHue ?? 0, effectiveData.customSat ?? 0, effectiveData.customVal ?? 1, effectiveData.fillAlpha ?? 0.88)
        }
        return ColorUtils.resolveColorWithAlpha(effectiveData.textColorChoice ?? "surface", effectiveData.fillAlpha ?? 0.88)
    }

    readonly property string exprTextColor: root.getExpr("textColor")
    LockColorPropertyDriver {
        id: driverPillCol
        propName: "textColor"
        baseColor: root.baseCardCol
        expression: root.exprTextColor
        isHovered: root.isWidgetHovered
        isPressed: root.isWidgetPressed
        scopeId: (root.effectiveData && root.effectiveData.groupId) ? root.effectiveData.groupId : "@"
        objId: root.effectiveData ? (root.effectiveData.id || "") : ""
    }
    readonly property color cardCol: root.exprTextColor !== "" ? driverPillCol.value : root.baseCardCol

    readonly property color borderCol: {
        if (!effectiveData) return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
        if (effectiveData.strokeEnabled) {
            if (effectiveData.isCustomStrokeColor) return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 0, 1.0)
            return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
        }
        return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
    }
    readonly property real borderW: (effectiveData && effectiveData.strokeEnabled) ? (effectiveData.strokeWidth ?? 1.5) : 1.0

    readonly property color indicatorTint: (root.statusKind === "recording" && root.statusInfo.active) ? (Theme.danger ?? "#ef4444") : (root.statusInfo.active ? Theme.accent : Theme.muted)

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
                radiusTopLeft: Math.min(root.contentWidth, root.contentHeight) * 0.5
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
                anchors.fill: parent
                anchors.leftMargin: Math.max(6, Math.round(10 * root.effScaleX))
                anchors.rightMargin: Math.max(6, Math.round(10 * root.effScaleX))
                spacing: Math.max(4, Math.round(6 * root.effScaleX))

                CrispSvgIcon {
                    readonly property int iconPx: Math.max(8, Math.round(Math.min(root.contentHeight * 0.50, 15 * root.minScale)))
                    Layout.preferredWidth: iconPx
                    Layout.preferredHeight: iconPx
                    width: iconPx
                    height: iconPx
                    source: Theme.iconsPath + root.statusInfo.icon
                    colorizationColor: root.indicatorTint
                    colorizeEnabled: true
                }

                Text {
                    Layout.fillWidth: true
                    text: root.statusInfo.label
                    elide: Text.ElideRight
                    color: root.statusInfo.active ? Theme.text : Theme.muted
                    horizontalAlignment: {
                        var a = effectiveData ? (effectiveData.textAlign || "left") : "left"
                        if (a === "center") return Text.AlignHCenter
                        if (a === "right") return Text.AlignRight
                        return Text.AlignLeft
                    }
                    font {
                        family: root.resolvedFontFamily
                        pixelSize: Math.max(5, Math.round((effectiveData ? (effectiveData.baseFontSize ?? 12) : 12) * root.minScale))
                        weight: effectiveData ? (effectiveData.fontWeight ?? Font.Medium) : Font.Medium
                        italic: effectiveData ? Boolean(effectiveData.fontItalic) : false
                    }
                }
            }
        }
    }
}
