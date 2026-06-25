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

    // ── Lectura reactiva de side.conf ─────────────────────────────────────
    // watchChanges detecta escrituras del overlay vía inotify → side/savedOrder
    // se actualizan en vivo, reposicionando el panel sin reload.
    FileView {
        id: sideFile
        path: Qt.resolvedUrl("side.conf").toString().replace("file://", "")
        watchChanges: true
        preload: true
        onLoaded:      root._applyConf(text())
        onFileChanged: reload()
    }

    readonly property string sideFilePath: Qt.resolvedUrl("side.conf")
        .toString().replace("file://", "")

    // Propiedades intermedias reales (no computed desde text() — eso no es reactivo)
    property string side:      "left"
    property var    savedOrder: []

    function _applyConf(txt) {
        var result = { side: "left", order: [] }
        try {
            var lines = (txt || "").split("\n")
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].replace(/#.*$/, "").trim()
                if (!line) continue
                var eq = line.indexOf("=")
                if (eq < 0) continue
                var key = line.substring(0, eq).trim()
                var val = line.substring(eq + 1).trim()
                if (key === "side") {
                    result.side = val === "right" ? "right" : "left"
                } else if (key === "order" && val) {
                    result.order = val.split(",")
                        .map(s => s.trim()).filter(s => s.length > 0)
                }
            }
        } catch(e) {}
        root.side       = result.side
        root.savedOrder = result.order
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
