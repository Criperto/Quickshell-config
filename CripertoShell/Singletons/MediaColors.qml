// ─────────────────────────────────────────────────────────────────────────────
// MediaColors.qml  —  Singleton: color de acento extraído de la portada vía Matugen.
// Ejecuta `qs-helper theme media-accent` (matugen --dry-run, sin escribir en disco)
// cuando cambia la portada del reproductor MPRIS activo y cachea resultados en RAM.
// Provee también helpers WCAG para elegir texto negro/blanco sobre el accent.
// ─────────────────────────────────────────────────────────────────────────────
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import CripertoShell 1.0

Singleton {
    id: root

    // Color de acento derivado del color dominante de la portada.
    // Empieza con un valor neutro; se actualiza en cuanto hay portada.
    property color accentColor: "white"

    // Umbral de luminancia relativa WCAG. 0.179 ≈ √(1·0): punto donde el
    // contraste con blanco y con negro se iguala. Subir = más negro,
    // bajar = más blanco.
    property real lumThreshold: 0.179

    readonly property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)
    readonly property string artUrl: (player && player.trackArtUrl) ? player.trackArtUrl : ""

    property var _cache: ({})
    property var _cacheKeys: []

    function _resolveQsHelper() {
        if (Quickshell.shellDir) {
            return Quickshell.shellDir.toString().replace("file://", "") + "/bin/qs-helper";
        }
        return (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell/bin/qs-helper";
    }

    function _cacheSet(url, colorHex) {
        var next = Object.assign({}, root._cache);
        next[url] = colorHex;
        var keys = root._cacheKeys.filter(function(k) { return k !== url; });
        keys.push(url);
        if (keys.length > 32) {
            var evicted = keys.shift();
            delete next[evicted];
        }
        root._cache = next;
        root._cacheKeys = keys;
    }

    function _scheduleExtraction() {
        var url = root.artUrl;
        if (!url) {
            extractDebounce.stop();
            extractProc.running = false;
            if (root.accentColor !== Qt.color("white")) {
                root.accentColor = "white";
            }
            return;
        }
        if (url in root._cache) {
            var cached = root._cache[url];
            if (root.accentColor !== Qt.color(cached)) {
                root.accentColor = cached;
            }
            return;
        }
        extractDebounce.restart();
    }

    onArtUrlChanged: _scheduleExtraction()

    Component.onCompleted: _scheduleExtraction()
    Component.onDestruction: {
        extractDebounce.stop();
        extractProc.running = false;
    }

    Timer {
        id: extractDebounce
        interval: 80
        repeat: false
        onTriggered: {
            var url = root.artUrl;
            if (!url) return;

            extractProc.running = false;
            extractProc.targetUrl = url;
            extractProc.command = [root._resolveQsHelper(), "theme", "media-accent", url];
            extractProc.running = true;
        }
    }

    Process {
        id: extractProc
        property string targetUrl: ""
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                var url = extractProc.targetUrl;
                if (!url || root.artUrl !== url) return;
                var raw = (text || "").trim();
                if (!raw) return;

                try {
                    var data = JSON.parse(raw);
                    var chosen = (data && data.accent) ? data.accent : "";
                    if (chosen) {
                        root._cacheSet(url, chosen);
                        if (root.accentColor !== Qt.color(chosen)) {
                            root.accentColor = chosen;
                        }
                    }
                } catch (e) {
                    console.warn("[MediaColors] Failed to parse qs-helper media-accent output:", e);
                }
            }
        }

        stderr: SplitParser {
            onRead: line => {
                if (line && line.trim() !== "") {
                    console.warn("[MediaColors]", line);
                }
            }
        }
    }

    // sRGB → linear (componente). Qt entrega r/g/b ya en 0..1.
    function _toLinear(c) {
        return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)
    }

    // Luminancia relativa WCAG (0..1).
    function relLuminance(c) {
        return 0.2126 * _toLinear(c.r)
             + 0.7152 * _toLinear(c.g)
             + 0.0722 * _toLinear(c.b)
    }

    // Texto/icono adaptativo sobre un fondo dado.
    function textOn(bg) {
        return relLuminance(bg) > lumThreshold ? "#000000" : "#ffffff"
    }

    // Atajo: texto adaptativo sobre el accentColor actual.
    readonly property color adaptiveOnAccent: textOn(accentColor)
}
