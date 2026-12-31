// SvgIconShadow.qml — Sombra proyectada aislada para widgets basados en CrispSvgIcon.
// El Item raíz acepta el tamaño que imponga un Loader padre (anchors.fill); el FBO con
// padding real vive en `shadowSurface` para evitar que QQuickLoader sobrescriba width/height
// y recorte el MultiEffect (autoPaddingEnabled: false) en un rectángulo duro.
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import CripertoShell 1.0

Item {
    id: root

    property string source: ""
    property real graphicWidth: 24
    property real graphicHeight: 24
    property real iconScale: 1.0
    property bool animateScale: false
    property int iconScaleDuration: 150
    property color shadowColor: "#000000"
    property real shadowAlpha: 0.85
    property real shadowOffsetX: 0.0
    property real shadowOffsetY: 0.0
    property real shadowBlur: 0.5

    readonly property real _clampedBlur: Math.max(0.0, Math.min(1.0, shadowBlur))
    readonly property real _effectiveBlurMax: Math.min(32, HyprlandConfig.quickshellBlurMax)
    readonly property real _pad: _clampedBlur > 0.0 ? Math.max(8, Math.ceil(_clampedBlur * _effectiveBlurMax) + 6) : 0
    readonly property bool _blurActive: _clampedBlur > 0.0 && root.shadowAlpha > 0.001 && HyprlandConfig.blurEnabled && visible && source !== "" && !GamemodeService.gamemodeActive && (Window.window ? Window.window.visible : true)

    Item {
        id: shadowSurface
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.shadowOffsetX
        anchors.verticalCenterOffset: root.shadowOffsetY
        width: Math.max(1, root.graphicWidth) + root._pad * 2
        height: Math.max(1, root.graphicHeight) + root._pad * 2
        opacity: root.shadowAlpha

        layer.enabled: root._blurActive
        layer.smooth: true
        layer.effect: root._blurActive ? blurEffectComp : null

        CrispSvgIcon {
            anchors.centerIn: parent
            width: Math.max(1, root.graphicWidth)
            height: Math.max(1, root.graphicHeight)
            source: root.source
            colorizationColor: Qt.rgba(root.shadowColor.r, root.shadowColor.g, root.shadowColor.b, 1.0)
            colorizeEnabled: true
            minBufferSize: 64
            iconScale: root.iconScale
            animateScale: root.animateScale
            iconScaleDuration: root.iconScaleDuration
        }
    }

    Component {
        id: blurEffectComp
        MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: root._clampedBlur
            blurMax: root._effectiveBlurMax
        }
    }
}
