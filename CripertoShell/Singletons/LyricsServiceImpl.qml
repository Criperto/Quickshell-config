import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import CripertoShell 1.0

Item {
    id: impl

    // Propiedades de control del Singleton principal
    readonly property bool enabled: LyricsService.enabled && !GamemodeService.gamemodeActive
    readonly property string cachePath: LyricsService.cachePath

    // Estado público (expuesto al wrapper LyricsService.qml)
    // Estado: disabled | idle | loading | ok | notfound
    property string state: "idle"
    property var    lines: []       // [{ t: seconds, text: string }, ...]
    property string currentTitle:   ""
    property string currentArtist:  ""

    // Player observado (delega en MediaPrefs)
    readonly property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)
    readonly property bool hasCover: player !== null && (player.trackArtUrl || "") !== ""

    // Privado
    property bool   _cacheReady: false
    property var    _cache:      ({})
    property string _currentKey: ""
    property var    _xhr:        null
    property int    _retryCount: 0
    property var    _pendingFetch: null
    property string _pendingCacheJson: ""
    property bool   _destroyed:  false

    // _sync(): decide si buscar letras
    function _sync() {
        if (!impl.enabled) {
            retryTimer.stop()
            impl._pendingFetch = null
            impl.state = "disabled"
            impl.lines = []
            impl._currentKey = ""
            return
        }
        if (!impl._cacheReady) return
        if (!impl.player || !impl.hasCover) {
            retryTimer.stop()
            impl._pendingFetch = null
            impl.state = "idle"
            impl.lines = []
            impl._currentKey = ""
            return
        }
        var title  = impl.player.trackTitle  || ""
        var artist = impl.player.trackArtist || ""
        if (!title || !artist) {
            retryTimer.stop()
            impl._pendingFetch = null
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

    // Helpers de letras y títulos
    function _key(artist, title) {
        return (artist + "|" + title).toLowerCase()
    }

    function _cleanTitle(title) {
        if (!title) return ""
        var s = title
        // Eliminar "(feat. ...)", "[feat. ...]", "(with ...)", etc.
        s = s.replace(/\s*[\(\[](?:feat\.|featuring|with|ft\.)[^\)\]]*[\)\]]/gi, "")
        // Eliminar " - Remaster...", "(Remaster...)", etc.
        s = s.replace(/\s*-\s*remaster(?:ed)?(?:\s*\d+)?/gi, "")
        s = s.replace(/\s*[\(\[](?:remaster(?:ed)?(?:\s*\d+)?|live|official(?:\s*(?:audio|video))?|radio\s*edit|bonus\s*track|version)[^\)\]]*[\)\]]/gi, "")
        return s.replace(/\s+/g, " ").trim()
    }

    function _putCache(key, val) {
        var keys = Object.keys(impl._cache)
        if (keys.length >= 80 && !impl._cache[key]) {
            delete impl._cache[keys[0]]
        }
        impl._cache[key] = val
    }

    function _saveCache() {
        var toSave = {}
        for (var k in impl._cache) {
            if (impl._cache[k] && impl._cache[k].state === "ok") {
                toSave[k] = impl._cache[k]
            }
        }
        impl._pendingCacheJson = JSON.stringify(toSave)
        if (!cacheWriter.running) {
            cacheWriter.stdinEnabled = true
            cacheWriter.running = true
        }
    }

    function _load(artist, title, album, length) {
        if (!title || !artist) {
            retryTimer.stop()
            impl._pendingFetch = null
            impl._currentKey = ""
            impl.state       = "idle"
            impl.lines       = []
            return
        }
        var key = impl._key(artist, title)
        if (key === impl._currentKey) return
        impl._currentKey = key
        retryTimer.stop()
        impl._retryCount = 0
        impl._pendingFetch = null

        if (impl._cache[key]) {
            var c = impl._cache[key]
            impl.lines = c.lines || []
            impl.state = c.state
            return
        }

        impl.lines = []
        impl.state = "loading"
        var clean = impl._cleanTitle(title)
        impl._fetchStep(key, 0, artist, title, album, length, clean)
    }

    // Cascada de resolución multietapa (Waterfall Resolver)
    function _fetchStep(key, step, artist, title, album, length, cleanTitle) {
        if (key !== impl._currentKey) return

        var url = ""
        var isSearch = false

        if (step === 0) {
            // Paso 0: Exacto con album y duración si existen
            url = "https://lrclib.net/api/get?artist_name=" + encodeURIComponent(artist)
                + "&track_name=" + encodeURIComponent(title)
            if (album)  url += "&album_name=" + encodeURIComponent(album)
            if (length) url += "&duration="   + Math.round(length)
        } else if (step === 1) {
            // Paso 1: Sin album pero con duración (si había duración)
            if (!length) {
                impl._fetchStep(key, 2, artist, title, album, length, cleanTitle)
                return
            }
            url = "https://lrclib.net/api/get?artist_name=" + encodeURIComponent(artist)
                + "&track_name=" + encodeURIComponent(title)
                + "&duration="   + Math.round(length)
        } else if (step === 2) {
            // Paso 2: Sin album y sin duración (solo artista y título original)
            url = "https://lrclib.net/api/get?artist_name=" + encodeURIComponent(artist)
                + "&track_name=" + encodeURIComponent(title)
        } else if (step === 3) {
            // Paso 3: Título limpio (si difiere del original)
            if (!cleanTitle || cleanTitle.toLowerCase() === title.toLowerCase()) {
                impl._fetchStep(key, 4, artist, title, album, length, cleanTitle)
                return
            }
            url = "https://lrclib.net/api/get?artist_name=" + encodeURIComponent(artist)
                + "&track_name=" + encodeURIComponent(cleanTitle)
        } else if (step === 4) {
            // Paso 4: Búsqueda difusa (/api/search)
            isSearch = true
            var q = (artist + " " + (cleanTitle || title)).trim()
            url = "https://lrclib.net/api/search?q=" + encodeURIComponent(q)
        } else {
            impl._putCache(key, { state: "notfound", lines: [] })
            impl.lines = []
            impl.state = "notfound"
            return
        }

        if (impl._xhr) { try { impl._xhr.abort() } catch(e) {} }
        var xhr = new XMLHttpRequest()
        impl._xhr = xhr

        xhr.open("GET", url)
        xhr.setRequestHeader("User-Agent", "quickshell-lyrics-service")
        xhr.onreadystatechange = function() {
            if (impl._destroyed) return
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (key !== impl._currentKey) return

            if (xhr.status === 200) {
                impl._retryCount = 0
                impl._pendingFetch = null
                try {
                    var parsed = []
                    if (isSearch) {
                        var list = JSON.parse(xhr.responseText)
                        if (Array.isArray(list)) {
                            for (var i = 0; i < list.length; i++) {
                                var item = list[i]
                                if (item && item.syncedLyrics && item.syncedLyrics.trim().length > 0) {
                                    parsed = impl._parseLrc(item.syncedLyrics)
                                    if (parsed.length > 0) break
                                }
                            }
                        }
                    } else {
                        var j = JSON.parse(xhr.responseText)
                        parsed = impl._parseLrc(j.syncedLyrics || "")
                    }

                    if (parsed.length === 0) {
                        // Respuesta sin letras sincronizadas -> avanzar al siguiente paso
                        impl._fetchStep(key, step + 1, artist, title, album, length, cleanTitle)
                    } else {
                        impl._putCache(key, { state: "ok", lines: parsed })
                        impl.lines = parsed
                        impl.state = "ok"
                        impl._saveCache()
                    }
                } catch(e) {
                    impl._fetchStep(key, step + 1, artist, title, album, length, cleanTitle)
                }
            } else if (xhr.status === 404) {
                impl._retryCount = 0
                impl._pendingFetch = null
                impl._fetchStep(key, step + 1, artist, title, album, length, cleanTitle)
            } else if (xhr.status === 503 || xhr.status === 429) {
                // Sobrecarga temporal de servidor -> reintento con backoff
                if (impl._retryCount < 2) {
                    impl._retryCount++
                    impl._pendingFetch = {
                        key: key, step: step, artist: artist,
                        title: title, album: album, length: length,
                        cleanTitle: cleanTitle
                    }
                    retryTimer.restart()
                } else {
                    impl._retryCount = 0
                    impl._pendingFetch = null
                    impl._fetchStep(key, step + 1, artist, title, album, length, cleanTitle)
                }
            } else {
                impl._retryCount = 0
                impl._pendingFetch = null
                impl._fetchStep(key, step + 1, artist, title, album, length, cleanTitle)
            }
        }
        xhr.send()
    }

    Timer {
        id: retryTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (impl._pendingFetch) {
                var p = impl._pendingFetch
                impl._fetchStep(p.key, p.step, p.artist, p.title, p.album, p.length, p.cleanTitle)
            }
        }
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

    // Triggers
    onEnabledChanged: impl._sync()
    onPlayerChanged:  impl._sync()
    onHasCoverChanged: impl._sync()

    Connections {
        target:  impl.player
        enabled: impl.player !== null
        ignoreUnknownSignals: true
        function onTrackTitleChanged()    { impl._sync() }
        function onTrackArtistChanged()   { impl._sync() }
        function onTrackAlbumChanged()    { impl._sync() }
        function onTrackArtUrlChanged()   { impl._sync() }
        function onLengthChanged()        { impl._sync() }
        function onPlaybackStateChanged() { impl._sync() }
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
        command: ["/bin/sh", "-c", "[ -f \"$1\" ] || echo '{}' > \"$1\"", "_", impl.cachePath]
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
                var raw = JSON.parse(text()) || {}
                // Purgar entradas antiguas que hayan quedado con "notfound"
                var cleaned = {}
                for (var k in raw) {
                    if (raw[k] && raw[k].state === "ok" && raw[k].lines && raw[k].lines.length > 0) {
                        cleaned[k] = raw[k]
                    }
                }
                impl._cache = cleaned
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

    // Process reusable pa write atómico de cache de letras vía stdin (sin límite de longitud de argumentos).
    Process {
        id: cacheWriter
        running: false
        command: [
            "/bin/sh", "-c",
            "cat > \"$1.tmp\" && mv -f \"$1.tmp\" \"$1\"",
            "_",
            impl.cachePath
        ]
        stdinEnabled: true

        onStarted: {
            cacheWriter.write(impl._pendingCacheJson)
            impl._pendingCacheJson = ""
            cacheWriter.stdinEnabled = false
        }

        onExited: (code, status) => {
            if (impl._destroyed) return
            cacheWriter.stdinEnabled = true
            if (impl._pendingCacheJson !== "") {
                cacheWriter.running = true
            }
        }

        Component.onDestruction: running = false
    }

    Component.onDestruction: {
        _destroyed = true
        if (impl._xhr) {
            try { impl._xhr.abort() } catch(e) {}
            impl._xhr = null
        }
        retryTimer.stop()
        if (cacheReader.running) cacheReader.running = false
        if (cacheWriter.running) cacheWriter.running = false
    }
}
