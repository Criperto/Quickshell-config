// ─────────────────────────────────────────────────────────────────────────────
// HyprlandEvents.qml  —  Distribuidor reactivo de eventos del socket2 de Hyprland
//
// Reemplaza a los `socat -U UNIX-CONNECT socket2.sock` manuales que vivían en
// NotificationStore (autoDndProcess) y KbLayout (layoutWatcher). Quickshell ya
// expone Hyprland.rawEvent(event) con event.name y event.data; este singleton
// reemite por signals tipadas para que cada consumidor se suscriba sin procesos
// hijos vivos ni sockets abiertos.
//
// Eventos distribuidos:
//   • fullscreenChanged()        — cualquier evento "fullscreen>>"
//   • workspaceChanged()         — "workspace>>" o "workspacev2>>"
//   • focusedMonChanged()        — "focusedmon>>"
//   • monitorChanged()          — "monitor>>" (add/remove/change)
//   • activelayout(keyboard, layout) — "activelayout>>kb,layout"
//
// Consumidores actuales:
//   - NotificationStore: usa fullscreenChanged + workspaceChanged + focusedMonChanged
//     para disparar su checkFullscreenProcess (auto-DND).
//   - KbLayout: usa activelayout para actualizar el OSD de layout de teclado.
//   - RecordingState: usa monitorChanged para re-detectar FPS del monitor enfocado.
// ─────────────────────────────────────────────────────────────────────────────

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    id: root

    // ── Signals reemitiadas (tipadas por categoría) ──────────────────────────
    signal fullscreenChanged()
    signal workspaceChanged()
    signal focusedMonChanged()
    signal monitorChanged()
    signal activelayout(string keyboard, string layout)

    // ── Receptor único del socket2 (API nativa de Quickshell.Hyprland) ──────
    // event.name  → nombre del evento sin ">>" (ej: "fullscreen", "activelayout")
    // event.data → payload tras ">>" (ej: "kb,Spanish", "2,1")
    Connections {
        target: Hyprland
        ignoreUnknownSignals: true

        function onRawEvent(event) {
            var name = event.name
            if (name === "fullscreen")          root.fullscreenChanged()
            else if (name === "workspace" || name === "workspacev2") root.workspaceChanged()
            else if (name === "focusedmon")     root.focusedMonChanged()
            else if (name === "monitor" || name === "monitoradded" || name === "monitoraddedv2" || name === "monitorremoved" || name === "configreloaded") root.monitorChanged()
            else if (name === "activelayout") {
                // data: "keyboard_name,layout_name" (coma como separador)
                var data = event.data || ""
                var comma = data.indexOf(",")
                if (comma > 0) {
                    var kb    = data.substring(0, comma)
                    var layout = data.substring(comma + 1)
                    root.activelayout(kb, layout)
                }
            }
        }
    }
}
