// ─────────────────────────────────────────────────────────────────────────────
// WallpaperMaskService.qml — Servicio de inferencia y caché de máscaras de fondo
// ─────────────────────────────────────────────────────────────────────────────
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Singleton {
    id: root

    readonly property string runnerScript: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/scripts/rembg/rembg_runner.py"

    readonly property var availableModels: ["birefnet-general", "isnet-anime", "isnet-general-use", "u2net"]
    readonly property string defaultModel: "birefnet-general"
    readonly property real defaultChoke: 1.5

    // Mapeo en memoria de clave (path:model:invert:choke) -> ruta absoluta de la máscara PNG
    property var maskCache: ({})

    // Contador reactivo: se incrementa cada vez que maskCache se actualiza.
    // Los bindings de QML que referencian cacheVersion se re-evalúan automáticamente,
    // forzando que getMaskPath() devuelva la ruta actualizada en LockSurface y otros consumidores.
    property int cacheVersion: 0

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
    function ensureMask(imgPath, model, invert, choke) {
        var p = cleanPath(imgPath)
        if (!p) return
        var m = model || defaultModel
        if (m === "silueta") m = defaultModel
        var inv = invert ? true : false
        var c = (choke !== undefined && choke !== null) ? choke : defaultChoke
        var key = makeKey(p, m, inv, c)

        if (maskCache[key] && maskCache[key] !== "") return
        requestGeneration(p, m, inv, false, c)
    }

    function requestGeneration(imgPath, model, invert, force, choke) {
        var p = cleanPath(imgPath)
        if (!p) return
        var m = model || defaultModel
        if (m === "silueta") m = defaultModel
        var inv = invert ? true : false
        var c = (choke !== undefined && choke !== null) ? choke : defaultChoke
        var key = makeKey(p, m, inv, c)

        if (!force && maskCache[key]) {
            return
        }

        var req = {
            imagePath: p,
            model: m,
            invert: inv,
            choke: c,
            force: force ? true : false,
            key: key
        }

        if (genProc.running || hashProc.running) {
            // Evitar duplicados en cola
            for (var i = 0; i < _queue.length; i++) {
                if (_queue[i].key === key) {
                    if (force) _queue[i].force = true
                    return
                }
            }
            var nq = _queue.slice()
            nq.push(req)
            _queue = nq
            return
        }

        _startTask(req)
    }

    property var _currentTask: null

    function _startTask(task) {
        _currentTask = task
        currentGeneratingKey = task.key

        // Primero ejecutar --hash-only de forma rápida para ver si ya existe en disco
        if (!task.force) {
            var hashCmd = [
                "python3",
                runnerScript,
                "--image", task.imagePath,
                "--model", task.model,
                "--choke", "" + task.choke,
                "--hash-only"
            ]
            if (task.invert) hashCmd.push("--invert")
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
            "python3",
            runnerScript,
            "--image", task.imagePath,
            "--model", task.model,
            "--choke", "" + task.choke
        ]
        if (task.invert) cmd.push("--invert")
        if (task.force) cmd.push("--force")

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
                        var k = root._currentTask.key
                        var newCache = Object.assign({}, root.maskCache)
                        newCache[k] = data.mask_path
                        root.maskCache = newCache
                        root.cacheVersion++
                        root.maskReady(root._currentTask.imagePath, root._currentTask.model, root._currentTask.invert, data.mask_path)
                        root._processNextQueue()
                        return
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

            if (root._currentTask) {
                var task = root._currentTask
                if (code === 0 && txt !== "") {
                    try {
                        var data = JSON.parse(txt)
                        if (data.status === "success" && data.mask_path) {
                            var newCache = Object.assign({}, root.maskCache)
                            newCache[task.key] = data.mask_path
                            root.maskCache = newCache
                            root.cacheVersion++
                            root.lastError = ""
                            root.maskReady(task.imagePath, task.model, task.invert, data.mask_path)
                        } else {
                            root.lastError = data.message || "Error desconocido en recorte"
                            root.maskFailed(task.imagePath, task.model, root.lastError)
                        }
                    } catch (e) {
                        root.lastError = "Error parseando respuesta JSON: " + e
                        root.maskFailed(task.imagePath, task.model, root.lastError)
                    }
                } else {
                    root.lastError = "Proceso de recorte falló con código " + code
                    root.maskFailed(task.imagePath, task.model, root.lastError)
                }
            }

            root._processNextQueue()
        }
    }
}
