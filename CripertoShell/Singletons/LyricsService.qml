pragma Singleton
import QtQuick
import Quickshell
import CripertoShell 1.0
Singleton {
    id: root

    // ── Schema declarativo ───────────────────────────────────────────────
    readonly property var schema: [
        { key: "enabled", type: "bool", default: false,
          label: "Activar letras",
          comment: "Busca letras en LRCLIB cuando hay reproductor con portada (evita videos YouTube)." },
    ]

    // ── Configuración ────────────────────────────────────────────────────
    property bool enabled: false

    readonly property string cachePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm") + "/quickshell-lyrics-cache.json"

    // ── Estado público (consumers bindean acá) ───────────────────────────
    readonly property var impl: loader.item
    readonly property string state: (GamemodeService.gamemodeActive || !enabled) ? "disabled" : (impl ? impl.state : "disabled")
    readonly property var lines: (GamemodeService.gamemodeActive || !enabled) ? [] : (impl ? impl.lines : [])
    readonly property string currentTitle: (GamemodeService.gamemodeActive || !enabled) ? "" : (impl ? impl.currentTitle : "")
    readonly property string currentArtist: (GamemodeService.gamemodeActive || !enabled) ? "" : (impl ? impl.currentArtist : "")

    // Loader que instancia la implementación pesada de forma dinámica.
    // Se descarga de RAM (y apaga sus procesos/FileViews/Connections) al estar activo gamemode o al estar desactivado.
    Loader {
        id: loader
        active: root.enabled && !GamemodeService.gamemodeActive
        source: "LyricsServiceImpl.qml"
    }

    ConfigBinder { target: root; configName: "lyrics" }
}
