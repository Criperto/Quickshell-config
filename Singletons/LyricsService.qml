pragma Singleton
import QtQuick
import Quickshell
import quickshell 1.0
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
    readonly property string state: impl ? impl.state : "disabled"
    readonly property var lines: impl ? impl.lines : []
    readonly property string currentTitle: impl ? impl.currentTitle : ""
    readonly property string currentArtist: impl ? impl.currentArtist : ""

    // Loader que instancia la implementación pesada de forma dinámica.
    // Se descarga de RAM (y apaga sus procesos/FileViews/Connections) al estar activo gamemodeprofile.
    Loader {
        id: loader
        active: Theme.animationsEnabled
        source: "LyricsServiceImpl.qml"
    }

    ConfigBinder { target: root; configName: "lyrics" }
}
