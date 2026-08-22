// Game Overlay — qs -p ~/.config/quickshell/gameoverlay
// Requiere:
//   ln -sf ~/.config/quickshell/Theme.qml ~/.config/quickshell/gameoverlay/Theme.qml
//   side.conf con claves side= y order= (por defecto left)

import QtQuick
import quickshell 1.0
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root
    settings.watchFiles: false

    // ── Single-instance lock (toggle) ────
    // Si el lock existe y el PID está vivo → mata esa instancia y sale (toggle-off).
    // Si no existe (o el PID está muerto) → escribe el nuestro y seguimos.
    // Al salir (Qt.quit / SIGTERM) borramos el lock.
    readonly property string lockPath: (Qt.resolvedUrl(".").toString()
        .replace("file://", "")) // solo como fallback; usamos ruta absoluta abajo

    Process {
        id: lockProc
        running: true
        command: [
            "bash", "-c",
            "LOCK=\"${XDG_RUNTIME_DIR:-/dev/shm}/qs-gameoverlay.lock\"; " +
            "if [ -f \"$LOCK\" ]; then " +
            "  pid=$(cat \"$LOCK\" 2>/dev/null); " +
            "  if [ -n \"$pid\" ] && kill -0 \"$pid\" 2>/dev/null; then " +
            "    kill -TERM \"$pid\" 2>/dev/null; " +
            "    rm -f \"$LOCK\"; " +
            "    echo TOGGLE_OFF; exit 0; " +
            "  fi; " +
            "fi; " +
            "echo $PPID > \"$LOCK\"; " +  // PID del qs padre
            "echo TOGGLE_ON"
        ]
        stdout: SplitParser {
            onRead: line => {
                if (line.trim() === "TOGGLE_OFF") Qt.quit()
            }
        }
    }

    // Borra el lock al salir limpiamente.
    Component.onDestruction: {
        cleanupProc.running = true
    }

    Process {
        id: cleanupProc
        running: false
        command: [
            "bash", "-c",
            "LOCK=\"${XDG_RUNTIME_DIR:-/dev/shm}/qs-gameoverlay.lock\"; " +
            "mypid=$PPID; " +
            "if [ -f \"$LOCK\" ] && [ \"$(cat \"$LOCK\" 2>/dev/null)\" = \"$mypid\" ]; then " +
            "  rm -f \"$LOCK\"; " +
            "fi"
        ]
    }

    // ── Migración one-time: side.txt → side.conf ────────────────────────
    // Si existe el archivo viejo, lo migramos al nuevo formato y lo borramos.
    Process {
        id: migrateProc
        running: true
        command: [
            "bash", "-c",
            "OLD=\"" + Qt.resolvedUrl("side.txt").toString().replace("file://", "") + "\"; " +
            "NEW=\"" + Qt.resolvedUrl("side.conf").toString().replace("file://", "") + "\"; " +
            "if [ -f \"$OLD\" ] && [ ! -f \"$NEW\" ]; then " +
            "  SIDE=$(sed -n '1p' \"$OLD\" | tr -d '[:space:]'); " +
            "  ORDER=$(sed -n '2p' \"$OLD\" | tr -d '[:space:]'); " +
            "  [ \"$SIDE\" != 'right' ] && SIDE=left; " +
            "  printf '# Game Overlay config\\nside = %s\\norder = %s\\n' \"$SIDE\" \"$ORDER\" > \"$NEW\"; " +
            "  rm -f \"$OLD\"; " +
            "fi"
        ]
    }

    // ── Lectura reactiva de side.conf ─────────────────────────────────────
    // FileView con watchChanges detecta modificaciones vía inotify.
    // Los datos se parsean en propiedades intermedias para crear bindings reales.
    FileView {
        id: sideFile
        path: Qt.resolvedUrl("side.conf").toString().replace("file://", "")
        watchChanges: true
        preload: true
        onLoaded:      root._applyConf(text())
        onFileChanged: reload()
    }

    readonly property string sideFilePath: Qt.resolvedUrl("side.conf").toString().replace("file://", "")

    // Propiedades intermedias actualizadas por _applyConf — son reactivas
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
                        .map(function(s) { return s.trim() })
                        .filter(function(s) { return s.length > 0 })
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
            side:         root.side
            sideFilePath: root.sideFilePath
            savedOrder:   root.savedOrder
            onCloseRequested: Qt.quit()
        }
    }
}
