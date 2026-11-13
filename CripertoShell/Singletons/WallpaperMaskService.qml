// ─────────────────────────────────────────────────────────────────────────────
// WallpaperMaskService.qml — Servicio de inferencia y caché de máscaras de fondo
// ─────────────────────────────────────────────────────────────────────────────
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    readonly property string runnerScript: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell/scripts/rembg/rembg_runner.py"

    readonly property var availableModels: ["birefnet-general", "isnet-anime", "isnet-general-use", "u2net"]
    readonly property string defaultModel: "birefnet-general"
    readonly property real defaultChoke: 1.5

    // Mapeo en memoria de clave (path:model:invert:choke) -> ruta absoluta de la máscara PNG
    property var maskCache: ({})

    // Mapeo en memoria de maskPath -> array de 288 uint32s (cuadrícula de ocupación de 128x72)
    property var maskGrids: ({})
    property int gridVersion: 0

    // Mapeo en memoria de wallpaperPath -> nombre de modelo preferido ("isnet-anime", "birefnet-general", etc.)
    property var wallpaperModels: ({})

    // Contador reactivo: se incrementa cada vez que maskCache se actualiza.
    // Los bindings de QML que referencian cacheVersion se re-evalúan automáticamente,
    // forzando que getMaskPath() devuelva la ruta actualizada en LockSurface y otros consumidores.
    property int cacheVersion: 0

    readonly property string indexPath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/qs-wallpaper/masks/index.json"

    property bool isIndexReady: false
    property var _pendingRequests: []

    property bool _indexLoaded: false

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
                if (data && data.cache) {
                    root.maskCache = Object.assign({}, root.maskCache, data.cache)
                    root.cacheVersion++
                }
                if (data && data.grids) {
                    root.maskGrids = Object.assign({}, root.maskGrids, data.grids)
                    root.gridVersion++
                }
                if (data && data.wallpaperModels) {
                    root.wallpaperModels = Object.assign({}, root.wallpaperModels, data.wallpaperModels)
                }
            }
        } catch(e) {
            // Ignorar
        }
    }

    function _saveIndexDebounced() {
        saveIndexTimer.restart()
    }

    Timer {
        id: saveIndexTimer
        interval: 200
        repeat: false
        onTriggered: {
            try {
                var obj = {
                    cache: root.maskCache,
                    grids: root.maskGrids,
                    wallpaperModels: root.wallpaperModels
                }
                maskIndexFile.setText(JSON.stringify(obj, null, 2))
            } catch(e) {
                console.warn("[WallpaperMaskService] Error guardando index.json:", e)
            }
        }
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
                    if (data && data.cache) {
                        var updated = false
                        var nc = Object.assign({}, root.maskCache)
                        for (var k in data.cache) {
                            if (!nc[k]) {
                                nc[k] = data.cache[k]
                                updated = true
                            }
                        }
                        if (updated) {
                            root.maskCache = nc
                            root.cacheVersion++
                        }
                    }
                    if (data && data.grids) {
                        var ng = Object.assign({}, root.maskGrids)
                        var gUpdated = false
                        for (var gp in data.grids) {
                            if (!ng[gp]) {
                                ng[gp] = data.grids[gp]
                                gUpdated = true
                            }
                        }
                        if (gUpdated) {
                            root.maskGrids = ng
                            root.gridVersion++
                        }
                    }
                    if (data && data.wallpaperModels) {
                        root.wallpaperModels = Object.assign({}, root.wallpaperModels, data.wallpaperModels)
                    }
                } catch(e) {
                    console.warn("[WallpaperMaskService] Error parseando index.json:", e)
                }
            }
            root.isIndexReady = true
            root._flushPendingRequests()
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
        var col1 = Math.max(0, Math.min(127, Math.ceil(maxU * 128)))
        var row0 = Math.max(0, Math.min(71, Math.floor(minV * 72)))
        var row1 = Math.max(0, Math.min(71, Math.ceil(maxV * 72)))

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

    // Estado del proceso de inferencia
    property bool isGenerating: genProc.running || hashProc.running
    property string currentGeneratingKey: ""
    property string lastError: ""

    // Cola de solicitudes pendientes
    property var _queue: []

    signal maskReady(string imagePath, string model, bool invert, string maskPath)
    signal maskFailed(string imagePath, string model, string error)

    function getModelLabel(model) {
        if (model === "birefnet-general") return "BiRefNet Ultra HD (Recomendado)"
        if (model === "isnet-anime") return "Anime / Ilustración (ISNet HD)"
        if (model === "isnet-general-use") return "General / Personas HD (ISNet)"
        if (model === "u2net") return "U2Net Clásico (Suavizado)"
        return "BiRefNet Ultra HD"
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
        _saveIndexDebounced()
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
            if (k.indexOf(p + ":") === 0) {
                var parts = k.split(":")
                if (parts.length >= 2 && parts[1] && parts[1] !== "") {
                    return parts[1]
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
        if (!p) return ""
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
        if (!p) return
        var m = model || defaultModel
        if (m === "silueta") m = defaultModel
        var inv = invert ? true : false
        var c = (choke !== undefined && choke !== null) ? choke : defaultChoke
        var key = makeKey(p, m, inv, c)

        if (maskCache[key] && maskCache[key] !== "") return
        requestGeneration(p, m, inv, false, c, screenName)
    }

    function cancelGeneration() {
        if (genProc.running) {
            console.log("[WallpaperMaskService] Cancelando inferencia actual...")
            genProc.running = false
        }
    }

    function requestGeneration(imgPath, model, invert, force, choke, screenName) {
        _ensureIndexLoaded()
        var p = cleanPath(imgPath)
        if (!p) return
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
        var cmd = [
            "nice", "-n", "15",
            "python3", "-B",
            runnerScript,
            "--image", task.imagePath,
            "--model", task.model,
            "--choke", "" + task.choke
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
        }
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
                        var k = root._currentTask.key
                        var newCache = Object.assign({}, root.maskCache)
                        newCache[k] = data.mask_path
                        root.maskCache = newCache
                        root.cacheVersion++
                        root._saveIndexDebounced()
                        if (data.grid_ints && data.grid_ints.length > 0) {
                            root.registerMaskGrid(data.mask_path, data.grid_ints)
                        }
                        root._syncMonitorMaskCache(root._currentTask.imagePath, data.mask_path)
                        root.maskReady(root._currentTask.imagePath, root._currentTask.model, root._currentTask.invert, data.mask_path)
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
                            var newCache = Object.assign({}, root.maskCache)
                            newCache[task.key] = data.mask_path
                            root.maskCache = newCache
                            root.cacheVersion++
                            root._saveIndexDebounced()
                            root.lastError = ""
                            if (data.grid_ints && data.grid_ints.length > 0) {
                                root.registerMaskGrid(data.mask_path, data.grid_ints)
                            }
                            root._syncMonitorMaskCache(task.imagePath, data.mask_path)
                            root.maskReady(task.imagePath, task.model, task.invert, data.mask_path)
                        } else {
                            root.lastError = data.message || "Error desconocido en recorte"
                            console.error("[WallpaperMaskService] Error en respuesta:", root.lastError)
                            root.maskFailed(task.imagePath, task.model, root.lastError)
                        }
                    } catch (e) {
                        root.lastError = "Error parseando respuesta JSON: " + e
                        console.error("[WallpaperMaskService] JSON parse error:", e, "txt:", txt)
                        root.maskFailed(task.imagePath, task.model, root.lastError)
                    }
                } else if (code === 130 || code === 15) {
                    root.lastError = "Operación cancelada por el usuario"
                    console.log("[WallpaperMaskService] Inferencia cancelada para:", task.imagePath)
                    root.maskFailed(task.imagePath, task.model, "cancelled")
                } else {
                    root.lastError = "Proceso de recorte falló con código " + code
                    console.error("[WallpaperMaskService]", root.lastError)
                    root.maskFailed(task.imagePath, task.model, root.lastError)
                }
            }

            root._processNextQueue()
        }
    }

    // Proceso 3: Sincronización en segundo plano de current_mask_<mon> en ~/.cache/qs-wallpaper/
    Process {
        id: syncCacheProc
    }

    function _syncMonitorMaskCache(imagePath, maskPath) {
        if (!imagePath || !maskPath) return
        var home = Quickshell.env("HOME")
        var cmd = "for f in " + home + "/.cache/qs-wallpaper/current_*; do " +
                  "  [[ -f \"$f\" ]] || continue; " +
                  "  [[ \"$f\" == *\"_mask\"* ]] && continue; " +
                  "  content=$(cat \"$f\" 2>/dev/null | tr -d '\\n'); " +
                  "  if [[ \"$content\" == \"" + imagePath + "\" ]]; then " +
                  "    mon=$(basename \"$f\" | sed 's/current_//'); " +
                  "    echo -n \"" + maskPath + "\" > \"" + home + "/.cache/qs-wallpaper/current_mask_$mon\"; " +
                  "  fi; " +
                  "done; " +
                  "curr=$(cat " + home + "/.cache/qs-wallpaper/current 2>/dev/null | tr -d '\\n'); " +
                  "if [[ \"$curr\" == \"" + imagePath + "\" ]]; then " +
                  "  echo -n \"" + maskPath + "\" > \"" + home + "/.cache/qs-wallpaper/current_mask\"; " +
                  "fi"
        syncCacheProc.command = ["bash", "-c", cmd]
        syncCacheProc.running = false
        syncCacheProc.running = true
    }
}
