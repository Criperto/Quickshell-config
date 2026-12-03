import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import CripertoShell 1.0
import ".."
import "."

WidgetWrapper {
    id: root

    property var iconData: null
    property var notifContext: null
    objectData: iconData

    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 42) : 42
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 42) : 42
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(12, Math.round(baseW * effScaleX))
    contentHeight: Math.max(12, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    readonly property string notifImageRole: effectiveData ? (effectiveData.notifImageRole ?? "appIcon") : "appIcon"
    readonly property bool hideWhenEmpty: {
        if (!effectiveData || effectiveData.hideWhenEmpty === undefined) {
            return notifImageRole === "image"
        }
        return Boolean(effectiveData.hideWhenEmpty)
    }

    readonly property var _effectiveNotif: notifContext
        ? notifContext
        : ((LockEnv.lockNotifications && LockEnv.lockNotifications.length > 0) ? LockEnv.lockNotifications[0] : null)

    readonly property string rawSourceUrl: {
        var ctx = root._effectiveNotif
        if (ctx) {
            if (notifImageRole === "image") {
                var img = String(ctx.imgSrc || "")
                if (img === "") return ""
                if (img.startsWith("image://qsimage/") && typeof NotificationStore !== "undefined" && NotificationStore.isSecondaryProcess) {
                    return ""
                }
                return img.startsWith("/") ? ("file://" + img) : img
            }
            var appIc = String(ctx.appIcon || "")
            if (appIc !== "" && typeof NotificationStore !== "undefined" && NotificationStore.resolveIconUrl) {
                return String(NotificationStore.resolveIconUrl(appIc) || "")
            }
            return ""
        }
        return ""
    }

    readonly property bool hasResolvedImage: rawSourceUrl !== "" && notifImgItem.status !== Image.Error
    readonly property bool hiddenEmpty: !root.isEditMode && root.hideWhenEmpty && !root.hasResolvedImage

    readonly property real cornerRad: {
        if (!effectiveData) return 10
        var r = effectiveData.radiusUniform ?? 10
        var ms = Math.min(effScaleX, effScaleY)
        return Math.min(Math.min(contentWidth, contentHeight) * 0.5, Math.max(0, r * ms))
    }

    readonly property color bgCol: {
        if (!effectiveData) return Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.5)
        if (effectiveData.isCustomColor) {
            return ColorUtils.withAlpha(ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal), effectiveData.fillAlpha ?? 0.55)
        }
        return ColorUtils.resolveColorWithAlpha(effectiveData.textColorChoice ?? "surface", effectiveData.fillAlpha ?? 0.55)
    }

    readonly property color borderCol: {
        if (!effectiveData || !effectiveData.strokeEnabled) return "transparent"
        if (effectiveData.isCustomStrokeColor) return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 1, 1.0)
        return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
    }
    readonly property real borderW: (effectiveData && effectiveData.strokeEnabled) ? Math.max(0.5, (effectiveData.strokeWidth ?? 1.5) * Math.min(effScaleX, effScaleY)) : 0.0

    Item {
        x: Math.round(root.objPosX - root.contentWidth / 2)
        y: Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        opacity: root.hiddenEmpty ? 0.0 : root.objOpacity
        visible: root.visible && !root.hiddenEmpty && (root.isEditMode || root.objOpacity > 0.001)
        transformOrigin: Item.Center

        transform: PerspectiveTransform {
            originX: root.contentWidth * root.objPivotX
            originY: root.contentHeight * root.objPivotY
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        ClippingRectangle {
            anchors.fill: parent
            radius: root.cornerRad
            color: root.hasResolvedImage && root.notifImageRole === "image" ? "transparent" : root.bgCol

            Image {
                id: notifImgItem
                anchors.fill: parent
                anchors.margins: root.notifImageRole === "image" ? 0 : Math.max(2, Math.round(root.contentHeight * 0.16))
                visible: root.hasResolvedImage
                source: root.rawSourceUrl
                sourceSize: Qt.size(128, 128)
                fillMode: root.notifImageRole === "image" ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                asynchronous: true
                cache: false
                smooth: true
            }

            // Placeholder en modo diseño o fallback sin icono de app
            CrispSvgIcon {
                readonly property real pad: Math.max(2, Math.round(Math.min(root.contentWidth, root.contentHeight) * 0.24))
                anchors.centerIn: parent
                width: Math.max(6, root.contentWidth - pad * 2)
                height: Math.max(6, root.contentHeight - pad * 2)
                visible: !root.hasResolvedImage && (root.isEditMode || root.notifImageRole === "appIcon")
                source: Theme.iconsPath + (root.notifImageRole === "image" ? "image.svg" : "notifications.svg")
                colorizationColor: Theme.accent
                colorizeEnabled: true
            }

            Rectangle {
                anchors.fill: parent
                radius: root.cornerRad
                color: "transparent"
                border.color: root.borderCol
                border.width: root.borderW
            }
        }
    }
}
