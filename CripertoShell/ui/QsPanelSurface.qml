import QtQuick
import QtQuick.Effects
import CripertoShell 1.0

// QsPanelSurface.qml — Standardized floating panel/card background surface.
Rectangle {
    id: root

    property bool shadowEnabled: true
    property real shadowBlur: 0.75
    property real shadowVerticalOffset: 10
    property color shadowColor: "#90000000"
    property bool useCardSurface: false
    property int radiusOverride: -1

    readonly property color _activeSurface: useCardSurface ? Theme.surfaceCard : Theme.surfaceRaised

    radius: radiusOverride >= 0
        ? radiusOverride
        : (HyprlandConfig.rounding >= 0 ? HyprlandConfig.rounding : Theme.radiusLg)
    color: GamemodeService.gamemodeActive
        ? Qt.rgba(_activeSurface.r, _activeSurface.g, _activeSurface.b, 1.0)
        : _activeSurface
    border.width: 1
    border.color: Theme.borderDefault

    layer.enabled: root.visible
        && (Window.window ? Window.window.visible : true)
        && root.shadowEnabled
        && !GamemodeService.gamemodeActive

    layer.effect: MultiEffect {
        shadowEnabled: root.shadowEnabled && !GamemodeService.gamemodeActive
        shadowColor: root.shadowColor
        shadowBlur: root.shadowBlur
        shadowVerticalOffset: root.shadowVerticalOffset
        shadowHorizontalOffset: 0
    }
}
