import QtQuick
import QtQuick.Effects
import CripertoShell 1.0

// QuickSettingDragGhost.qml — Representación visual flotante sin recorte del botón o slider arrastrado.
// Vive por encima de los contenedores con clip: true (capa Overlay de SidePanel / ConfigApp).
Item {
    id: ghostLayer

    required property var dragController
    required property var catalog
    property Item panelRoot: null
    property real originOffsetX: 0
    property real originOffsetY: 0
    property real hostBoundsWidth: 0
    property real hostBoundsHeight: 0
    property bool clampVisualOverhang: true

    readonly property bool active: Boolean(dragController && dragController.active)
    readonly property string dragKind: active ? dragController.dragKind : ""
    readonly property real rawLocalX: active ? (dragController.pointerX - dragController.grabOffsetX) : 0
    readonly property real rawLocalY: active ? (dragController.pointerY - dragController.grabOffsetY) : 0
    readonly property real ghostW: active ? dragController.ghostWidth : 160
    readonly property real ghostH: active ? dragController.ghostHeight : 52

    readonly property real visualLocalX: (clampVisualOverhang && hostBoundsWidth > 0)
        ? Math.max(-(ghostW * 0.45), Math.min(hostBoundsWidth - ghostW * 0.55, rawLocalX))
        : rawLocalX
    readonly property real visualLocalY: (clampVisualOverhang && hostBoundsHeight > 0)
        ? Math.max(-(ghostH * 0.35), Math.min(hostBoundsHeight - ghostH * 0.65, rawLocalY))
        : rawLocalY

    visible: active

    QuickSettingTile {
        visible: ghostLayer.active && ghostLayer.dragKind === "tile"
        x: ghostLayer.originOffsetX + ghostLayer.visualLocalX
        y: ghostLayer.originOffsetY + ghostLayer.visualLocalY
        width: ghostLayer.ghostW
        height: ghostLayer.ghostH
        scale: 1.04
        compactMode: ghostLayer.active && ghostLayer.dragController.ghostCompact
        interactive: false
        editMode: false
        hideWhenElevated: false
        animateColor: false
        tileSpec: (ghostLayer.active && ghostLayer.dragKind === "tile" && ghostLayer.catalog)
            ? ghostLayer.catalog.getTileSpec(ghostLayer.dragController.tileId)
            : null

        layer.enabled: visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
            shadowColor: "#99000000"
            shadowBlur: 0.7
            shadowVerticalOffset: 6
        }
    }

    QuickSettingSliderCard {
        visible: ghostLayer.active && (ghostLayer.dragKind === "volume" || ghostLayer.dragKind === "brightness")
        x: ghostLayer.originOffsetX + ghostLayer.visualLocalX
        y: ghostLayer.originOffsetY + ghostLayer.visualLocalY
        width: ghostLayer.ghostW
        height: ghostLayer.ghostH
        scale: 1.02
        sliderKind: ghostLayer.dragKind === "brightness" ? "brightness" : "volume"
        panelRoot: ghostLayer.panelRoot
        interactive: false
        isFloatingGhost: true

        layer.enabled: visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
            shadowColor: "#99000000"
            shadowBlur: 0.7
            shadowVerticalOffset: 6
        }
    }
}
