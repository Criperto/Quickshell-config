pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import ".."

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
    // Estado: disabled | idle | loading | ok | notfound
    property string state: "idle"
    property var    lines: []       // [{ t: seconds, text: string }, ...]
    property string currentTitle:   ""
    property string currentArtist:  ""

    // ── Player observado (delega en MediaPrefs) ──────────────────────────
    readonly property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)
    readonly property bool hasCover: player !== null && (player.trackArtUrl || "") !== ""

    // ── Privado ──────────────────────────────────────────────────────────

    property bool   _cacheReady: false
    property var    _cache:      ({})
    property string _currentKey: ""
    property var    _xhr:        null

    // ── _sync(): decide si buscar letras ─────────────────────────────────
    function _sync() {
        if (!enabled) {
            state = "disabled"
            lines = []
            _currentKey = ""
            return
        }
        if (!_cacheReady) return
        if (!player || !hasCover) {
            state = "idle"
            lines = []
            _currentKey = ""
            return
        }
        var title  = player.trackTitle  || ""
        var artist = player.trackArtist || ""
        if (!title || !artist) {
            state = "idle"
            lines = []
            _currentKey = ""
            return
        }
        currentTitle  = title
        currentArtist = artist
        var album  = player.trackAlbum || ""
        var length = (player.lengthSupported ? (player.length || 0) : 0)
        _load(artist, title, album, length)
    }

    // ── Helpers de letras ────────────────────────────────────────────────
    function _key(artist, title) {
        return (artist + "|" + title).toLowerCase()
    }

    function _saveCache() {
        var json = JSON.stringify(root._cache)
        // Atomic: escribe a .tmp y mv. Evita JSON corrupto si shell muere mid-write.
        // JSON va por $1 (positional) — sh no re-parsea contenido, evita inyección.
        cacheWriter.command = [
            "sh", "-c",
            "printf '%s' \"$1\" > \"$2.tmp\" && mv \"$2.tmp\" \"$2\"",
            "_",
            json,
            root.cachePath
        ]
        cacheWriter.running = true
    }

    function _load(artist, title, album, length) {
        if (!title || !artist) {
            root._currentKey = ""
            root.state       = "idle"
            root.lines       = []
            return
        }
        var key = root._key(artist, title)
        if (key === root._currentKey) return
        root._currentKey = key

        if (root._cache[key]) {
            var c = root._cache[key]
            root.state = c.state
            root.lines = c.lines || []
            return
        }

        root.state = "loading"
        root.lines = []
        root._fetch(key, artist, title, album, length, true)
    }

    function _fetch(key, artist, title, album, length, retryWithoutAlbum) {
        if (root._xhr) { try { root._xhr.abort() } catch(e) {} }
        var xhr = new XMLHttpRequest()
        root._xhr = xhr
        var url = "https://lrclib.net/api/get"
                + "?artist_name=" + encodeURIComponent(artist)
                + "&track_name="  + encodeURIComponent(title)
        if (album)  url += "&album_name=" + encodeURIComponent(album)
        if (length) url += "&duration="   + Math.round(length)

        xhr.open("GET", url)
        xhr.setRequestHeader("User-Agent", "quickshell-lyrics-service")
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (key !== root._currentKey) return

            if (xhr.status === 200) {
                try {
                    var j = JSON.parse(xhr.responseText)
                    var parsed = root._parseLrc(j.syncedLyrics || "")
                    if (parsed.length === 0) {
                        if (retryWithoutAlbum && album) {
                            root._fetch(key, artist, title, "", length, false)
                            return
                        }
                        root._cache[key] = { state: "notfound", lines: [] }
                        root.state = "notfound"
                        root.lines = []
                        root._saveCache()
                    } else {
                        root._cache[key] = { state: "ok", lines: parsed }
                        root.state = "ok"
                        root.lines = parsed
                        root._saveCache()
                    }
                } catch(e) {
                    root.state = "loading"
                }
            } else if (xhr.status === 404) {
                if (retryWithoutAlbum && album) {
                    root._fetch(key, artist, title, "", length, false)
                    return
                }
                root._cache[key] = { state: "notfound", lines: [] }
                root.state = "notfound"
                root.lines = []
                root._saveCache()
            } else {
                root.state = "loading"
            }
        }
        xhr.send()
    }

    function _parseLrc(text) {
        if (!text) return []
        var rows = text.split(/\r?\n/)
        var re = /\[(\d+):(\d+(?:\.\d+)?)\]/g
        var out = []
        for (var i = 0; i < rows.length; i++) {
            var row = rows[i]
            var tags = []
            var m
            re.lastIndex = 0
            while ((m = re.exec(row)) !== null)
                tags.push(parseInt(m[1]) * 60 + parseFloat(m[2]))
            if (tags.length === 0) continue
            var body = row.replace(re, "").trim()
            for (var k = 0; k < tags.length; k++)
                out.push({ t: tags[k], text: body })
        }
        out.sort(function(a, b) { return a.t - b.t })
        return out
    }

    // ── Triggers ─────────────────────────────────────────────────────────
    onEnabledChanged: _sync()
    onPlayerChanged:  _sync()
    onHasCoverChanged: _sync()

    Connections {
        target:  root.player
        enabled: root.player !== null
        ignoreUnknownSignals: true
        function onTrackTitleChanged()  { root._sync() }
        function onTrackArtistChanged() { root._sync() }
        function onTrackAlbumChanged()  { root._sync() }
        function onTrackArtUrlChanged() { root._sync() }
        function onLengthChanged()      { root._sync() }
    }

    Connections {
        target: Mpris.players
        function onValuesChanged() { Qt.callLater(root._sync) }
    }

    Component.onCompleted: _sync()

    ConfigBinder { target: root; configName: "lyrics" }

    // FileView pa cargar cache de letras al iniciar. Reemplaza XHR file://
    // que Qt bloquea por defecto (necesitaría QML_XHR_ALLOW_FILE_READ=1).
    FileView {
        id: cacheFile
        path: root.cachePath
        preload: true
        blockLoading: true
        onLoaded: {
            try {
                root._cache = JSON.parse(text()) || {}
            } catch(e) {
                root._cache = {}
            }
            root._cacheReady = true
            root._sync()
        }
        onLoadFailed: {
            root._cache = {}
            root._cacheReady = true
            root._sync()
        }
    }

    // Process reusable pa write atómico de cache de letras.
    Process {
        id: cacheWriter
        running: false
        command: ["true"]
    }
}
