import QtQuick
import QtQuick.Effects
import quickshell 1.0
import ".."

WidgetWrapper {
    id: root

    property var submitData: null
    property var context: null
    property real monitorScaleFactor: 1.0

    signal submitClicked()

    function triggerSubmit() {
        if (root.context && !root.context.unlockInProgress) {
            root.context.tryUnlock()
        }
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

    readonly property string iconName: (effectiveData && effectiveData.iconName) ? effectiveData.iconName : "send.svg"

    readonly property color effectiveColor: {
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "accent")
    }

    readonly property real effectiveOpacity: effectiveData ? (effectiveData.elementOpacity ?? 1.0) : 1.0

    // ── Sombras ──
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

    // ── Visual Container ──
    Item {
        id: visualContainer
        x: Math.round(root.objPosX - root.contentWidth / 2)
        y: Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        transformOrigin: Item.Center
        opacity: root.effectiveOpacity

        transform: PerspectiveTransform {
            originX: root.contentWidth / 2
            originY: root.contentHeight / 2
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        layer.enabled: root.hasPerspective || root.objShadowEnabled
        layer.smooth: true
        layer.effect: MultiEffect {
            shadowEnabled: root.objShadowEnabled
            shadowHorizontalOffset: root.objShadowOffsetX
            shadowVerticalOffset: root.objShadowOffsetY
            shadowBlur: root.objShadowBlur
            shadowColor: Qt.hsva(root.objShadowColor.hsvHue, root.objShadowColor.hsvSaturation, root.objShadowColor.hsvValue, root.objShadowAlpha)
        }

        Image {
            id: iconImage
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            source: Theme.iconsPath + root.iconName
            sourceSize: Qt.size(width, height)
            fillMode: Image.PreserveAspectFit
            smooth: true

            scale: btnArea.pressed ? 0.90 : (btnArea.containsMouse ? 1.08 : 1.0)
            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: root.effectiveColor
                brightness: btnArea.containsMouse ? 0.15 : 0.0
            }
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            enabled: !root.isEditMode
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.submitClicked()
                root.triggerSubmit()
            }
        }
    }
}
