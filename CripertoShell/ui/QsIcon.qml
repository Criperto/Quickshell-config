import QtQuick
import QtQuick.Effects
import CripertoShell 1.0

// QsIcon.qml — Unified SVG/icon viewer with optional colorization and spin.
Image {
    id: root

    property color color: Theme.text
    property bool tintEnabled: true
    property bool spinning: false
    property int spinDuration: 900

    width: 16
    height: 16
    fillMode: Image.PreserveAspectFit
    smooth: true
    sourceSize: Qt.size(Math.max(1, Math.round(width)), Math.max(1, Math.round(height)))

    // Tint layer stays active in Gamemode so icons remain visible.
    layer.enabled: visible && tintEnabled
    layer.effect: MultiEffect {
        colorization: 1.0
        colorizationColor: root.color
    }

    NumberAnimation {
        id: spinAnim
        target: root
        property: "rotation"
        from: 0
        to: 360
        duration: root.spinDuration
        loops: Animation.Infinite
        running: root.spinning && root.visible && (root.Window.window ? root.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        onStopped: root.rotation = 0
    }
}
