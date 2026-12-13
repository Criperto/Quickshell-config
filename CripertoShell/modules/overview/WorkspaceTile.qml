// WorkspaceTile.qml — backplate de workspace en el canvas único. Sin clip,
// sin ventanas internas (las renderiza el canvas en capa superior).
// Solo: fondo + número + DropArea (set draggingTargetWs en el grid root).

import QtQuick
import CripertoShell 1.0
import Quickshell
import Quickshell.Hyprland
import "."

Rectangle {
    id: root

    required property int wsId
    property var gridRef: null

    readonly property bool isActive: (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === root.wsId)
    readonly property bool isDragTarget: (root.gridRef && root.gridRef.draggingTargetWs === root.wsId
                                       && root.gridRef.draggingFromWs !== root.wsId)

    radius: root.gridRef
        ? root.gridRef.tileRadius
        : (HyprlandConfig.rounding <= 0 ? 0 : Math.min(16, Math.max(6, Math.round(HyprlandConfig.rounding * 0.4))))
    color: isDragTarget
        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
        : (isActive
            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
            : Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.55))
    border.color: isDragTarget
        ? Theme.accent
        : (isActive
            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.7)
            : Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.10))
    border.width: isDragTarget ? 3 : (isActive ? 2 : 1)

    Behavior on color        {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
         ColorAnimation { duration: 150 } }
    Behavior on border.color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
         ColorAnimation { duration: 150 } }

    // Número workspace (background, debajo de las ventanas en z)
    Text {
        anchors.centerIn: parent
        width: parent.width * 0.85
        height: parent.height * 0.7
        text: BarStyleConfig.formatWorkspaceLabel(root.wsId)
        color: Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.18)
        fontSizeMode: Text.Fit
        minimumPixelSize: 16
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font {
            family: Theme.fontFamilyDisplay
            pixelSize: Math.min(parent.width, parent.height) * 0.5
            bold: true
        }
    }

    // Click vacío → ir al workspace
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        z: 0
        onClicked: (mouse) => {
            if (root.gridRef && root.gridRef.draggingAddress !== "") return

            if (mouse.button === Qt.RightButton) {
                Hyprland.dispatch("hl.dsp.focus({workspace=" + root.wsId + "})")
                Hyprland.dispatch("hl.dsp.layout(\"togglesplit\")")
                return
            }

            Hyprland.dispatch("hl.dsp.focus({workspace=" + root.wsId + "})")
            OverviewState.close()
        }
    }

    // Drop target
    DropArea {
        id: dropTarget
        anchors.fill: parent
        keys: ["overview-window"]
        z: 5

        onEntered: (drag) => {
            if (!root.gridRef) return
            root.gridRef.draggingTargetWs = root.wsId
        }
        onExited: {
            if (!root.gridRef) return
            if (root.gridRef.draggingTargetWs === root.wsId) {
                root.gridRef.draggingTargetWs = -1
            }
        }
    }
}
