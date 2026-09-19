import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

// ─────────────────────────────────────────────────────────────────────────────
// LockscreenState.qml — Estado Ultraligero para Modo Normal / Bloqueo Real
// ─────────────────────────────────────────────────────────────────────────────
// Carga sincrónica en 0ms del preset activo sin importar módulos pesados de edición,
// gizmos, paneles, ni gestores de historial. Provee compatibilidad de interfaz 1:1
// con EditorState para LockSurface.qml y sus widgets hijos.
// ─────────────────────────────────────────────────────────────────────────────

Item {
    id: root

    // ── Referencia de pantalla y contenedor ─────────────────────────────────
    property var activeScreen: null
    property string activeScreenName: activeScreen ? (activeScreen.name ?? "") : ""
    property real screenWidth: activeScreen ? activeScreen.width : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].width : 1920)
    property real screenHeight: activeScreen ? activeScreen.height : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].height : 1080)

    function setActiveScreenDirectly(s) {
        if (s && activeScreen !== s) {
            activeScreen = s
        }
    }

    // ── Propiedades de Selección y Filtros Multi-Pantalla ───────────────────
    property string targetScreen: "all"
    property string focusMode: "always"
    property bool responsiveScale: true
    property string previewFocusFilter: "all"
    property string layersFilterScreen: "all"
    property var clipboardObjects: []
    signal requestEditorFocus()

    // ── Presets y Configuración ─────────────────────────────────────────────
    readonly property string presetsDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/presets/lockscreens"
    readonly property string lockscreenConfPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/config/lockscreen.conf"
    readonly property string activePresetSymlink: root.presetsDir + "/active.json"
    property var availablePresets: []
    property string activePresetName: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.activePreset) ? LockscreenConfig.activePreset : "TESTING"

    // ── Objetos y Capas ─────────────────────────────────────────────────────
    property var objects: []
    property string selectedObjectId: ""
    property var selectedObjectIds: []
    readonly property var selectedObject: getObjectById(selectedObjectId)

    // ── Modificadores de Teclado e Interacción ──────────────────────────────
    property bool isInteracting: false
    property bool isMoving: false
    property bool isResizing: false
    property bool isRotating: false
    property bool spacePressed: false
    property bool ctrlPressed: false
    property bool shiftPressed: false
    property bool altPressed: false

    // ── Visibilidad de UI de Edición (Siempre false en modo normal) ────────
    property bool hudVisible: false
    property bool hintBarVisible: false
    property bool layersPanelVisible: false
    property bool panelVisible: false
    property bool guidelinesVisible: false
    property bool contextMenuVisible: false
    property real contextMenuX: 0
    property real contextMenuY: 0
    property string contextMenuTargetId: ""
    property bool maskLightboxVisible: false
    property string maskLightboxUrl: ""
    property string maskLightboxTitle: ""
    property bool passwordTestingActive: false
    signal objectsCommitted()
    signal historyChanged()

    // ── Zoom y Pan (1:1 en modo normal) ─────────────────────────────────────
    property real canvasZoom: 1.0
    property real canvasPanX: 0
    property real canvasPanY: 0

    // ── Recorte en Profundidad (Depth Cutout) ────────────────────────────────
    property string depthCutoutMode: "normal"
    property int depthCutoutThreshold: 50

    // ── Wallpaper Activo ────────────────────────────────────────────────────
    property string activeWallpaperPath: ""

    // ── Stubs de Historial y Notificaciones ─────────────────────────────────
    readonly property bool canUndo: false
    readonly property bool canRedo: false
    readonly property int undoCount: 0
    readonly property int redoCount: 0
    readonly property string lastUndoActionName: ""
    readonly property string lastRedoActionName: ""
    readonly property bool isRestoringHistory: false
    property bool saveFeedback: false
    property string saveFeedbackType: "info"
    property string saveMsg: ""

    function undo() {}
    function redo() {}
    function resetHistory() {}
    function beginTransaction(actionName) {}
    function endTransaction() {}
    function cancelTransaction() {}
    function commitAction(actionName) {}
    function pushHistorySnapshot(actionName) {}
    function pushHistorySnapshotDebounced(actionName) {}
    function notify(message, type) {}

    // ── Consultas de Objetos y Máscaras ─────────────────────────────────────
    function getObjectById(id) {
        if (!id || !objects) return null
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) return objects[i]
        }
        return null
    }

    function getWallpaperMaskForObject(objId) {
        if (!objId || !objects) return null
        var cur = getObjectById(objId)
        if (!cur) return null

        var ancestorIds = {}
        var curGid = cur.groupId
        while (curGid) {
            ancestorIds[curGid] = true
            var g = getObjectById(curGid)
            curGid = g ? g.groupId : null
        }
        var actName = root.activeScreen ? root.activeScreen.name : ""
        var targetScreen = cur.targetScreen || actName
        var candidateFallback = null

        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (o.type === "wallpaper_mask" && o.visible !== false) {
                var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                var matched = (targets.indexOf(objId) !== -1)
                if (!matched) {
                    for (var t = 0; t < targets.length; t++) {
                        if (ancestorIds[targets[t]]) {
                            matched = true
                            break
                        }
                    }
                }
                if (matched) {
                    if (targetScreen && o.targetScreen === targetScreen) {
                        return o
                    }
                    if (!candidateFallback) {
                        candidateFallback = o
                    }
                }
            }
        }
        return candidateFallback
    }

    function getWallpaperForScreen(screenOrName) {
        var sName = ""
        if (typeof screenOrName === "string") {
            if (screenOrName === "primary") {
                sName = (Quickshell.screens && Quickshell.screens.length > 0) ? (Quickshell.screens[0].name || "") : ""
            } else if (screenOrName !== "all") {
                sName = screenOrName
            }
        } else if (screenOrName && screenOrName.name) {
            sName = screenOrName.name
        }

        if (sName === "" && root.activeScreen && root.activeScreen.name) {
            sName = root.activeScreen.name
        }

        if (sName !== "") {
            try {
                var txt = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + sName)
                if (txt && txt.trim() !== "") return txt.trim()
            } catch(e) {}
            if (typeof WallpaperConfig !== "undefined") {
                var wp = WallpaperConfig.getWallpaperForMonitor(sName)
                if (wp && wp !== "") return wp
            }
        }
        try {
            var gTxt = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current")
            if (gTxt && gTxt.trim() !== "") return gTxt.trim()
        } catch(e) {}
        if (root.activeWallpaperPath && root.activeWallpaperPath !== "") {
            return root.activeWallpaperPath
        }
        return ""
    }

    function getWallpaperForActiveScreen() {
        return getWallpaperForScreen(root.activeScreen)
    }

    function getMaskForScreen(screenOrName) {
        var sName = ""
        if (typeof screenOrName === "string") {
            if (screenOrName === "primary") {
                sName = (Quickshell.screens && Quickshell.screens.length > 0) ? (Quickshell.screens[0].name || "") : ""
            } else if (screenOrName !== "all") {
                sName = screenOrName
            }
        } else if (screenOrName && screenOrName.name) {
            sName = screenOrName.name
        }

        if (sName === "" && root.activeScreen && root.activeScreen.name) {
            sName = root.activeScreen.name
        }

        if (sName !== "") {
            try {
                var txt = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_mask_" + sName)
                if (txt && txt.trim() !== "") return txt.trim()
            } catch(e) {}
            if (typeof WallpaperConfig !== "undefined") {
                var m = WallpaperConfig.getMaskForMonitor(sName)
                if (m && m !== "") return m
            }
        }
        try {
            var gTxt = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_mask")
            if (gTxt && gTxt.trim() !== "") return gTxt.trim()
        } catch(e) {}
        return ""
    }

    function getMaskForActiveScreen() {
        return getMaskForScreen(root.activeScreen)
    }

    function regenerateWallpaperMask(objId) {
        var obj = getObjectById(objId)
        if (!obj) return
        var mName = obj.maskModelName || (typeof WallpaperMaskService !== "undefined" ? WallpaperMaskService.defaultModel : "birefnet-general")
        var inv = obj.invertMask ?? false
        var chokeVal = (obj.maskChoke !== undefined && obj.maskChoke !== null) ? obj.maskChoke : 1.5
        if (typeof WallpaperMaskService === "undefined") return

        var target = obj.targetScreen || ""
        if (target !== "" && target !== "all") {
            var wpPath = root.getWallpaperForScreen(target)
            if (wpPath) {
                WallpaperMaskService.requestGeneration(wpPath, mName, inv, true, chokeVal)
            }
            return
        }

        // targetScreen "all" o vacío → generar para cada monitor con wallpaper distinto
        var generated = {}
        if (typeof Quickshell !== "undefined" && Quickshell.screens) {
            for (var i = 0; i < Quickshell.screens.length; i++) {
                var scr = Quickshell.screens[i]
                if (!scr || !scr.name) continue
                var wp = root.getWallpaperForScreen(scr.name)
                if (wp && wp !== "" && !generated[wp]) {
                    generated[wp] = true
                    WallpaperMaskService.requestGeneration(wp, mName, inv, true, chokeVal)
                }
            }
        }
        var anyGenerated = false
        for (var k in generated) { anyGenerated = true; break }
        if (!anyGenerated) {
            var fallbackWp = root.getWallpaperForScreen(root.activeScreen)
            if (fallbackWp) {
                WallpaperMaskService.requestGeneration(fallbackWp, mName, inv, true, chokeVal)
            }
        }
    }

    // ── Resolución de Formas Personalizadas de Contraseña (Glifos) ───────────
    function resolvePasswordGlyphs(glyphGroupId) {
        if (!glyphGroupId || !objects) return []
        var res = []
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].groupId === glyphGroupId) {
                res.push(objects[i])
            }
        }
        res.sort(function(a, b) { return (a.zIndex || 0) - (b.zIndex || 0) })
        return res
    }

    function getGlyphForIndex(glyphGroupId, index, distribution) {
        var glyphs = resolvePasswordGlyphs(glyphGroupId)
        if (!glyphs || glyphs.length === 0) return null
        if (distribution === "random") {
            var idx = Math.floor(Math.abs(Math.sin(index + 1) * 10000)) % glyphs.length
            return glyphs[idx]
        }
        return glyphs[index % glyphs.length]
    }

    function isObjectSelected(id) {
        return false
    }

    // ── Stubs de Selección y Transformación ─────────────────────────────────
    function selectObject(id, isMulti) {
        selectedObjectId = id || ""
        selectedObjectIds = id ? [id] : []
    }
    function selectMultipleObjects(ids, isAdditive) {
        selectedObjectId = (ids && ids.length > 0) ? ids[0] : ""
        selectedObjectIds = ids || []
    }
    function clearAltMeasure() {}
    function resetTransform() {}
    function nudgeSelectedObjects(dx, dy, sw, sh) {}
    function bringToFront(id) {}
    function sendToBack(id) {}
    function moveLayerUp(id) {}
    function moveLayerDown(id) {}
    function toggleObjectLock(id) {}
    function copySelectedObjects() {}
    function pasteObjects() {}
    function duplicateSelectedObjects() {}
    function removeSelectedObjects() {}
    function ungroupSelectedObjects() {}
    function groupSelectedObjects() {}
    function zoomIn(sw, sh) {}
    function zoomOut(sw, sh) {}
    function resetZoom() {}
    function applyZoomAt(px, py, factor, sw, sh) {}
    function showContextMenu(x, y, targetId) {}
    function hideContextMenu() {}
    function openMaskLightbox(url, title) {}
    function closeMaskLightbox() {}

    // ── Carga Reactiva del Preset Activo (FileView) ────────────────────────
    function loadPreset(name) {
        var pName = name || (typeof LockscreenConfig !== "undefined" && LockscreenConfig.activePreset ? LockscreenConfig.activePreset : "default")
        if (!pName || pName === "") pName = "default"
        if (root.activePresetName !== pName) {
            root.activePresetName = pName
        }
        var newPath = root.presetsDir + "/" + pName + ".json"
        LockBenchmark.log("LockscreenState", "Loading preset '" + pName + "' from " + newPath)
        if (presetFileView.path === newPath) {
            presetFileView.reload()
        } else {
            presetFileView.path = newPath
        }
    }

    FileView {
        id: lockscreenConfFile
        path: root.lockscreenConfPath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var txt = text()
            if (txt && txt.trim() !== "") {
                var m = txt.match(/^activePreset\s*=\s*([^\r\n#]+)/m)
                if (m && m[1]) {
                    var act = m[1].trim().replace(/^['"]|['"]$/g, "")
                    if (act !== "" && act !== root.activePresetName) {
                        LockBenchmark.log("LockscreenState", "lockscreen.conf parsed: activePreset is '" + act + "'")
                        root.activePresetName = act
                        root.loadPreset(act)
                    }
                }
            }
        }
    }

    FileView {
        id: presetFileView
        path: root.activePresetSymlink
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var txt = text()
            if (txt && txt.trim() !== "") {
                try {
                    var parsed = JSON.parse(txt)
                    if (parsed && Array.isArray(parsed.objects)) {
                        root.objects = parsed.objects
                        if (parsed.name) {
                            root.activePresetName = parsed.name
                        }
                        LockBenchmark.log("LockscreenState", "Preset '" + root.activePresetName + "' loaded (" + root.objects.length + " objects):\n    • " + LockBenchmark.formatObjectsSummary(root.objects))
                    }
                } catch (e) {
                    console.warn("[LockscreenState] Error parseando preset " + path + ":", e)
                }
            }
        }
        onLoadFailed: {
            // Si active.json aún no existe, fallback directo al archivo nominal
            var fallback = root.presetsDir + "/" + (root.activePresetName || "TESTING") + ".json"
            if (presetFileView.path !== fallback) {
                presetFileView.path = fallback
            }
        }
    }

    Process {
        id: ensureSymlinkProc
        command: ["bash", "-c", "if [ ! -f \"$1/active.json\" ]; then act=$(grep -oP '^activePreset\\s*=\\s*\\K\\S+' \"$2\" 2>/dev/null || echo 'TESTING'); ln -sf \"$1/${act}.json\" \"$1/active.json\"; fi", "_", root.presetsDir, root.lockscreenConfPath]
        running: false
    }

    Component.onCompleted: {
        ensureSymlinkProc.running = true
        LockBenchmark.log("LockscreenState", "Initialized - Preset: '" + root.activePresetName + "' (" + (root.objects ? root.objects.length : 0) + " objects currently loaded)")
    }
}
