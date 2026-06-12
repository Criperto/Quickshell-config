import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Scope {
    id: root

    property bool overlayVisible: false

    IpcHandler {
        target: "gameOverlay"
        function toggle() { root.overlayVisible = !root.overlayVisible }
        function show()   { root.overlayVisible = true }
        function hide()   { root.overlayVisible = false }
    }

    FileView {
        id: sideFile
        path: Qt.resolvedUrl("side.txt").toString().replace("file://", "")
    }

    readonly property string sideFilePath: Qt.resolvedUrl("side.txt")
        .toString().replace("file://", "")

    property string side: {
        try {
            var lines = (sideFile.text() || "").split("\n")
            var t = (lines[0] || "").trim()
            return t === "right" ? "right" : "left"
        } catch(e) { return "left" }
    }

    property var savedOrder: {
        try {
            var lines = (sideFile.text() || "").split("\n")
            if (lines.length >= 2 && lines[1].trim()) {
                return lines[1].trim().split(",")
                    .map(s => s.trim()).filter(s => s.length > 0)
            }
        } catch(e) {}
        return []
    }

    Variants {
        model: Quickshell.screens
        GameOverlay {
            property var modelData
            screen:       modelData
            visible:      root.overlayVisible
            side:         root.side
            sideFilePath: root.sideFilePath
            savedOrder:   root.savedOrder
            onCloseRequested: root.overlayVisible = false
        }
    }
}
