import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    property Item targetPill: parent
    property Item sourceLayer: null
    property real pillRadius: 16
    property bool isResizing: false

    anchors.fill: parent

    // 1. Capa de Blur recortada a las esquinas redondeadas
    ClippingRectangle {
        id: blurBackdrop
        anchors.fill: parent
        radius: root.pillRadius
        clip: true
        color: "transparent"
        visible: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: root.sourceLayer
            sourceRect: {
                if (!root.sourceLayer || root.sourceLayer.width <= 0 || root.sourceLayer.height <= 0
                        || !root.targetPill || root.targetPill.width <= 0 || root.targetPill.height <= 0) {
                    return Qt.rect(0, 0, 1, 1)
                }
                const p = root.targetPill.mapToItem(root.sourceLayer, 0, 0)
                const sx = Math.max(0, Math.round(p.x))
                const sy = Math.max(0, Math.round(p.y))
                const sw = Math.max(1, Math.min(Math.round(root.sourceLayer.width - sx), Math.round(root.targetPill.width)))
                const sh = Math.max(1, Math.min(Math.round(root.sourceLayer.height - sy), Math.round(root.targetPill.height)))
                return Qt.rect(sx, sy, sw, sh)
            }
            live: !root.isResizing && Theme.animationsEnabled && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            hideSource: false
            layer.enabled: blurBackdrop.visible
            layer.smooth: true
            layer.effect: MultiEffect {
                blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                blur: 1.0
                blurMax: HyprlandConfig.quickshellBlurMax
                saturation: 0.2
            }
        }
    }

    // 2. Fondo de color, bordes y sombras
    Rectangle {
        anchors.fill: parent
        radius: root.pillRadius
        color: Theme.elevatedSurface(
            Theme.surface, 0.05, -0.04,
            (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled) ? 1.0 : 0.72)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        layer.enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
            shadowColor: "#80000000"
            shadowBlur: 0.6
            shadowVerticalOffset: 8
        }
    }
}
