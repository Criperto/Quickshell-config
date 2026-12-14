// SvgIconShadow.qml — Sombra proyectada aislada para widgets basados en CrispSvgIcon.
// Evita el bug de Qt Quick MultiEffect (layer.effect + autoPaddingEnabled) que encoge
// o desalinea iconos SVG cuando el contenedor cambia de tamaño durante carga o hover.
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
    readonly property real _pad: _clampedBlur > 0.0 ? Math.max(8, Math.ceil(_clampedBlur * 32.0) + 4) : 0
    readonly property bool _blurActive: _clampedBlur > 0.0 && visible && source !== "" && !GamemodeService.gamemodeActive && (Window.window ? Window.window.visible : true)

    anchors.centerIn: parent
    anchors.horizontalCenterOffset: root.shadowOffsetX
    anchors.verticalCenterOffset: root.shadowOffsetY
    width: Math.max(1, root.graphicWidth) + root._pad * 2
    height: Math.max(1, root.graphicHeight) + root._pad * 2
    opacity: root.shadowAlpha

    layer.enabled: root._blurActive
    layer.smooth: true
    layer.effect: root._blurActive ? blurEffectComp : null

    Component {
        id: blurEffectComp
        MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: root._clampedBlur
            blurMax: Math.min(32, HyprlandConfig.quickshellBlurMax)
        }
    }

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
