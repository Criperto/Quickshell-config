// Game Overlay — qs -p ~/.config/quickshell/gameoverlay
// Requiere:
//   ln -sf ~/.config/quickshell/Theme.qml ~/.config/quickshell/gameoverlay/Theme.qml
//   side.txt con "left" o "right" (por defecto left)

import QtQuick
import quickshell 1.0
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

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

    FileView {
        id: sideFile
        path: Qt.resolvedUrl("side.txt").toString().replace("file://", "")
    }

    readonly property string sideFilePath: Qt.resolvedUrl("side.txt").toString().replace("file://", "")

    property string side: {
        try {
            var lines = (sideFile.text() || "").split("\n")
            var t = (lines[0] || "").trim()
            return t === "right" ? "right" : "left"
        } catch(e) {
            return "left"
        }
    }

    property var savedOrder: {
        try {
            var lines = (sideFile.text() || "").split("\n")
            if (lines.length >= 2 && lines[1].trim()) {
                return lines[1].trim().split(",").map(function(s) { return s.trim() }).filter(function(s) { return s.length > 0 })
            }
        } catch(e) {}
        return []
    }

    Variants {
        model: Quickshell.screens
        GameOverlay {
            property var modelData
            screen: modelData
            side: root.side
            sideFilePath: root.sideFilePath
            savedOrder: root.savedOrder
        }
    }
}
