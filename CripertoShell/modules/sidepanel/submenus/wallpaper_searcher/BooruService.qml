// ─────────────────────────────────────────────────────────────────────────────
// BooruService.qml — Singleton para consultar yande.re y konachan.
//
// Responsabilidades:
//   • Mantener estado del proveedor actual, tags, página, toggle NSFW.
//   • Disparar `curl` contra `post.json` para listar imágenes.
//   • Disparar `curl` contra `tag.json` (con debounce) para autocompletar tags.
//   • Resolver xdg-user-dir PICTURES → rutas `Wallpapers/SFW` y `Wallpapers/NSFW`.
//   • Lanzar descargas detached con notificación.
//
// Patrón de Process+SplitParser tomado de Singletons/RecordingState.qml.
// ─────────────────────────────────────────────────────────────────────────────

pragma Singleton
import QtQuick
import CripertoShell 1.0
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // ── Configuración de proveedores ──────────────────────────────────────────
    readonly property var providers: ({
        "yande.re": {
            label: "yande.re",
            type: "moebooru",
            postUrl: "https://yande.re/post.json",
            tagUrl:  "https://yande.re/tag.json",
            postPage: "https://yande.re/post/show/"
        },
        "konachan": {
            label: "konachan",
            type: "moebooru",
            postUrl: root.allowNsfw ? "https://konachan.com/post.json" : "https://konachan.net/post.json",
            tagUrl:  root.allowNsfw ? "https://konachan.com/tag.json"  : "https://konachan.net/tag.json",
            postPage: root.allowNsfw ? "https://konachan.com/post/show/" : "https://konachan.net/post/show/"
        },
        "safebooru": {
            label: "safebooru",
            type: "gelbooru",
            postUrl: "https://safebooru.org/index.php?page=dapi&s=post&q=index&json=1",
            tagUrl:  "",
            postPage: "https://safebooru.org/index.php?page=post&s=view&id="
        },
        "danbooru": {
            label: "danbooru",
            type: "danbooru",
            postUrl: "https://danbooru.donmai.us/posts.json",
            tagUrl:  "",
            postPage: "https://danbooru.donmai.us/posts/"
        },
        "wallhaven.cc": {
            label: "wallhaven.cc",
            type: "wallhaven",
            postUrl: "https://wallhaven.cc/api/v1/search",
            tagUrl:  "",
            postPage: "https://wallhaven.cc/w/"
        }
    })

    readonly property var providerKeys: ["yande.re", "konachan", "safebooru", "danbooru", "wallhaven.cc"]

    // ── Estado público ────────────────────────────────────────────────────────
    property string currentProvider: "yande.re"
    property bool   allowNsfw:       false
    property string currentTags:     ""
    property int    currentPage:     1
    property int    limit:           20
    property var    posts:           []
    property bool   loading:         false
    property string errorMessage:    ""
    property bool   lastPageWasEmpty: false  // hint para deshabilitar "next"

    // ── Autocompletado ────────────────────────────────────────────────────────
    property var    tagSuggestions: []
    property string _tagPrefix:     ""

    // ── Rutas de descarga ─────────────────────────────────────────────────────
    property string picturesDir: ""
    readonly property string sfwPath:  resolveConfiguredPath(WallpaperSearcherConfig.sfwDir, "/Wallpapers/SFW")
    readonly property string nsfwPath: resolveConfiguredPath(WallpaperSearcherConfig.nsfwDir, "/Wallpapers/NSFW")

    // ── Caché de previsualizaciones en memoria / runtime (tmpfs) ───────────────
    readonly property string cacheDir: {
        const runtime = Quickshell.env("XDG_RUNTIME_DIR")
        if (runtime && runtime.length > 0) return runtime + "/quickshell/wallpaper_searcher"
        const user = Quickshell.env("USER") || "user"
        return "/dev/shm/quickshell-" + user + "/wallpaper_searcher"
    }

    // Proceso para descartar caché legacy en disco de versiones anteriores
    Process {
        id: legacyDiskCleanupProc
        running: false
        command: ["/bin/sh", "-c", "rm -rf \"$HOME/.cache/quickshell/wallpaper_searcher\" \"$HOME/.cache/quickshell/anime\" 2>/dev/null"]
    }

    // Debounce para podar la caché en RAM con algoritmo LRU tras descargar miniaturas
    Timer {
        id: pruneDebounceTimer
        interval: 1500
        repeat: false
        onTriggered: root._pruneCache()
    }

    Process {
        id: cachePruneProc
        running: false
    }

    function requestCachePrune() {
        pruneDebounceTimer.restart()
    }

    function _pruneCache() {
        if (cachePruneProc.running) return
        const maxMb = (WallpaperSearcherConfig.cacheMaxMb > 0) ? WallpaperSearcherConfig.cacheMaxMb : 50
        cachePruneProc.command = [
            "/bin/sh", "-c",
            "D=\"$1\"; MAX_MB=\"$2\"; [ -d \"$D\" ] || exit 0; " +
            "CUR_KB=$(du -sk \"$D\" 2>/dev/null | cut -f1); " +
            "MAX_KB=$(( MAX_MB * 1024 )); " +
            "if [ \"$CUR_KB\" -gt \"$MAX_KB\" ]; then " +
            "  TARGET_KB=$(( MAX_KB * 80 / 100 )); " +
            "  find \"$D\" -type f -printf '%T@ %k %p\\n' 2>/dev/null | sort -n | while read -r ts kb path; do " +
            "    rm -f \"$path\"; " +
            "    CUR_KB=$(( CUR_KB - kb )); " +
            "    [ \"$CUR_KB\" -le \"$TARGET_KB\" ] && break; " +
            "  done; " +
            "fi",
            "_",
            root.cacheDir,
            maxMb.toString()
        ]
        cachePruneProc.running = true
    }

    // ── Persistencia simple del toggle NSFW ───────────────────────────────────
    readonly property string statePath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/wallpaper_searcher_state.json"
    property bool stateLoaded: false
    property string _pendingProvider: ""
    property bool _wantsInitialFetch: false
    property bool _initialFetched: false

    function ensureInitialFetch() {
        _wantsInitialFetch = true
        if (stateLoaded && !_initialFetched && !loading && posts.length === 0) {
            _initialFetched = true
            makeRequest(currentTags, currentPage)
        }
    }

    function openWithProvider(provider) {
        var target = (provider && providers[provider]) ? provider : ""
        if (!stateLoaded) {
            if (target !== "") _pendingProvider = target
            _wantsInitialFetch = true
            return
        }
        if (target !== "" && currentProvider !== target) {
            _initialFetched = true
            setProvider(target)
            return
        }
        if (!_initialFetched && !loading && posts.length === 0) {
            _initialFetched = true
            makeRequest(currentTags, currentPage)
        }
    }

    FileView {
        id: stateFile
        path: root.statePath
        preload: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text())
                if (typeof s.allowNsfw === "boolean") root.allowNsfw = s.allowNsfw
                if (typeof s.provider === "string" && providers[s.provider]) {
                    if (root.stateLoaded && root.currentProvider !== s.provider) {
                        root.currentProvider = s.provider
                        root.currentPage = 1
                        if (root._wantsInitialFetch) {
                            root._initialFetched = true
                            makeRequest("", 1)
                        }
                        return
                    } else if (!root.stateLoaded) {
                        root.currentProvider = s.provider
                    }
                }
            } catch (e) { /* archivo vacío o corrupto: ignorar */ }
            if (!root.stateLoaded) {
                if (root._pendingProvider !== "" && providers[root._pendingProvider]) {
                    const pending = root._pendingProvider
                    root._pendingProvider = ""
                    root.currentProvider = pending
                    root.stateLoaded = true
                    root._persistState()
                } else {
                    root.stateLoaded = true
                }
                if (root._wantsInitialFetch) {
                    root._initialFetched = true
                    makeRequest("", 1)
                }
            }
        }
        onLoadFailed: function(error) {
            if (!root.stateLoaded) {
                const hadPending = root._pendingProvider !== "" && providers[root._pendingProvider]
                if (hadPending) {
                    root.currentProvider = root._pendingProvider
                    root._pendingProvider = ""
                }
                root.stateLoaded = true
                if (hadPending) root._persistState()
                if (root._wantsInitialFetch) {
                    root._initialFetched = true
                    makeRequest("", 1)
                }
            }
        }
    }

    function setProvider(providerName) {
        if (!providerName || !providers[providerName]) return
        if (currentProvider === providerName) return
        currentProvider = providerName
        currentPage = 1
        makeRequest("", 1)
    }

    function _persistState() {
        const payload = JSON.stringify({ allowNsfw: root.allowNsfw, provider: root.currentProvider })
        // Escape single quotes for shell single-quote string.
        const escaped = payload.replace(/'/g, "'\\''")
        persistProc.command = ["sh", "-c",
            "mkdir -p \"$(dirname '" + statePath + "')\" && " +
            "printf '%s' '" + escaped + "' > '" + statePath + "'"]
        persistProc.running = true
    }

    Process {
        id: persistProc
        running: false
    }

    onAllowNsfwChanged:       if (stateLoaded) _persistState()
    onCurrentProviderChanged: if (stateLoaded) _persistState()

    // ── Construcción de URLs ──────────────────────────────────────────────────
    function _postsUrl(tagsStr, page) {
        const p = providers[currentProvider]
        const type = p.type || "moebooru"
        let tags = tagsStr.trim()

        if (type === "wallhaven") {
            let purity = allowNsfw ? "110" : "100"
            let url = p.postUrl + "?page=" + page + "&purity=" + purity
            if (tags !== "") {
                url += "&q=" + encodeURIComponent(tags)
            }
            return url
        } else if (type === "gelbooru") {
            if (!allowNsfw && currentProvider !== "safebooru") {
                tags = (tags + " rating:safe").trim()
            }
            let pid = page - 1
            return p.postUrl
                 + "&tags=" + encodeURIComponent(tags)
                 + "&limit=" + limit
                 + "&pid=" + pid
        } else if (type === "danbooru") {
            if (!allowNsfw) {
                tags = (tags + " rating:safe").trim()
            }
            return p.postUrl
                 + "?tags=" + encodeURIComponent(tags)
                 + "&limit=" + limit
                 + "&page=" + page
        } else { // moebooru
            if (!allowNsfw) {
                tags = (tags + " rating:safe").trim()
            }
            return p.postUrl
                 + "?tags=" + encodeURIComponent(tags)
                 + "&limit=" + limit
                 + "&page=" + page
        }
    }

    function _tagUrl(prefix) {
        const p = providers[currentProvider]
        if (!p.tagUrl || p.tagUrl === "") return ""
        return p.tagUrl
             + "?name=" + encodeURIComponent(prefix) + "*"
             + "&order=count&limit=10"
    }

    function postPageUrl(postId) {
        return providers[currentProvider].postPage + postId
    }

    // ── Fetch principal de posts ──────────────────────────────────────────────
    function makeRequest(tagsStr, page) {
        _initialFetched = true
        currentTags = tagsStr
        currentPage = Math.max(1, page | 0)
        errorMessage = ""
        loading = true
        postsProc._buf = ""
        postsProc.command = ["curl", "-sSL", "-m", "20", "-A", "quickshell-wallpaper-searcher", _postsUrl(tagsStr, currentPage)]
        postsProc.running = true
    }

    Process {
        id: postsProc
        property string _buf: ""
        running: false
        stdout: SplitParser {
            onRead: line => { postsProc._buf += line + "\n" }
        }
        stderr: SplitParser {
            onRead: line => { /* swallow */ }
        }
        onRunningChanged: {
            if (running) return
            try {
                const txt = postsProc._buf.trim()
                if (txt === "") {
                    root.posts = []
                    root.lastPageWasEmpty = true
                    root.errorMessage = I18n.t("wallpaper_searcher.error.no_response", "Sin respuesta (¿sin red?)")
                } else {
                    const arr = JSON.parse(txt)
                    let items = []
                    if (Array.isArray(arr)) {
                        items = arr
                    } else if (arr && Array.isArray(arr.data)) {
                        items = arr.data
                    }
                    const cleaned = items.map(p => {
                        const providerType = providers[currentProvider].type || "moebooru"
                        const isWallhaven = providerType === "wallhaven"
                        const isGelbooru = providerType === "gelbooru"
                        const isDanbooru = providerType === "danbooru"

                        let fileUrl = ""
                        let previewUrl = ""
                        let sampleUrl = ""
                        let sourceUrl = ""
                        let ratingVal = "s"
                        let tagsVal = ""
                        let widthVal = 0
                        let heightVal = 0

                        if (isWallhaven) {
                            fileUrl = p.path || ""
                            previewUrl = (p.thumbs && (p.thumbs.original || p.thumbs.large || p.thumbs.small)) || ""
                            sampleUrl = fileUrl
                            sourceUrl = p.source || p.url || ""
                            ratingVal = p.purity === "sfw" ? "s" : "q"
                            tagsVal = p.category || ""
                            widthVal = p.dimension_x || 0
                            heightVal = p.dimension_y || 0
                        } else if (isGelbooru) {
                            const ensureHttps = function(url) {
                                if (!url) return ""
                                if (url.startsWith("//")) return "https:" + url
                                return url
                            }
                            fileUrl = ensureHttps(p.file_url)
                            previewUrl = ensureHttps(p.preview_url || p.sample_url || p.file_url)
                            sampleUrl = ensureHttps(p.sample_url || p.file_url)
                            sourceUrl = p.source || ""
                            ratingVal = p.rating || "s"
                            tagsVal = p.tags || ""
                            widthVal = p.width || 0
                            heightVal = p.height || 0
                        } else if (isDanbooru) {
                            fileUrl = p.file_url || p.large_file_url || ""
                            previewUrl = p.preview_file_url || p.large_file_url || p.file_url || ""
                            sampleUrl = p.large_file_url || p.file_url || ""
                            sourceUrl = p.source || ""
                            ratingVal = p.rating || "s"
                            tagsVal = p.tag_string || ""
                            widthVal = p.image_width || 0
                            heightVal = p.image_height || 0
                        } else { // moebooru
                            fileUrl = p.file_url || ""
                            previewUrl = p.preview_url || p.sample_url || p.file_url || ""
                            sampleUrl = p.sample_url || p.file_url || ""
                            sourceUrl = p.source || ""
                            ratingVal = p.rating || "s"
                            tagsVal = p.tags || ""
                            widthVal = p.width || 0
                            heightVal = p.height || 0
                        }

                        if (ratingVal === "g") ratingVal = "s"

                        return {
                            id:          p.id,
                            preview_url: previewUrl,
                            sample_url:  sampleUrl,
                            file_url:    fileUrl,
                            source:      sourceUrl,
                            rating:      ratingVal,
                            tags:        tagsVal,
                            width:       widthVal,
                            height:      heightVal,
                            is_nsfw:     isWallhaven ? (p.purity !== "sfw") : (ratingVal !== "s" && ratingVal !== "g"),
                            is_video:    /\.(mp4|webm|ogv|mov)(?:\?.*)?$/i.test(fileUrl)
                        }
                    }).filter(p => p.file_url !== "")
                    root.posts = cleaned
                    root.lastPageWasEmpty = cleaned.length === 0
                    if (cleaned.length === 0 && root.currentPage === 1) {
                        root.errorMessage = I18n.t("common.states.no_results", "Sin resultados")
                    }
                }
            } catch (e) {
                root.posts = []
                root.errorMessage = I18n.t("wallpaper_searcher.error.parse", "Error parseando respuesta")
                console.warn("BooruService parse error:", e, postsProc._buf.substring(0, 200))
            }
            root.loading = false
        }
    }

    // ── Autocompletado de tags (con debounce 210 ms) ──────────────────────────
    Timer {
        id: tagDebounce
        interval: 210
        repeat: false
        onTriggered: {
            if (root._tagPrefix.length === 0 || root.currentProvider === "wallhaven.cc") {
                root.tagSuggestions = []
                return
            }
            tagsProc._buf = ""
            tagsProc.command = ["curl", "-sSL", "-m", "8", "-A", "quickshell-wallpaper-searcher", _tagUrl(root._tagPrefix)]
            tagsProc.running = true
        }
    }

    function triggerTagSearch(prefix) {
        _tagPrefix = (prefix || "").trim().toLowerCase()
        if (_tagPrefix.length === 0) { tagSuggestions = []; return }
        tagDebounce.restart()
    }

    Process {
        id: tagsProc
        property string _buf: ""
        running: false
        stdout: SplitParser { onRead: line => { tagsProc._buf += line + "\n" } }
        stderr: SplitParser { onRead: line => { /* swallow */ } }
        onRunningChanged: {
            if (running) return
            try {
                const arr = JSON.parse(tagsProc._buf.trim() || "[]")
                root.tagSuggestions = (Array.isArray(arr) ? arr : [])
                    .map(t => ({ name: t.name, count: t.count || 0 }))
                    .filter(t => typeof t.name === "string" && t.name.length > 0)
                    .slice(0, 10)
            } catch (e) {
                root.tagSuggestions = []
            }
        }
    }

    // ── Resolver xdg-user-dir PICTURES ────────────────────────────────────────
    Process {
        id: resolveDir
        command: ["bash", "-c",
            "p=\"$(xdg-user-dir PICTURES 2>/dev/null)\"; " +
            "[ -z \"$p\" ] && p=\"$HOME/Pictures\"; " +
            "printf '%s' \"$p\""]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim()
                if (p.length > 0) root.picturesDir = p
            }
        }
    }

    // ── Descarga ──────────────────────────────────────────────────────────────
    function downloadImage(post) {
        if (!post || !post.file_url || picturesDir === "") return
        const baseDir = post.is_nsfw ? nsfwPath : sfwPath
        let fname = post.file_url.split("/").pop()
        try { fname = decodeURIComponent(fname) } catch (e) { /* keep raw */ }
        // Saneo ligero: ' y / fuera del nombre
        fname = fname.replace(/'/g, "_").replace(/\//g, "_")
        const baseCmd = "mkdir -p '" + baseDir + "' && curl -L -sS -A quickshell-wallpaper-searcher '" + post.file_url + "' -o '" + baseDir + "/" + fname + "'"
        if (WallpaperSearcherConfig.disableNotifications) {
            Quickshell.execDetached(["bash", "-c", baseCmd])
        } else {
            const titleOk = I18n.t("wallpaper_searcher.notify.downloaded_title", "Imagen descargada")
            const bodyOk = I18n.t("wallpaper_searcher.notify.downloaded_body_prefix", "Guardado") + ": " + fname
            const titleErr = I18n.t("wallpaper_searcher.notify.error_title", "Error al descargar")
            const cmd = baseCmd + " && notify-send -a 'wallpaper_searcher' '" + titleOk.replace(/'/g, "'\\''") + "' '" + bodyOk.replace(/'/g, "'\\''") + "' || notify-send -a 'wallpaper_searcher' -u critical '" + titleErr.replace(/'/g, "'\\''") + "' '" + fname.replace(/'/g, "'\\''") + "'"
            Quickshell.execDetached(["bash", "-c", cmd])
        }
    }

    // ── Procesos para descargar y aplicar Wallpaper con progreso ──────────────
    Process {
        id: notifInitProc
        property string notifId: ""
        running: false
        stdout: SplitParser {
            onRead: line => {
                notifInitProc.notifId = line.trim()
            }
        }
        onExited: (exitCode, exitStatus) => {
            root._startDownload()
        }
    }

    Process {
        id: curlProc
        property string url: ""
        property string dest: ""
        property string filename: ""
        property string titleProgress: ""
        property string titleSuccess: ""
        property string bodySuccessPrefix: ""
        property string titleError: ""
        running: false
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/([0-9]+(?:\.[0-9]+)?)%/)
                if (m) {
                    const pct = Math.round(parseFloat(m[1]))
                    root._updateProgress(pct)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root._applyWallpaper()
            } else {
                root._showError()
            }
        }
    }

    Process {
        id: wallpaperApplyProc
        running: false
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root._showSuccess()
            } else {
                root._showError()
            }
        }
    }

    function _startDownload() {
        const escapedDest = curlProc.dest.replace(/'/g, "'\\''")
        const escapedUrl = curlProc.url.replace(/'/g, "'\\''")
        const dirPath = escapedDest.substring(0, escapedDest.lastIndexOf("/"))
        
        curlProc.command = [
            "bash", "-c",
            "mkdir -p '" + dirPath + "' && curl -L -A quickshell-wallpaper-searcher --progress-bar -o '" + escapedDest + "' '" + escapedUrl + "' 2>&1 | tr '\\r' '\\n'"
        ]
        curlProc.running = true
    }

    function _updateProgress(pct) {
        if (WallpaperSearcherConfig.disableNotifications) return
        if (notifInitProc.notifId !== "") {
            Quickshell.execDetached([
                "notify-send", "-a", "wallpaper_searcher",
                "--replace-id=" + notifInitProc.notifId,
                "--urgency=normal",
                "-h", "int:value:" + pct,
                curlProc.titleProgress, pct + "%"
            ])
        }
    }

    function _applyWallpaper() {
        root._updateProgress(100)
        const shellRoot = Quickshell.shellDir ? Quickshell.shellDir.toString().replace("file://", "") : ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell")
        const wallpaperScript = shellRoot + "/scripts/wallpaper.sh"
        wallpaperApplyProc.command = [wallpaperScript, curlProc.dest]
        wallpaperApplyProc.running = true
    }

    function _showSuccess() {
        if (WallpaperSearcherConfig.disableNotifications) return
        if (notifInitProc.notifId !== "") {
            Quickshell.execDetached([
                "notify-send", "-a", "wallpaper_searcher",
                "--replace-id=" + notifInitProc.notifId,
                "--urgency=normal", "--expire-time=3000",
                "-h", "int:value:100",
                curlProc.titleSuccess,
                curlProc.bodySuccessPrefix + ": " + curlProc.filename
            ])
        }
    }

    function _showError() {
        if (WallpaperSearcherConfig.disableNotifications) return
        if (notifInitProc.notifId !== "") {
            Quickshell.execDetached([
                "notify-send", "-a", "wallpaper_searcher",
                "--replace-id=" + notifInitProc.notifId,
                "-u", "critical",
                curlProc.titleError, curlProc.filename
            ])
        } else {
            Quickshell.execDetached([
                "notify-send", "-a", "wallpaper_searcher",
                "-u", "critical",
                curlProc.titleError, curlProc.filename
            ])
        }
    }

    function downloadAndSetWallpaper(post) {
        if (!post || !post.file_url || picturesDir === "") return
        if (curlProc.running || notifInitProc.running || wallpaperApplyProc.running) return
        
        const baseDir = post.is_nsfw ? nsfwPath : sfwPath
        let fname = post.file_url.split("/").pop()
        try { fname = decodeURIComponent(fname) } catch (e) { /* keep raw */ }
        fname = fname.replace(/'/g, "_").replace(/\//g, "_")
        const fullPath = baseDir + "/" + fname

        curlProc.url = post.file_url
        curlProc.dest = fullPath
        curlProc.filename = fname
        curlProc.titleProgress = I18n.t("wallpaper_searcher.notify.wallpaper_progress", "Descargando y aplicando fondo de pantalla...")
        curlProc.titleSuccess = I18n.t("wallpaper_searcher.notify.wallpaper_title", "Fondo de pantalla aplicado")
        curlProc.bodySuccessPrefix = I18n.t("wallpaper_searcher.notify.downloaded_body_prefix", "Guardado")
        curlProc.titleError = I18n.t("wallpaper_searcher.notify.error_title", "Error al descargar")

        if (WallpaperSearcherConfig.disableNotifications) {
            root._startDownload()
            return
        }
        notifInitProc.notifId = ""
        notifInitProc.command = [
            "notify-send", "-a", "wallpaper_searcher", "--print-id", "--urgency=normal",
            "-h", "int:value:0", curlProc.titleProgress, "0%"
        ]
        notifInitProc.running = true
    }

    // ── Lanzar primera carga al iniciar ───────────────────────────────────────
    // Se realiza a través de stateFile (onLoaded/onLoadFailed) para garantizar que se respeten los valores persistidos.

    function resolveConfiguredPath(path, fallbackSubdir) {
        if (!path || path.trim() === "") {
            return picturesDir !== "" ? (picturesDir + fallbackSubdir) : "";
        }
        var p = path.trim();
        var home = Quickshell.env("HOME") || "";
        if (p === "~") return home;
        if (p.startsWith("~/")) {
            p = home + p.substring(1);
        }
        p = p.replace(/\$HOME/g, home).replace(/\$\{HOME\}/g, home);
        var pictures = picturesDir !== "" ? picturesDir : (home + "/Pictures");
        p = p.replace(/\$XDG_PICTURES_DIR/g, pictures).replace(/\$\{XDG_PICTURES_DIR\}/g, pictures);
        return p;
    }

    Component.onCompleted: {
        legacyDiskCleanupProc.running = true
        root.requestCachePrune()
    }

    Component.onDestruction: {
        legacyDiskCleanupProc.running = false
        cachePruneProc.running = false
        postsProc.running = false
        tagsProc.running = false
        resolveDir.running = false
        persistProc.running = false
        notifInitProc.running = false
        curlProc.running = false
        wallpaperApplyProc.running = false
    }
}
