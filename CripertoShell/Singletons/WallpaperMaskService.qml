// WallpaperMaskService.qml — Servicio de inferencia y caché de máscaras de fondo
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    readonly property string runnerScript: ConfigIO.shellDir + "/scripts/rembg/rembg_runner.py"

    readonly property var availableModels: ["birefnet-general", "isnet-anime", "isnet-general-use", "u2net"]
    readonly property string defaultModel: "birefnet-general"
    readonly property real defaultChoke: 1.5

    readonly property int maxCachedEntries: 80
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/qs-wallpaper/masks"

    // Mapeo en memoria de clave (path:model:invert:choke) -> ruta absoluta de la máscara PNG/WebP
    property var maskCache: ({})

    // Orden LRU de claves en maskCache (índice 0 = más antiguo, final = más reciente)
    property var _lruOrder: []

    // Mapeo en memoria de maskPath -> array de 288 uint32s (cuadrícula de ocupación de 128x72)
    property var maskGrids: ({})
    property int gridVersion: 0

    // Mapeo en memoria de wallpaperPath -> nombre de modelo preferido ("isnet-anime", "birefnet-general", etc.)
    property var wallpaperModels: ({})

    // Contador reactivo: se incrementa cada vez que maskCache se actualiza.
    // Los bindings de QML que referencian cacheVersion se re-evalúan automáticamente,
    // forzando que getMaskPath() devuelva la ruta actualizada en LockSurface y otros consumidores.
    property int cacheVersion: 0

    readonly property string indexPath: cacheDir + "/index.json"

    property bool isIndexReady: false
    property var _pendingRequests: []

    property bool _indexLoaded: false
    property bool _initialPruneScheduled: false

    function _imagePathFromKey(key) {
        if (!key) return ""
        var parts = key.split(":")
        if (parts.length < 4) return ""
        return parts.slice(0, parts.length - 3).join(":")
    }

    function _touchLru(key) {
        if (!key) return
        var len = _lruOrder.length
        if (len > 0 && _lruOrder[len - 1] === key) return
        var idx = _lruOrder.indexOf(key)
        if (idx !== -1) _lruOrder.splice(idx, 1)
        _lruOrder.push(key)
    }

    function _mergeAndEvictLru(cacheObj, gridsObj, modelsObj, lruList) {
        var nc = Object.assign({}, cacheObj || {})
        var ng = Object.assign({}, gridsObj || {})
        var nm = Object.assign({}, modelsObj || {})

        var order = []
        var seen = ({})
        var srcOrder = Array.isArray(lruList) ? lruList : _lruOrder
        for (var i = 0; i < srcOrder.length; i++) {
            var k = srcOrder[i]
            if (k && nc[k] && !seen[k]) {
                seen[k] = true
                order.push(k)
            }
        }
        for (var ck in nc) {
            if (nc[ck] && !seen[ck]) {
                seen[ck] = true
                order.push(ck)
            }
        }

        var evicted = false
        while (order.length > root.maxCachedEntries) {
            var oldKey = order.shift()
            delete nc[oldKey]
            evicted = true
        }

        // Mantener maskGrids acotado a las máscaras referenciadas por maskCache
        var activeMasks = ({})
        var activeImages = ({})
        for (var ak in nc) {
            if (nc[ak]) {
                activeMasks[nc[ak]] = true
            }
            var imgP = _imagePathFromKey(ak)
            if (imgP) activeImages[imgP] = true
        }

        var gridsChanged = false
        for (var gp in ng) {
            if (!activeMasks[gp]) {
                delete ng[gp]
                gridsChanged = true
            }
        }

        // Acotar wallpaperModels a maxCachedEntries priorizando imágenes activas
        var modelKeys = Object.keys(nm)
        if (modelKeys.length > root.maxCachedEntries) {
            var keptModels = ({})
            var keptCount = 0
            for (var mi = 0; mi < modelKeys.length && keptCount < root.maxCachedEntries; mi++) {
                var mp = modelKeys[mi]
                if (activeImages[mp]) {
                    keptModels[mp] = nm[mp]
                    keptCount++
                }
            }
            for (var mj = modelKeys.length - 1; mj >= 0 && keptCount < root.maxCachedEntries; mj--) {
                var mp2 = modelKeys[mj]
                if (!keptModels[mp2]) {
                    keptModels[mp2] = nm[mp2]
                    keptCount++
                }
            }
            nm = keptModels
            evicted = true
        }

        _lruOrder = order
        return {
            cache: nc,
            grids: ng,
            models: nm,
            evicted: evicted,
            gridsChanged: gridsChanged
        }
    }

    function _ensureIndexLoaded() {
        if (_indexLoaded) return
        _indexLoaded = true
        _loadIndexSync()
    }

    Component.onCompleted: {
        _ensureIndexLoaded()
    }

    function _loadIndexSync() {
        try {
            var txt = maskIndexFile ? maskIndexFile.text() : ""
            if (txt && txt.trim() !== "") {
                var data = JSON.parse(txt)
                if (data) {
                    var merged = _mergeAndEvictLru(
                        Object.assign({}, root.maskCache, data.cache || {}),
                        Object.assign({}, root.maskGrids, data.grids || {}),
                        Object.assign({}, root.wallpaperModels, data.wallpaperModels || {}),
                        Array.isArray(data.lru) ? data.lru : root._lruOrder
                    )
                    root.maskCache = merged.cache
                    root.maskGrids = merged.grids
                    root.wallpaperModels = merged.models
                    if (data.cache || merged.evicted) root.cacheVersion++
                    if (data.grids || merged.gridsChanged) root.gridVersion++
                }
            }
        } catch(e) {
            // Ignorar
        }
    }

    function _writeIndexNow() {
        try {
            var obj = {
                cache: root.maskCache,
                grids: root.maskGrids,
                wallpaperModels: root.wallpaperModels,
                lru: root._lruOrder
            }
            maskIndexFile.setText(JSON.stringify(obj, null, 2))
        } catch(e) {
            console.warn("[WallpaperMaskService] Error guardando index.json:", e)
        }
    }

    function _saveIndexDebounced() {
        saveIndexTimer.restart()
    }

    Timer {
        id: saveIndexTimer
        interval: 200
        repeat: false
        onTriggered: root._writeIndexNow()
    }

    FileView {
        id: maskIndexFile
        path: root.indexPath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var txt = text()
            if (txt && txt.trim() !== "") {
                try {
                    var data = JSON.parse(txt)
                    if (data) {
                        var nc = Object.assign({}, root.maskCache)
                        var updated = false
                        if (data.cache) {
                            for (var k in data.cache) {
                                if (!nc[k]) {
                                    nc[k] = data.cache[k]
                                    updated = true
                                }
                            }
                        }
                        var ng = Object.assign({}, root.maskGrids)
                        var gUpdated = false
                        if (data.grids) {
                            for (var gp in data.grids) {
                                if (!ng[gp]) {
                                    ng[gp] = data.grids[gp]
                                    gUpdated = true
                                }
                            }
                        }
                        var modelsChanged = false
                        var nm = Object.assign({}, root.wallpaperModels)
                        if (data.wallpaperModels) {
                            for (var mk in data.wallpaperModels) {
                                if (nm[mk] !== data.wallpaperModels[mk]) {
                                    nm[mk] = data.wallpaperModels[mk]
                                    modelsChanged = true
                                }
                            }
                        }
                        var merged = root._mergeAndEvictLru(
                            nc,
                            ng,
                            nm,
                            Array.isArray(data.lru) ? data.lru : root._lruOrder
                        )
                        if (updated || merged.evicted || modelsChanged) {
                            root.maskCache = merged.cache
                            root.cacheVersion++
                        }
                        if (gUpdated || merged.gridsChanged) {
                            root.maskGrids = merged.grids
                            root.gridVersion++
                        }
                        root.wallpaperModels = merged.models
                        if (merged.evicted || merged.gridsChanged) {
                            root._saveIndexDebounced()
                        }
                    }
                } catch(e) {
                    console.warn("[WallpaperMaskService] Error parseando index.json:", e)
                }
            }
            root.isIndexReady = true
            root._flushPendingRequests()
            if (!root._initialPruneScheduled) {
                root._initialPruneScheduled = true
                pruneDiskTimer.restart()
            }
        }
        onLoadFailed: function(error) {
            root.isIndexReady = true
            root._flushPendingRequests()
        }
    }

    function _flushPendingRequests() {
        if (_pendingRequests.length === 0) return
        var pending = _pendingRequests.slice()
        _pendingRequests = []
        for (var i = 0; i < pending.length; i++) {
            var req = pending[i]
            if (!req.force && root.maskCache[req.key]) {
                console.log("[WallpaperMaskService] ✓ Ya en caché (skip diferido):", root.maskCache[req.key])
                continue
            }
            requestGeneration(req.imagePath, req.model, req.invert, req.force, req.choke)
        }
    }

    function registerMaskGrid(maskPath, gridInts) {
        if (!maskPath || !gridInts || !Array.isArray(gridInts)) return
        var ng = Object.assign({}, maskGrids)
        ng[maskPath] = gridInts
        if (Object.keys(ng).length > root.maxCachedEntries) {
            var merged = _mergeAndEvictLru(root.maskCache, ng, root.wallpaperModels, root._lruOrder)
            ng = merged.grids
        }
        maskGrids = ng
        gridVersion++
        root._saveIndexDebounced()
    }

    // Calcula el porcentaje de oclusión [0.0 - 1.0] que el sujeto ejerce sobre un rectángulo UV dado
    function getOcclusionRatio(maskPath, u0, v0, u1, v1) {
        var _gv = gridVersion
        if (!maskPath) return 0.0
        var grid = maskGrids[maskPath]
        if (!grid || !Array.isArray(grid) || grid.length < 288) return 0.0

        var minU = Math.min(u0, u1)
        var maxU = Math.max(u0, u1)
        var minV = Math.min(v0, v1)
        var maxV = Math.max(v0, v1)

        var col0 = Math.max(0, Math.min(127, Math.floor(minU * 128)))
        var col1 = Math.max(col0, Math.min(127, Math.ceil(maxU * 128) - 1))
        var row0 = Math.max(0, Math.min(71, Math.floor(minV * 72)))
        var row1 = Math.max(row0, Math.min(71, Math.ceil(maxV * 72) - 1))

        var total = (col1 - col0 + 1) * (row1 - row0 + 1)
        if (total <= 0) return 0.0

        var occluded = 0
        var chunksPerRow = 4
        for (var r = row0; r <= row1; r++) {
            var rOffset = r * chunksPerRow
            for (var c = col0; c <= col1; c++) {
                var chunk = grid[rOffset + (c >> 5)]
                if ((chunk & (1 << (c & 31))) !== 0) {
                    occluded++
                }
            }
        }
        return occluded / total
    }

    // Estado del proceso de inferencia (local + externo vía archivo runtime)
    readonly property string progressFilePath: {
        var rt = Quickshell.env("XDG_RUNTIME_DIR")
        if (rt && rt.trim() !== "") return rt.trim() + "/qs_rembg_progress.json"
        var user = Quickshell.env("USER") || "user"
        return "/dev/shm/qs_rembg_progress_" + user + ".json"
    }

    property bool externalGenerating: false
    readonly property bool isGenerating: genProc.running || hashProc.running || externalGenerating
    property int generationPercent: -1
    property string generationStatus: "idle" // "idle" | "hashing" | "generating" | "success" | "cancelled" | "failed"
    property string generationTitle: ""
    property string generationBody: ""
    property string generationImage: ""
    property string generationFilename: ""
    property string generationMonitor: ""
    property string generationModel: ""
    property int generationPid: 0
    property string currentGeneratingKey: ""
    property string lastError: ""

    property int _progressObserverCount: 0
    property int _watcherFailures: 0

    function _basename(path) {
        if (!path) return ""
        var s = String(path)
        var idx = s.lastIndexOf("/")
        return idx >= 0 ? s.substring(idx + 1) : s
    }

    function _formatLocalBody(filename, screenName) {
        var mons = (typeof Quickshell !== "undefined" && Quickshell.screens) ? Quickshell.screens : []
        if (mons.length > 1 && screenName && screenName !== "") {
            return I18n.t("wallpaper.mask.generating_body_monitor", "Se está generando la máscara de recorte para %1 (Monitor %2)")
                .replace("%1", filename || "")
                .replace("%2", screenName)
        }
        return I18n.t("wallpaper.mask.generating_body", "Se está generando la máscara de recorte para %1")
            .replace("%1", filename || "")
    }

    function _resetProgressState() {
        externalGenerating = false
        generationPercent = -1
        generationStatus = "idle"
        generationTitle = ""
        generationBody = ""
        generationImage = ""
        generationFilename = ""
        generationMonitor = ""
        generationModel = ""
        generationPid = 0
    }

    function _applyProgressPayload(pObj, isExternal) {
        if (!pObj || typeof pObj !== "object") return
        var st = String(pObj.status || "")
        if (st === "generating") {
            if (isExternal && !genProc.running) {
                externalGenerating = true
            }
            generationStatus = "generating"
            if (pObj.progress !== undefined && pObj.progress !== null && !isNaN(Number(pObj.progress))) {
                generationPercent = Math.max(0, Math.min(100, Math.round(Number(pObj.progress))))
            }
            if (pObj.title) generationTitle = String(pObj.title)
            if (pObj.body) generationBody = String(pObj.body)
            if (pObj.image) generationImage = String(pObj.image)
            if (pObj.filename) generationFilename = String(pObj.filename)
            if (pObj.monitor !== undefined) generationMonitor = String(pObj.monitor || "")
            if (pObj.model || pObj.effective_model) generationModel = String(pObj.model || pObj.effective_model)
            if (pObj.pid) generationPid = parseInt(pObj.pid, 10) || 0
        } else if (st === "success") {
            var wasActive = externalGenerating || genProc.running
            externalGenerating = false
            generationPid = 0
            if (wasActive) {
                generationStatus = "success"
                generationPercent = 100
                if (pObj.title) generationTitle = String(pObj.title)
                if (pObj.body) generationBody = String(pObj.body)
                if (!genProc.running) {
                    maskIndexFile.reload()
                    if (!root.isGenerating) {
                        clearFinishedTimer.restart()
                    }
                }
            }
        } else if (st === "cancelled") {
            var wasRun = externalGenerating || genProc.running
            externalGenerating = false
            generationPid = 0
            if (wasRun) {
                generationStatus = "cancelled"
                generationPercent = -1
                if (!genProc.running) {
                    root._resetProgressState()
                }
            }
        } else if (st === "failed") {
            var wasRunFail = externalGenerating || genProc.running
            externalGenerating = false
            generationPid = 0
            if (wasRunFail) {
                generationStatus = "failed"
                generationPercent = -1
                if (pObj.error) root.lastError = String(pObj.error)
            }
        }
    }

    function acquireProgressWatch() {
        _progressObserverCount++
        if (_progressObserverCount === 1) {
            _watcherFailures = 0
            _syncProgressWatcher()
            readExternalProgress()
        }
    }

    function releaseProgressWatch() {
        if (_progressObserverCount > 0) _progressObserverCount--
        if (_progressObserverCount === 0) {
            _syncProgressWatcher()
            if (!genProc.running && !hashProc.running) {
                externalGenerating = false
            }
        }
    }

    function _syncProgressWatcher() {
        var want = _progressObserverCount > 0
        if (want && !progressWatcherProc.running && _watcherFailures <= 3) {
            progressWatcherProc.running = true
        } else if (!want && progressWatcherProc.running) {
            progressWatcherProc.running = false
            progressWatcherRestartTimer.stop()
        }
    }

    function readExternalProgress() {
        if (progressReadProc.running) {
            progressReadProc._retrigger = true
            return
        }
        progressReadProc.running = true
    }

    Timer {
        id: clearFinishedTimer
        interval: 900
        repeat: false
        onTriggered: {
            if (!root.isGenerating && root.generationStatus === "success") {
                root._resetProgressState()
            }
        }
    }

    Timer {
        id: progressWatcherRestartTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (root._progressObserverCount > 0 && root._watcherFailures <= 3) {
                progressWatcherProc.running = true
            }
        }
    }

    Process {
        id: progressWatcherProc
        command: [
            "sh", "-c",
            "d=$(dirname \"$1\"); mkdir -p \"$d\" 2>/dev/null; " +
            "exec inotifywait -m -q -e close_write,moved_to,create,delete --include 'qs_rembg_progress.*\\.json$' \"$d\" 2>/dev/null",
            "_",
            root.progressFilePath
        ]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                root.readExternalProgress()
            }
        }
        onExited: (code, status) => {
            if (root._progressObserverCount <= 0) return
            if (code === 127 || code === 126) {
                root._watcherFailures = 99
                if (typeof DependencyService !== "undefined") {
                    DependencyService.reportMissing("inotifywait", "Wallpaper Mask Progress")
                }
                return
            }
            root._watcherFailures++
            if (root._watcherFailures <= 3) {
                progressWatcherRestartTimer.start()
            }
        }
    }

    Process {
        id: progressReadProc
        property bool _retrigger: false
        property string _lineBuf: ""
        command: [
            "sh", "-c",
            "p=\"$1\"; [ -f \"$p\" ] || { printf '0\\t{}\\n'; exit 0; }; " +
            "raw=$(cat \"$p\" 2>/dev/null || true); [ -n \"$raw\" ] || { printf '0\\t{}\\n'; exit 0; }; " +
            "pid=$(printf '%s' \"$raw\" | sed -n 's/.*\"pid\":[[:space:]]*\\([0-9][0-9]*\\).*/\\1/p'); " +
            "alive=0; " +
            "if [ -n \"$pid\" ] && kill -0 \"$pid\" 2>/dev/null; then " +
            "  if tr '\\0' ' ' < \"/proc/$pid/cmdline\" 2>/dev/null | grep -q \"rembg_runner\"; then alive=1; fi; " +
            "fi; " +
            "printf '%s\\t%s\\n' \"$alive\" \"$raw\"",
            "_",
            root.progressFilePath
        ]
        running: false
        onStarted: progressReadProc._lineBuf = ""
        stdout: SplitParser {
            onRead: (line) => {
                progressReadProc._lineBuf = line
            }
        }
        onExited: (code, status) => {
            var line = progressReadProc._lineBuf
            progressReadProc._lineBuf = ""
            if (code === 0 && line && !genProc.running && !hashProc.running) {
                var tabIdx = line.indexOf("\t")
                if (tabIdx > 0) {
                    var alive = (line.substring(0, tabIdx).trim() === "1")
                    var rawJson = line.substring(tabIdx + 1).trim()
                    if (rawJson && rawJson !== "{}") {
                        try {
                            var pObj = JSON.parse(rawJson)
                            if (pObj.status === "generating") {
                                if (alive) {
                                    root._applyProgressPayload(pObj, true)
                                } else {
                                    root._resetProgressState()
                                }
                            } else {
                                root._applyProgressPayload(pObj, true)
                            }
                        } catch(e) {}
                    }
                }
            }
            if (progressReadProc._retrigger) {
                progressReadProc._retrigger = false
                if (root._progressObserverCount > 0) {
                    progressReadProc.running = true
                }
            }
        }
    }

    // Cola de solicitudes pendientes
    property var _queue: []

    signal maskReady(string imagePath, string model, bool invert, string maskPath)
    signal maskFailed(string imagePath, string model, string error)

    function getModelLabel(model) {
        if (model === "birefnet-general") return I18n.t("wallpaper.mask.model_birefnet_recommended", "BiRefNet Ultra HD (Recomendado)")
        if (model === "isnet-anime") return I18n.t("wallpaper.mask.model_isnet_anime", "Anime / Ilustración (ISNet HD)")
        if (model === "isnet-general-use") return I18n.t("wallpaper.mask.model_isnet_general", "General / Personas HD (ISNet)")
        if (model === "u2net") return I18n.t("wallpaper.mask.model_u2net", "U2Net Clásico (Suavizado)")
        return I18n.t("wallpaper.mask.model_birefnet_default", "BiRefNet Ultra HD")
    }

    function cleanPath(rawPath) {
        if (!rawPath) return ""
        var p = ("" + rawPath).trim()
        if (p.indexOf("file://") === 0) p = p.substring(7)
        return p
    }

    // Asocia y persiste un modelo de IA preferido para un wallpaper específico
    function setWallpaperModel(imgPath, modelName) {
        var p = cleanPath(imgPath)
        if (!p || !modelName) return
        var nm = Object.assign({}, wallpaperModels)
        nm[p] = modelName
        wallpaperModels = nm
        cacheVersion++
        saveIndexTimer.stop()
        _writeIndexNow()
        var cachedMask = getMaskPath(p, modelName, false, defaultChoke)
        if (cachedMask !== "") {
            _syncMonitorMaskCache(p, cachedMask)
        }
        console.log("[WallpaperMaskService] Modelo asociado para wallpaper:", p, "->", modelName)
    }

    // Obtiene el modelo preferido para un wallpaper específico de forma inteligente (sin default rígido)
    function getEffectiveModelForWallpaper(imgPath, fallbackModel) {
        _ensureIndexLoaded()
        var _v = cacheVersion
        var p = cleanPath(imgPath)
        if (!p) return fallbackModel || defaultModel

        // 1. Modelo asignado explícitamente a este wallpaper
        if (wallpaperModels && wallpaperModels[p]) {
            return wallpaperModels[p]
        }

        // 2. Si el wallpaper ya tiene alguna máscara generada en maskCache, usar ese modelo
        for (var k in maskCache) {
            var kImg = _imagePathFromKey(k)
            if (kImg === p) {
                var parts = k.split(":")
                var kModel = parts.length >= 4 ? parts[parts.length - 3] : ""
                if (kModel && kModel !== "") {
                    return kModel
                }
            }
        }

        // 3. Auto-detección inteligente: si es dibujo/anime/ilustración, usar isnet-anime
        var lower = p.toLowerCase()
        if (lower.indexOf("anime") !== -1 ||
            lower.indexOf("konachan") !== -1 ||
            lower.indexOf("yande.re") !== -1 ||
            lower.indexOf("danbooru") !== -1 ||
            lower.indexOf("pixiv") !== -1 ||
            lower.indexOf("manga") !== -1 ||
            lower.indexOf("draw") !== -1 ||
            lower.indexOf("illustration") !== -1) {
            return "isnet-anime"
        }

        // 4. Fallback estándar si no hay coincidencia
        return fallbackModel || defaultModel
    }

    function makeKey(imgPath, model, invert, choke) {
        var p = cleanPath(imgPath)
        var m = model || defaultModel
        if (m === "silueta") m = defaultModel
        var inv = invert ? 1 : 0
        var c = (choke !== undefined && choke !== null) ? Number(choke).toFixed(1) : Number(defaultChoke).toFixed(1)
        return p + ":" + m + ":" + inv + ":" + c
    }

    // Consulta PURA sin efectos secundarios para evitar bucles de bindings en QML.
    // Toca `cacheVersion` para que los bindings se re-evalúen al completarse la generación.
    function getMaskPath(imgPath, model, invert, choke) {
        _ensureIndexLoaded()
        var _v = cacheVersion // Dependencia reactiva para re-evaluación automática
        var p = cleanPath(imgPath)
        if (!p || (typeof WallpaperConfig !== "undefined" && WallpaperConfig.isVideoFile(p))) return ""
        var m = model || defaultModel
        if (m === "silueta") m = defaultModel
        var inv = invert ? true : false
        var c = (choke !== undefined && choke !== null) ? choke : defaultChoke
        var key = makeKey(p, m, inv, c)

        return maskCache[key] || ""
    }

    // Solicitud imperativa de verificación / generación
    function ensureMask(imgPath, model, invert, choke, screenName) {
        _ensureIndexLoaded()
        var p = cleanPath(imgPath)
        if (!p || (typeof WallpaperConfig !== "undefined" && WallpaperConfig.isVideoFile(p))) return
        var m = model || defaultModel
        if (m === "silueta") m = defaultModel
        var inv = invert ? true : false
        var c = (choke !== undefined && choke !== null) ? choke : defaultChoke
        var key = makeKey(p, m, inv, c)

        if (maskCache[key] && maskCache[key] !== "") {
            _touchLru(key)
            return
        }
        requestGeneration(p, m, inv, false, c, screenName)
    }

    function cancelGeneration() {
        _queue = []
        if (genProc.running) {
            console.log("[WallpaperMaskService] Cancelando inferencia actual...")
            genProc.running = false
        } else if (root.externalGenerating && root.generationPid > 0) {
            var targetPid = root.generationPid
            console.log("[WallpaperMaskService] Cancelando inferencia externa PID:", targetPid)
            Quickshell.execDetached([
                "sh", "-c",
                "p=\"$1\"; [ -n \"$p\" ] && tr '\\0' ' ' < \"/proc/$p/cmdline\" 2>/dev/null | grep -q \"rembg_runner\" && kill -TERM \"$p\"",
                "_",
                String(targetPid)
            ])
        }
    }

    function requestGeneration(imgPath, model, invert, force, choke, screenName) {
        _ensureIndexLoaded()
        var p = cleanPath(imgPath)
        if (!p || (typeof WallpaperConfig !== "undefined" && WallpaperConfig.isVideoFile(p))) return
        var m = model || defaultModel
        if (m === "silueta") m = defaultModel
        var inv = invert ? true : false
        var c = (choke !== undefined && choke !== null) ? choke : defaultChoke
        var key = makeKey(p, m, inv, c)

        console.log("[WallpaperMaskService] requestGeneration →",
            "image:", p,
            "model:", m,
            "invert:", inv,
            "choke:", c,
            "force:", force,
            "screen:", screenName || "none",
            "key:", key)

        if (!force && maskCache[key]) {
            _touchLru(key)
            console.log("[WallpaperMaskService] ✓ Ya en caché (skip):", maskCache[key])
            return
        }

        var req = {
            imagePath: p,
            model: m,
            invert: inv,
            choke: c,
            force: force ? true : false,
            screenName: screenName || "",
            key: key
        }

        if (!root.isIndexReady && !force) {
            console.log("[WallpaperMaskService] ⏳ Esperando carga de index.json para:", key)
            for (var pIdx = 0; pIdx < _pendingRequests.length; pIdx++) {
                if (_pendingRequests[pIdx].key === key) return
            }
            var pendingCopy = _pendingRequests.slice()
            pendingCopy.push(req)
            _pendingRequests = pendingCopy
            return
        }

        if (genProc.running || hashProc.running) {
            // Evitar duplicados en cola
            for (var i = 0; i < _queue.length; i++) {
                if (_queue[i].key === key) {
                    if (force) _queue[i].force = true
                    console.log("[WallpaperMaskService] ⏳ Duplicado en cola, ignorando:", key)
                    return
                }
            }
            var nq = _queue.slice()
            nq.push(req)
            _queue = nq
            console.log("[WallpaperMaskService] ⏳ Encolado (pos", _queue.length + "):", p)
            return
        }

        _startTask(req)
    }

    property var _currentTask: null

    function _startTask(task) {
        _currentTask = task
        currentGeneratingKey = task.key
        clearFinishedTimer.stop()
        generationStatus = "hashing"
        generationPercent = -1
        generationImage = task.imagePath
        generationFilename = _basename(task.imagePath)
        generationMonitor = task.screenName || ""
        generationModel = task.model
        generationTitle = I18n.t("wallpaper.mask.generating_title", "Generando máscara de recorte")
        generationBody = _formatLocalBody(generationFilename, generationMonitor)
        console.log("[WallpaperMaskService] ▶ Iniciando tarea:",
            "image:", task.imagePath,
            "model:", task.model,
            "force:", task.force,
            "cola restante:", _queue.length)

        // Primero ejecutar --hash-only de forma rápida para ver si ya existe en disco
        if (!task.force) {
            var hashCmd = [
                "python3", "-B",
                runnerScript,
                "--image", task.imagePath,
                "--model", task.model,
                "--choke", "" + task.choke,
                "--hash-only"
            ]
            if (task.invert) hashCmd.push("--invert")
            console.log("[WallpaperMaskService] 🔎 Hash check:", hashCmd.join(" "))
            hashProc.command = hashCmd
            hashProc.running = false
            hashProc.running = true
        } else {
            _runFullInference(task)
        }
    }

    function _runFullInference(task) {
        generationStatus = "generating"
        if (generationPercent < 0) generationPercent = 0
        var cmd = [
            "nice", "-n", "15",
            "python3", "-B",
            runnerScript,
            "--image", task.imagePath,
            "--model", task.model,
            "--choke", "" + task.choke,
            "--progress-stderr"
        ]
        if (task.screenName) cmd.push("--monitor", task.screenName)
        if (task.invert) cmd.push("--invert")
        if (task.force) cmd.push("--force")

        console.log("[WallpaperMaskService] 🧠 Inferencia rembg:", cmd.join(" "))
        genProc.command = cmd
        genProc.running = false
        genProc.running = true
    }

    function _processNextQueue() {
        _currentTask = null
        currentGeneratingKey = ""
        if (_queue.length > 0) {
            var nextTask = _queue[0]
            var nq = _queue.slice(1)
            _queue = nq
            _startTask(nextTask)
        } else if (!externalGenerating) {
            _resetProgressState()
        }
    }

    function _commitMaskResult(task, maskPath, gridInts) {
        var newCache = Object.assign({}, root.maskCache)
        newCache[task.key] = maskPath
        root._touchLru(task.key)
        var merged = root._mergeAndEvictLru(newCache, root.maskGrids, root.wallpaperModels, root._lruOrder)
        root.maskCache = merged.cache
        root.cacheVersion++
        if (merged.gridsChanged) {
            root.maskGrids = merged.grids
            root.gridVersion++
        }
        if (merged.evicted) {
            root.wallpaperModels = merged.models
            pruneDiskTimer.restart()
        }
        root._saveIndexDebounced()
        if (gridInts && gridInts.length > 0) {
            root.registerMaskGrid(maskPath, gridInts)
        }
        root._syncMonitorMaskCache(task.imagePath, maskPath)
        root.maskReady(task.imagePath, task.model, task.invert, maskPath)
    }

    // Proceso 1: Comprobación ultra-rápida de hash y existencia en disco
    Process {
        id: hashProc
        property string outBuffer: ""

        stdout: SplitParser {
            onRead: (line) => {
                hashProc.outBuffer += line + "\n"
            }
        }

        onExited: (code, status) => {
            var txt = hashProc.outBuffer.trim()
            hashProc.outBuffer = ""
            if (code === 0 && root._currentTask) {
                try {
                    var data = JSON.parse(txt)
                    if (data.status === "success" && data.exists && data.mask_path) {
                        // ¡Ya existe en disco! Registrar y notificar sin inferencia
                        console.log("[WallpaperMaskService] ✓ Hash check: máscara encontrada en disco:",
                            data.mask_path, "para:", root._currentTask.imagePath)
                        root._commitMaskResult(root._currentTask, data.mask_path, data.grid_ints)
                        root._processNextQueue()
                        return
                    } else {
                        console.log("[WallpaperMaskService] ✗ Hash check: no existe en disco, lanzando inferencia para:", root._currentTask.imagePath)
                    }
                } catch (e) {
                    console.warn("[WallpaperMaskService] Hash check JSON parse error:", e)
                }
            }

            // Si no existe o falló el check, proceder con inferencia rembg completa
            if (root._currentTask) {
                root._runFullInference(root._currentTask)
            } else {
                root._processNextQueue()
            }
        }
    }

    // Proceso 2: Inferencia de IA rembg en segundo plano
    Process {
        id: genProc
        property string outBuffer: ""

        stdout: SplitParser {
            onRead: (line) => {
                genProc.outBuffer += line + "\n"
            }
        }

        stderr: SplitParser {
            onRead: (line) => {
                if (line && line.indexOf("QS_PROGRESS:") === 0) {
                    try {
                        var pObj = JSON.parse(line.substring(12))
                        root._applyProgressPayload(pObj, false)
                    } catch (e) {}
                    return
                }
                console.warn("[WallpaperMaskService rembg stderr]:", line)
            }
        }

        onExited: (code, status) => {
            var txt = genProc.outBuffer.trim()
            genProc.outBuffer = ""
            console.log("[WallpaperMaskService] genProc exited with code:", code)

            if (root._currentTask) {
                var task = root._currentTask
                if (code === 0 && txt !== "") {
                    try {
                        var data = JSON.parse(txt)
                        if (data.status === "success" && data.mask_path) {
                            console.log("[WallpaperMaskService] ✓ Inferencia exitosa para:", task.imagePath, "-> mask:", data.mask_path)
                            root.lastError = ""
                            root._commitMaskResult(task, data.mask_path, data.grid_ints)
                        } else {
                            root.lastError = data.message || I18n.t("wallpaper.mask.error_unknown", "Error desconocido en recorte")
                            console.error("[WallpaperMaskService] Error en respuesta:", root.lastError)
                            root.maskFailed(task.imagePath, task.model, root.lastError)
                        }
                    } catch (e) {
                        root.lastError = I18n.t("wallpaper.mask.error_json_parse", "Error parseando respuesta JSON: %1").replace("%1", e)
                        console.error("[WallpaperMaskService] JSON parse error:", e, "txt:", txt)
                        root.maskFailed(task.imagePath, task.model, root.lastError)
                    }
                } else if (code === 130 || code === 15) {
                    root.lastError = I18n.t("wallpaper.mask.error_cancelled", "Operación cancelada por el usuario")
                    console.log("[WallpaperMaskService] Inferencia cancelada para:", task.imagePath)
                    root.maskFailed(task.imagePath, task.model, "cancelled")
                } else {
                    root.lastError = I18n.t("wallpaper.mask.error_exit_code", "Proceso de recorte falló con código %1").replace("%1", code)
                    console.error("[WallpaperMaskService]", root.lastError)
                    root.maskFailed(task.imagePath, task.model, root.lastError)
                }
            }

            root._processNextQueue()
        }
    }

    // Poda asíncrona de entradas huérfanas (fuente o máscara borrada) y exceso de archivos .webp en caché
    Timer {
        id: pruneDiskTimer
        interval: 3000
        repeat: false
        onTriggered: root._runDiskPrune()
    }

    function _runDiskPrune() {
        if (root.isGenerating || pruneProc.running) {
            pruneDiskTimer.restart()
            return
        }
        var cmd = [
            "/bin/bash", "-c",
            "CACHE_DIR=\"$1\"; MAX_ENTRIES=\"$2\"; shift 2; " +
            "[ -d \"$CACHE_DIR\" ] || exit 0; " +
            "declare -A KEEP_MASKS=(); " +
            "for entry in \"$@\"; do " +
            "  IFS=$'\\t' read -r k img msk <<< \"$entry\"; " +
            "  if [ -z \"$img\" ] || [ -z \"$msk\" ] || [ ! -e \"$img\" ] || [ ! -e \"$msk\" ]; then " +
            "    printf 'DEAD\\t%s\\n' \"$k\"; " +
            "  else " +
            "    KEEP_MASKS[\"$msk\"]=1; " +
            "  fi; " +
            "done; " +
            "find \"$CACHE_DIR\" -maxdepth 1 -name '.lock_*' -type f -mmin +60 -delete 2>/dev/null || true; " +
            "while IFS= read -r f; do " +
            "  if [ -z \"${KEEP_MASKS[$f]+x}\" ]; then rm -f \"$f\"; fi; " +
            "done < <(find \"$CACHE_DIR\" -maxdepth 1 -name 'mask_*.png' -type f -mmin +1 2>/dev/null); " +
            "total_webp=0; unreferenced=(); " +
            "while IFS=$'\\t' read -r _ts f; do " +
            "  [ -n \"$f\" ] || continue; " +
            "  total_webp=$((total_webp + 1)); " +
            "  if [ -z \"${KEEP_MASKS[$f]+x}\" ]; then unreferenced+=(\"$f\"); fi; " +
            "done < <(find \"$CACHE_DIR\" -maxdepth 1 -name 'mask_*.webp' -type f -mmin +1 -printf '%T@\\t%p\\n' 2>/dev/null | sort -n); " +
            "if [ \"$total_webp\" -gt \"$MAX_ENTRIES\" ]; then " +
            "  excess=$((total_webp - MAX_ENTRIES)); " +
            "  for f in \"${unreferenced[@]}\"; do " +
            "    [ \"$excess\" -le 0 ] && break; " +
            "    rm -f \"$f\" \"${f%.webp}.meta.json\"; " +
            "    excess=$((excess - 1)); " +
            "  done; " +
            "fi; " +
            "while IFS= read -r mf; do " +
            "  stem=\"${mf%.meta.json}\"; " +
            "  if [ ! -e \"${stem}.webp\" ] && [ ! -e \"${stem}.png\" ]; then rm -f \"$mf\"; fi; " +
            "done < <(find \"$CACHE_DIR\" -maxdepth 1 -name 'mask_*.meta.json' -type f -mmin +1 2>/dev/null)",
            "_",
            root.cacheDir,
            String(root.maxCachedEntries)
        ]
        for (var k in root.maskCache) {
            var msk = root.maskCache[k]
            var img = root._imagePathFromKey(k)
            cmd.push(k + "\t" + img + "\t" + (msk || ""))
        }
        pruneProc._deadKeys = []
        pruneProc.command = cmd
        pruneProc.running = true
    }

    Process {
        id: pruneProc
        property var _deadKeys: []
        running: false

        stdout: SplitParser {
            onRead: (line) => {
                if (line && line.indexOf("DEAD\t") === 0) {
                    pruneProc._deadKeys.push(line.substring(5))
                }
            }
        }

        onExited: (code, status) => {
            var dead = pruneProc._deadKeys
            pruneProc._deadKeys = []
            if (code !== 0 || !dead || dead.length === 0) return

            var nc = Object.assign({}, root.maskCache)
            var removed = false
            for (var i = 0; i < dead.length; i++) {
                var dk = dead[i]
                if (dk in nc) {
                    delete nc[dk]
                    removed = true
                }
            }
            if (!removed) return

            var merged = root._mergeAndEvictLru(nc, root.maskGrids, root.wallpaperModels, root._lruOrder)
            root.maskCache = merged.cache
            root.cacheVersion++
            if (merged.gridsChanged) {
                root.maskGrids = merged.grids
                root.gridVersion++
            }
            root.wallpaperModels = merged.models
            root._saveIndexDebounced()
        }
    }

    function _syncMonitorMaskCache(imagePath, maskPath) {
        if (!imagePath || !maskPath) return
        var baseCache = (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/qs-wallpaper"
        var cmd = "cacheDir=\"$1\"; imagePath=\"$2\"; maskPath=\"$3\"; " +
                  "for f in \"$cacheDir\"/current_*; do " +
                  "  [[ -f \"$f\" ]] || continue; " +
                  "  [[ \"$f\" == *\"_mask\"* ]] && continue; " +
                  "  content=$(tr -d '\\n' < \"$f\" 2>/dev/null); " +
                  "  if [[ \"$content\" == \"$imagePath\" ]]; then " +
                  "    mon=\"${f##*/current_}\"; " +
                  "    printf '%s' \"$maskPath\" > \"$cacheDir/current_mask_$mon\"; " +
                  "  fi; " +
                  "done; " +
                  "curr=$(tr -d '\\n' < \"$cacheDir/current\" 2>/dev/null); " +
                  "if [[ \"$curr\" == \"$imagePath\" ]]; then " +
                  "  printf '%s' \"$maskPath\" > \"$cacheDir/current_mask\"; " +
                  "fi"
        Quickshell.execDetached(["bash", "-c", cmd, "_", baseCache, imagePath, maskPath])
    }

    Component.onDestruction: {
        if (saveIndexTimer.running) {
            saveIndexTimer.stop()
            root._writeIndexNow()
        }
        pruneDiskTimer.stop()
        if (hashProc.running)            hashProc.running            = false
        if (genProc.running)             genProc.running             = false
        if (pruneProc.running)           pruneProc.running           = false
        if (progressWatcherProc.running) progressWatcherProc.running = false
        if (progressReadProc.running)    progressReadProc.running    = false
        progressWatcherRestartTimer.stop()
        clearFinishedTimer.stop()
    }
}
