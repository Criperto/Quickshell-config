import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import "PresetSanitizer.js" as PresetSanitizer
import "LockGeometry.js" as LockGeometry

// LockscreenState.qml — Estado Ultraligero para Modo Normal / Bloqueo Real
// Carga sincrónica en 0ms del preset activo sin importar módulos pesados de edición,
// gizmos, paneles, ni gestores de historial. Provee compatibilidad de interfaz 1:1
// con EditorState para LockSurface.qml y sus widgets hijos.

Item {
    id: root

    // Referencia de pantalla y contenedor
    property var activeScreen: null
    property string activeScreenName: activeScreen ? (activeScreen.name ?? "") : ""
    property real screenWidth: activeScreen ? activeScreen.width : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].width : 1920)
    property real screenHeight: activeScreen ? activeScreen.height : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].height : 1080)
    readonly property real displayScale: {
        var _mv = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.monitorsVersion : 0
        var sc = activeScreen || ((Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null)
        var hMon = (sc && sc.name && typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(sc.name) : null
        return LockGeometry.resolveScreenDisplayScale(sc, hMon)
    }

    function setActiveScreenDirectly(s) {
        if (s && activeScreen !== s) {
            activeScreen = s
        }
    }

    // Propiedades de Selección y Filtros Multi-Pantalla
    property string targetScreen: "all"
    property string targetScreenDesc: ""
    property string focusMode: "always"
    property bool responsiveScale: true
    property string scaleMode: "fitMin"
    property string positionMode: "ratio"
    property real anchorX: 0.5
    property real anchorY: 0.5
    property real anchorOffsetX: 0.0
    property real anchorOffsetY: 0.0
    property string previewFocusFilter: "all"
    property string layersFilterScreen: "all"
    property var clipboardObjects: []
    property bool isSimulatedViewport: false
    property real previewScale: 1.0
    function notifyThumbnailSaved(presetName) {}
    signal requestEditorFocus()

    // Presets y Configuración
    readonly property string _configDir: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        if (xdg && xdg.trim() !== "") return xdg.trim()
        var home = Quickshell.env("HOME")
        if (home && home.trim() !== "") return home.trim() + "/.config"
        return "/etc/xdg"
    }
    readonly property string presetsDir: root._configDir + "/cripertoshell/presets/lockscreens"
    readonly property string fallbackPresetsDir: {
        var sd = (typeof Quickshell !== "undefined" && Quickshell.shellDir)
            ? String(Quickshell.shellDir).replace(/^file:\/\//, "").replace(/\/+$/, "")
            : ""
        if (sd !== "") {
            if (sd.endsWith("/modules/lockscreen")) return sd + "/presets"
            return sd + "/modules/lockscreen/presets"
        }
        return root._configDir + "/quickshell/CripertoShell/modules/lockscreen/presets"
    }
    readonly property string lockscreenConfPath: root._configDir + "/cripertoshell/lockscreen.conf"
    readonly property string activePresetSymlink: root.presetsDir + "/active.json"
    property var availablePresets: []
    property string activePresetName: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.activePreset) ? LockscreenConfig.activePreset : "default"

    // Objetos y Capas
    property int schemaVersion: 1
    property real refWidth: 1920
    property real refHeight: 1080
    property var presetMeta: ({})
    property var objects: []
    property var _fastIdMap: ({})
    property int metaRevision: 0
    readonly property bool hasNonWallpaperMasks: {
        var _mr = metaRevision
        var arr = objects || []
        for (var i = 0; i < arr.length; i++) {
            var o = arr[i]
            if (o && o.isMask === true && o.type !== "wallpaper_mask" && o.visible !== false) return true
        }
        return false
    }
    signal objectUpdated(var updatedIds)

    ListModel {
        id: objectsModel
    }
    readonly property alias objectsListModel: objectsModel
    property var _modelRowById: ({})

    function _syncObjectsModel() {
        var arr = objects || []
        var idMap = {}
        for (var i = 0; i < arr.length; i++) {
            if (arr[i] && arr[i].id) idMap[arr[i].id] = arr[i]
        }
        _fastIdMap = idMap

        var sameStruct = (objectsModel.count === arr.length)
        if (sameStruct) {
            for (var k = 0; k < arr.length; k++) {
                if (objectsModel.get(k).objId !== (arr[k] ? arr[k].id : "")) {
                    sameStruct = false
                    break
                }
            }
        }
        if (sameStruct) {
            for (var u = 0; u < arr.length; u++) {
                var curRev = objectsModel.get(u).rev || 1
                objectsModel.setProperty(u, "rev", curRev + 1)
            }
            return
        }

        objectsModel.clear()
        var rowMap = {}
        for (var j = 0; j < arr.length; j++) {
            var oid = (arr[j] && arr[j].id) ? String(arr[j].id) : ""
            objectsModel.append({ objId: oid, rev: 1 })
            if (oid) rowMap[oid] = j
        }
        _modelRowById = rowMap
        metaRevision++
    }

    onObjectsChanged: _syncObjectsModel()

    function noteGroupAutoSelect(groupId, canvasX, canvasY, childId) {}
    function consumePendingGroupDoubleClick(groupId, canvasX, canvasY) { return "" }
    function notifyObjectUpdated(idsOrId, isMetaChange) {}

    property string selectedObjectId: ""
    property var selectedObjectIds: []
    readonly property var selectedObject: getObjectById(selectedObjectId)

    // Propiedades de Selección y Compatibilidad 1:1 con EditorState
    visible: true
    property real posX: 0.0
    property real posY: 0.0
    property real posX_ratio: 0.5
    property real posY_ratio: 0.5
    property real baseWidth: 320.0
    property real baseHeight: 130.0
    property real scaleX: 1.0
    property real scaleY: 1.0
    property real uniformScale: 1.0
    property real rotation: 0.0
    property real elementOpacity: 1.0
    property real pivotX: 0.5
    property real pivotY: 0.5
    property bool keepVisualPosOnPivotEdit: true
    property real groupOffsetX: 0.0
    property real groupOffsetY: 0.0
    property real groupWidth: 200.0
    property real groupHeight: 200.0
    property var expressions: ({})

    // Geometría y formas
    property string shapeType: "rectangle"
    property real radiusUniform: 16.0
    property bool radiusIndependent: false
    property real radiusTopLeft: 16.0
    property real radiusTopRight: 16.0
    property real radiusBottomRight: 16.0
    property real radiusBottomLeft: 16.0
    property real circleStart: 0.0
    property real circleSweep: 360.0
    property real circleRatio: 0.0
    property int polygonSides: 3
    property real polygonRadius: 0.0
    property int starPoints: 5
    property real starRatio: 0.382
    property real starRadius: 0.0

    // Transformaciones 3D y Parallax
    property real perspectiveX: 0.0
    property real perspectiveY: 0.0
    property real perspectiveDistance: 800.0
    property bool parallaxFollow: false
    property real parallaxFactor: 1.0

    // Efectos: Desenfoque y Liquid Glass
    property bool blurEnabled: false
    property real blurAmount: 0.85
    property real blurMax: 48.0
    property real glassTintOpacity: 0.35

    property bool liquidGlassEnabled: false
    property real liquidBezel: 18.0
    property real liquidThickness: 24.0
    property real liquidIor: 1.5
    property real liquidDispersion: 0.06
    property real liquidFrost: 1.5
    property real liquidSaturation: 1.25
    property real liquidRim: 0.75
    property real liquidLightAngle: 315.0
    property real liquidTintAmount: 0.12

    // Degradados Figma (Relleno y Borde) + Feather de Máscara
    property var gradient: LockGradientUtils.createDefaultGradient("accent", "color4")
    property var strokeGradient: LockGradientUtils.createDefaultGradient("accent", "text")
    property real maskFeather: 0.0
    property string activeGradientTarget: "fill"
    property int selectedGradientStopIndex: 0
    property bool gradientInspectorOpen: false
    readonly property bool gradientHandlesVisible: false

    // Metadatos V2 (Estado, Hitbox, Acciones, Movimiento)
    property string alias: ""
    property var state: ({})
    property var hitbox: ({})
    property var actions: ({})
    property var motion: ({})
    property int fadeInMs: 150
    property int fadeOutMs: 150
    property int fadeDelayMs: 0

    // Modificadores de Teclado e Interacción
    property bool isInteracting: false
    property bool isMoving: false
    property bool isResizing: false
    property bool isRotating: false
    property bool spacePressed: false
    property bool ctrlPressed: false
    property bool shiftPressed: false
    property bool altPressed: false

    // Visibilidad de UI de Edición (Siempre false en modo normal)
    property bool hudVisible: false
    property bool hintBarVisible: false
    property bool layersPanelVisible: false
    property bool parallaxPreviewEnabled: true
    property bool shortcutsModalOpen: false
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

    // Zoom y Pan (1:1 en modo normal)
    property real canvasZoom: 1.0
    property real canvasPanX: 0
    property real canvasPanY: 0

    // Recorte en Profundidad (Depth Cutout)
    property string depthCutoutMode: "normal"
    property int depthCutoutThreshold: 50

    // Wallpaper Activo
    property string activeWallpaperPath: ""

    // Stubs de Historial y Notificaciones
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
    function saveCurrentPreset(name) {}

    // Consultas de Objetos y Máscaras
    readonly property var _objectsByIdMap: {
        var map = {}
        if (!objects) return map
        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (o && o.id) map[o.id] = o
        }
        return map
    }

    readonly property var _passwordGlyphsMap: {
        var map = {}
        if (!objects) return map
        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (obj && obj.groupId) {
                if (obj.isMask === true) continue
                if (!map[obj.groupId]) map[obj.groupId] = []
                map[obj.groupId].push(obj)
            }
        }
        for (var gid in map) {
            map[gid].sort(function(a, b) { return (a.zIndex || 0) - (b.zIndex || 0) })
        }
        return map
    }

    function sanitizeObjects(list) {
        return PresetSanitizer.sanitizeObjects(list)
    }

    function getObjectById(id) {
        if (!id) return null
        return _fastIdMap[id] ?? _objectsByIdMap[id] ?? null
    }

    function setPivotKeepVisualPosition(newPivotX, newPivotY) {
        pivotX = newPivotX
        pivotY = newPivotY
    }

    function getWallpaperMaskForObject(objId) {
        if (!objId || !objects) return null
        var cur = getObjectById(objId)
        if (!cur) return null

        var ancestorIds = {}
        var curGid = cur.groupId
        var guard = 0
        while (curGid && guard++ < 64) {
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

    function _screenName(screenOrName) {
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
        return sName
    }

    function getWallpaperForScreen(screenOrName) {
        var sName = _screenName(screenOrName)
        if (sName !== "") {
            if (typeof WallpaperConfig !== "undefined") {
                var wp = WallpaperConfig.getWallpaperForMonitor(sName)
                if (wp && wp !== "") return wp
            }
        }
        if (root.activeWallpaperPath && root.activeWallpaperPath !== "") {
            return root.activeWallpaperPath
        }
        return ""
    }

    function getWallpaperForActiveScreen() {
        return getWallpaperForScreen(root.activeScreen)
    }

    function getMaskForScreen(screenOrName) {
        var sName = _screenName(screenOrName)
        if (sName !== "") {
            if (typeof WallpaperConfig !== "undefined") {
                var m = WallpaperConfig.getMaskForMonitor(sName)
                if (m && m !== "") return m
            }
        }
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

        // Generar secuencialmente para cada monitor con wallpaper distinto (pantalla 1 primero, pantalla 2 después)
        var generated = {}
        if (typeof Quickshell !== "undefined" && Quickshell.screens) {
            for (var i = 0; i < Quickshell.screens.length; i++) {
                var scr = Quickshell.screens[i]
                if (!scr || !scr.name) continue
                var wp = root.getWallpaperForScreen(scr.name)
                if (wp && wp !== "" && !WallpaperConfig.isVideoFile(wp) && !generated[wp]) {
                    generated[wp] = true
                    var effM = WallpaperMaskService.getEffectiveModelForWallpaper(wp, mName)
                    WallpaperMaskService.requestGeneration(wp, effM, inv, true, chokeVal, scr.name)
                }
            }
        }
        var anyGenerated = false
        for (var k in generated) { anyGenerated = true; break }
        if (!anyGenerated) {
            var fallbackWp = root.getWallpaperForScreen(root.activeScreen)
            if (fallbackWp && !WallpaperConfig.isVideoFile(fallbackWp)) {
                var actName = (root.activeScreen && root.activeScreen.name) ? root.activeScreen.name : ""
                var effFallback = WallpaperMaskService.getEffectiveModelForWallpaper(fallbackWp, mName)
                WallpaperMaskService.requestGeneration(fallbackWp, effFallback, inv, true, chokeVal, actName)
            }
        }
    }

    readonly property var _emptyArray: []

    // Resolución de Formas Personalizadas de Contraseña (Glifos)
    function resolvePasswordGlyphs(glyphGroupId) {
        if (!glyphGroupId) return _emptyArray
        return _passwordGlyphsMap[glyphGroupId] || _emptyArray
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

    // Stubs de Selección y Transformación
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

    function _buildLoadCandidates(rawName, includeActiveSymlink) {
        var name = PresetSanitizer.isValidPresetName(rawName) ? rawName.trim() : "default"
        var raw = []
        if (includeActiveSymlink) {
            raw.push(root.activePresetSymlink)
        }
        if (PresetSanitizer.isBuiltinPresetName(name)) {
            raw.push(root.fallbackPresetsDir + "/" + name + ".json")
            raw.push(root.presetsDir + "/" + name + ".json")
        } else {
            raw.push(root.presetsDir + "/" + name + ".json")
            raw.push(root.fallbackPresetsDir + "/" + name + ".json")
        }
        raw.push(root.presetsDir + "/default.json")
        raw.push(root.fallbackPresetsDir + "/default.json")
        var list = []
        for (var i = 0; i < raw.length; i++) {
            if (raw[i] && list.indexOf(raw[i]) === -1) {
                list.push(raw[i])
            }
        }
        return list
    }

    // Carga Reactiva del Preset Activo (FileView)
    function loadPreset(name) {
        var rawName = name || (typeof LockscreenConfig !== "undefined" && LockscreenConfig.activePreset ? LockscreenConfig.activePreset : "default")
        var pName = PresetSanitizer.isValidPresetName(rawName) ? rawName.trim() : "default"
        if (root.activePresetName !== pName) {
            root.activePresetName = pName
        }
        var list = root._buildLoadCandidates(pName, false)
        root._loadCandidates = list
        root._loadStage = 0
        if (list.length === 0) return
        var newPath = list[0]
        LockBenchmark.log("LockscreenState", "Loading preset '" + pName + "' from " + newPath)
        if (presetFileView.path === newPath) {
            presetFileView.reload()
        } else {
            presetFileView.path = newPath
        }
    }

    property bool _confLoadedOnce: false
    property bool _confReloadPending: false
    property bool _presetLoadedOnce: false
    property string _confActivePreset: ""

    Connections {
        target: (typeof LockscreenConfig !== "undefined") ? LockscreenConfig : null
        function onPresetApplied(name) {
            if (root.enabled && name && name !== "") {
                root.loadPreset(name)
            }
        }
    }

    FileView {
        id: lockscreenConfFile
        path: root.enabled ? root.lockscreenConfPath : ""
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: {
            if (!root.enabled) return
            root._confReloadPending = true
            reload()
        }
        onLoaded: {
            if (!root.enabled) return
            var txt = text()
            var isRuntimeChange = root._confReloadPending
            root._confReloadPending = false
            root._confLoadedOnce = true
            if (txt && txt.trim() !== "") {
                var m = txt.match(/^activePreset\s*=\s*([^\r\n#]+)/m)
                if (m && m[1]) {
                    var act = m[1].trim().replace(/^['"]|['"]$/g, "")
                    root._confActivePreset = act
                    if (act !== "" && act !== root.activePresetName) {
                        if (isRuntimeChange || root._presetLoadedOnce || presetFileView.path !== root.activePresetSymlink) {
                            LockBenchmark.log("LockscreenState", "lockscreen.conf parsed: activePreset is '" + act + "'")
                            root.activePresetName = act
                            root.loadPreset(act)
                        } else {
                            // En arranque inicial, active.json ya está cargándose; sólo actualizar el nombre esperado
                            root.activePresetName = act
                        }
                    }
                }
            }
        }
    }

    property int _loadStage: 0
    property var _loadCandidates: []
    function _tryNextPreset(reason) {
        var list = (root._loadCandidates && root._loadCandidates.length > 0)
            ? root._loadCandidates
            : root._buildLoadCandidates(root.activePresetName || "default", true)
        root._loadCandidates = list
        var curPath = presetFileView.path
        root._loadStage++
        while (root._loadStage < list.length && list[root._loadStage] === curPath) {
            root._loadStage++
        }
        if (root._loadStage >= list.length) {
            console.warn("[LockscreenState] Ningún preset válido (" + reason + "); UI mínima de respaldo")
            root.objects = []
            return
        }
        console.warn("[LockscreenState] Intento de preset falló (" + reason + "), probando: " + list[root._loadStage])
        presetFileView.path = list[root._loadStage]
    }

    property bool enabled: true
    FileView {
        id: presetFileView
        path: root.enabled ? root.activePresetSymlink : ""
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: if (root.enabled) reload()
        onLoaded: {
            if (!root.enabled) return
            var txt = text()
            if (!txt || txt.trim() === "") {
                root._tryNextPreset("archivo vacío o no encontrado: " + path)
                return
            }
            try {
                var parsed = JSON.parse(txt)
                if (parsed && Array.isArray(parsed.objects)) {
                    if (presetFileView.path === root.activePresetSymlink &&
                            root._confLoadedOnce &&
                            PresetSanitizer.isBuiltinPresetName(root._confActivePreset) &&
                            parsed.name !== root._confActivePreset) {
                        root.loadPreset(root._confActivePreset)
                        return
                    }
                    PresetSanitizer.migratePreset(parsed)
                    root._loadStage = 0
                    root._loadCandidates = []
                    root._presetLoadedOnce = true
                    root.schemaVersion = Number(parsed.schemaVersion) || 1
                    root.refWidth = (Number(parsed.refWidth) > 0) ? Number(parsed.refWidth) : 1920
                    root.refHeight = (Number(parsed.refHeight) > 0) ? Number(parsed.refHeight) : 1080
                    root.presetMeta = (parsed.meta && typeof parsed.meta === "object") ? parsed.meta : ({})
                    LockStateStore.replaceAll(parsed.state, parsed.objects)
                    LockAnimSlots.scanPreset(parsed.objects)
                    LockEnv.scanPresetDemands(parsed.objects)
                    root.objects = root.sanitizeObjects(parsed.objects)
                    if (parsed.name) {
                        root.activePresetName = parsed.name
                    }
                    if (LockBenchmark.loggingEnabled) {
                        LockBenchmark.log("LockscreenState", "Preset '" + root.activePresetName + "' loaded (" + root.objects.length + " objects):\n    • " + LockBenchmark.formatObjectsSummary(root.objects))
                    }
                } else {
                    root._tryNextPreset("formato inválido de preset: 'objects' no es un array en " + path)
                }
            } catch (e) {
                console.warn("[LockscreenState] Error parseando preset " + path + ":", e)
                root._tryNextPreset("error parseando JSON en " + path)
            }
        }
        onLoadFailed: {
            root._tryNextPreset("fallo de carga de " + presetFileView.path)
        }
    }

    onEnabledChanged: {
        if (root.enabled) {
            LockEnv.activeStateRef = root
            if (root.objects && root.objects.length > 0) {
                LockEnv.scanPresetDemands(root.objects)
            }
        } else if (LockEnv.activeStateRef === root) {
            LockEnv.activeStateRef = null
        }
    }

    Component.onCompleted: {
        if (root.enabled) {
            LockEnv.activeStateRef = root
            if (root.objects && root.objects.length > 0) {
                LockEnv.scanPresetDemands(root.objects)
            }
        } else {
            Quickshell.execDetached(["mkdir", "-p", root.presetsDir])
        }
        LockBenchmark.log("LockscreenState", "Initialized - Preset: '" + root.activePresetName + "' (" + (root.objects ? root.objects.length : 0) + " objects currently loaded)")
    }

    Component.onDestruction: {
        if (LockEnv.activeStateRef === root) {
            LockEnv.activeStateRef = null
        }
    }
}
