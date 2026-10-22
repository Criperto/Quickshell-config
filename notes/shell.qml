// shell.qml — ShellRoot de la aplicación independiente de Notas (qs-notes)
// Lanzar:  qs --no-duplicate -p ~/.config/quickshell/notes/shell.qml

import "."
import quickshell 1.0
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

ShellRoot {
    id: shellRoot
    settings.watchFiles: false

    readonly property string lockFile: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) return runtimeDir + "/qs-notes.lock";
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/qs-notes-" + user + ".lock";
    }
    readonly property string winTitle: "qs-notes"

    // Monitor activo y dimensiones lógicas escaladas
    readonly property var  activeMonitor:    Hyprland.focusedMonitor ?? null
    readonly property real monScale:         (activeMonitor && activeMonitor.scale > 0) ? activeMonitor.scale : 1.0
    readonly property real monLogicalWidth:  activeMonitor ? (activeMonitor.width / monScale) : 1920
    readonly property real monLogicalHeight: activeMonitor ? (activeMonitor.height / monScale) : 1080

    readonly property int  cardW:            Math.min(1080, Math.round(monLogicalWidth * 0.86))
    readonly property int  cardH:            Math.min(760, Math.round(monLogicalHeight * 0.84))

    // ── Lock + toggle (PID-aware) ─────────────────────────────────────────
    Process {
        id: lockCheck
        running: true
        command: ["/bin/sh", "-c",
            "L='" + shellRoot.lockFile + "'; " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
            "&& kill -0 \"$PID\" 2>/dev/null && grep -q 'notes/shell.qml' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
            "  WIN=$(hyprctl clients -j 2>/dev/null | jq -r --arg P \"$PID\" " +
            "    '.[] | select(.pid == ($P|tonumber)) | \"\\(.address) \\(.workspace.id)\"' | head -1); " +
            "  if [ -z \"$WIN\" ]; then " +
            "    AGE=$(( $(date +%s) - $(date -r \"$L\" +%s 2>/dev/null || echo 0) )); " +
            "    if [ \"$AGE\" -lt 3 ]; then echo exists; " +
            "    else kill -TERM \"$PID\" 2>/dev/null; sleep 0.1; echo \"$PPID\" > \"$L\"; echo new; fi; " +
            "  else " +
            "    WA=$(echo \"$WIN\" | awk '{print $1}'); " +
            "    WW=$(echo \"$WIN\" | awk '{print $2}'); " +
            "    AW=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id'); " +
            "    if [ \"$WW\" = \"$AW\" ]; then rm -f \"$L\"; " +
            "    else hyprctl dispatch \"hl.dsp.window.move({workspace=$AW,window=\\\"address:$WA\\\"})\" >/dev/null; " +
            "      hyprctl dispatch \"hl.dsp.focus({window=\\\"address:$WA\\\"})\" >/dev/null; fi; " +
            "    echo exists; " +
            "  fi; " +
            "else echo \"$PPID\" > \"$L\"; echo new; fi"]

        stdout: SplitParser {
            onRead: line => {
                const t = line.trim()
                if (t === "exists") Qt.quit()
                else if (t === "new") showDelayTimer.start()
            }
        }
    }

    Timer {
        id: showDelayTimer
        interval: 80
        repeat: false
        property bool _fired: false
        onTriggered: _fired = true
    }

    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f '" + shellRoot.lockFile + "'"]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    // ── Ventana XDG Toplevel ──────────────────────────────────────────────
    Loader {
        id: winLoader
        active: showDelayTimer._fired
        sourceComponent: floatWinComp
    }

    Component {
        id: floatWinComp

        FloatingWindow {
            id: floatWin
            title:          shellRoot.winTitle
            implicitWidth:  shellRoot.cardW
            implicitHeight: shellRoot.cardH
            minimumSize:    Qt.size(680, 500)
            color:          "transparent"
            visible:        true

            property bool _wasShown: false

            onVisibleChanged: {
                if (visible) {
                    _wasShown = true;
                    NotesService.refresh();
                    if (typeof SpellService !== "undefined") {
                        SpellService.refreshDicts();
                    }
                } else if (_wasShown) {
                    NotesService.prepareToQuit();
                    lockRemove.running = true;
                }
            }

            Component.onDestruction: {
                if (_wasShown) {
                    NotesService.prepareToQuit();
                    lockRemove.running = true
                }
            }

            NotesContent {
                anchors.fill: parent
                onCloseRequested: {
                    NotesService.prepareToQuit();
                    lockRemove.running = true
                }
            }
        }
    }
}
