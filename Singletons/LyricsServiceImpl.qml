import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import quickshell 1.0
Item {
    id: impl

    // ── Propiedades de control del Singleton principal ──────────────────
    readonly property bool enabled: LyricsService.enabled && !GamemodeService.gamemodeActive
    readonly property string cachePath: LyricsService.cachePath

    // ── Estado público (expuesto al wrapper LyricsService.qml) ─────────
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
        if (!impl.enabled) {
            impl.state = "disabled"
            impl.lines = []
            impl._currentKey = ""
            return
        }
        if (!impl._cacheReady) return
        if (!impl.player || !impl.hasCover) {
            impl.state = "idle"
            impl.lines = []
            impl._currentKey = ""
            return
        }
        var title  = impl.player.trackTitle  || ""
        var artist = impl.player.trackArtist || ""
        if (!title || !artist) {
            impl.state = "idle"
            impl.lines = []
            impl._currentKey = ""
            return
        }
        impl.currentTitle  = title
        impl.currentArtist = artist
        var album  = impl.player.trackAlbum || ""
        var length = (impl.player.lengthSupported ? (impl.player.length || 0) : 0)
        impl._load(artist, title, album, length)
    }

    // ── Helpers de letras ────────────────────────────────────────────────
    function _key(artist, title) {
        return (artist + "|" + title).toLowerCase()
    }

    function _saveCache() {
        var json = JSON.stringify(impl._cache)
        // Atomic: escribe a .tmp y mv. Evita JSON corrupto si shell muere mid-write.
        // JSON va por $1 (positional) — sh no re-parsea contenido, evita inyección.
        cacheWriter.command = [
            "sh", "-c",
            "printf '%s' \"$1\" > \"$2.tmp\" && mv \"$2.tmp\" \"$2\"",
            "_",
            json,
            impl.cachePath
        ]
        cacheWriter.running = true
    }

    function _load(artist, title, album, length) {
        if (!title || !artist) {
            impl._currentKey = ""
            impl.state       = "idle"
            impl.lines       = []
            return
        }
        var key = impl._key(artist, title)
        if (key === impl._currentKey) return
        impl._currentKey = key

        if (impl._cache[key]) {
            var c = impl._cache[key]
            impl.state = c.state
            impl.lines = c.lines || []
            return
        }

        impl.state = "loading"
        impl.lines = []
        impl._fetch(key, artist, title, album, length, true)
    }

    function _fetch(key, artist, title, album, length, retryWithoutAlbum) {
        if (impl._xhr) { try { impl._xhr.abort() } catch(e) {} }
        var xhr = new XMLHttpRequest()
        impl._xhr = xhr
        var url = "https://lrclib.net/api/get"
                + "?artist_name=" + encodeURIComponent(artist)
                + "&track_name="  + encodeURIComponent(title)
        if (album)  url += "&album_name=" + encodeURIComponent(album)
        if (length) url += "&duration="   + Math.round(length)

        xhr.open("GET", url)
        xhr.setRequestHeader("User-Agent", "quickshell-lyrics-service")
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (key !== impl._currentKey) return

            if (xhr.status === 200) {
                try {
                    var j = JSON.parse(xhr.responseText)
                    var parsed = impl._parseLrc(j.syncedLyrics || "")
                    if (parsed.length === 0) {
                        if (retryWithoutAlbum && album) {
                            impl._fetch(key, artist, title, "", length, false)
                            return
                        }
                        impl._cache[key] = { state: "notfound", lines: [] }
                        impl.state = "notfound"
                        impl.lines = []
                        impl._saveCache()
                    } else {
                        impl._cache[key] = { state: "ok", lines: parsed }
                        impl.state = "ok"
                        impl.lines = parsed
                        impl._saveCache()
                    }
                } catch(e) {
                    impl.state = "loading"
                }
            } else if (xhr.status === 404) {
                if (retryWithoutAlbum && album) {
                    impl._fetch(key, artist, title, "", length, false)
                    return
                }
                impl._cache[key] = { state: "notfound", lines: [] }
                impl.state = "notfound"
                impl.lines = []
                impl._saveCache()
            } else {
                impl.state = "loading"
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
    onEnabledChanged: impl._sync()
    onPlayerChanged:  impl._sync()
    onHasCoverChanged: impl._sync()

    Connections {
        target:  impl.player
        enabled: impl.player !== null
        ignoreUnknownSignals: true
        function onTrackTitleChanged()  { impl._sync() }
        function onTrackArtistChanged() { impl._sync() }
        function onTrackAlbumChanged()  { impl._sync() }
        function onTrackArtUrlChanged() { impl._sync() }
        function onLengthChanged()      { impl._sync() }
    }

    Connections {
        target: Mpris.players
        function onValuesChanged() { Qt.callLater(impl._sync) }
    }

    Component.onCompleted: {
        ensureCacheProc.running = true
        impl._sync()
    }

    Process {
        id: ensureCacheProc
        command: ["sh", "-c", "[ -f \"$1\" ] || echo '{}' > \"$1\"", "_", impl.cachePath]
        running: false
        onExited: cacheFile.path = impl.cachePath
        Component.onDestruction: running = false
    }

    // FileView pa cargar cache de letras al iniciar. Reemplaza XHR file://
    // que Qt bloquea por defecto (necesitaría QML_XHR_ALLOW_FILE_READ=1).
    FileView {
        id: cacheFile
        path: ""
        preload: true
        blockLoading: true
        onLoaded: {
            try {
                impl._cache = JSON.parse(text()) || {}
            } catch(e) {
                impl._cache = {}
            }
            impl._cacheReady = true
            impl._sync()
        }
        onLoadFailed: {
            impl._cache = {}
            impl._cacheReady = true
            impl._sync()
        }
    }

    // Process reusable pa write atómico de cache de letras.
    Process {
        id: cacheWriter
        running: false
        command: ["true"]
        Component.onDestruction: running = false
    }
}
