import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import ".."
import "../PresetSanitizer.js" as PresetSanitizer

// Gestión de presets JSON y config/lockscreen.conf. Requiere `editorState`.
Item {
    id: root

    property var editorState: null

    readonly property string shellRoot: (editorState ? editorState._configDir : (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell"
    readonly property string configDir: (editorState ? editorState._configDir : (Quickshell.env("HOME") + "/.config")) + "/cripertoshell"
    readonly property string presetsDir: editorState ? editorState.presetsDir : ""
    readonly property string thumbsDir: presetsDir !== "" ? (presetsDir + "/.thumbs") : ""
    readonly property string fallbackPresetsDir: editorState ? editorState.fallbackPresetsDir : ""
    readonly property string lockscreenConfPath: editorState ? editorState.lockscreenConfPath : ""
    readonly property string autosavePath: {
        var cache = Quickshell.env("XDG_CACHE_HOME")
        if (!cache || cache.trim() === "") cache = (Quickshell.env("HOME") || "/tmp") + "/.cache"
        return cache.trim() + "/cripertoshell/lockscreen_autosave.json"
    }
    readonly property string seedScriptPath: shellRoot + "/scripts/settings/seed-lockscreen-presets.sh"
    readonly property var builtinNames: ["default", "default_liquidglass", "default_classic"]
    readonly property var reservedNames: ["default", "default_liquidglass", "default_classic", "active"]

    property int thumbnailRevision: 0
    property var availableThumbs: ({})
    property bool hasRecoverableAutosave: false
    property string recoverablePresetName: ""
    property var _recoverablePayload: null
    property string _loadedDiskObjectsJson: ""
    property bool _skipNextAutosaveCheck: false

    property bool _seedRanOnce: false
    property bool loadedFromFallback: false
    property string _corruptPresetName: ""
    property bool hasExternalFileChange: false
    property string _lastSavedJson: ""
    property string _pendingSaveJson: ""
    property bool _afterDeleteRefreshFallback: false
    property bool _forceNextReload: false

    Process {
        id: seedPresetsProc
        command: ["bash", root.seedScriptPath, root.shellRoot, root.configDir]
        running: false
        onRunningChanged: {
            if (!running) {
                root._seedRanOnce = true
                listPresetsProc.tempPresets = []
                listPresetsProc.running = false
                listPresetsProc.running = true
            }
        }
    }

    // Listar Presets disponibles sin subshell bash/pipes/sed
    Process {
        id: listPresetsProc
        property var tempPresets: []
        command: ["find", root.presetsDir, "-maxdepth", "1", "-name", "*.json", "!", "-name", "active.json", "!", "-name", "default.json", "!", "-name", "default_liquidglass.json", "!", "-name", "default_classic.json", "-printf", "%f\n"]
        running: false
        onRunningChanged: {
            if (!running && root.editorState) {
                var list = listPresetsProc.tempPresets.slice().sort()
                root.editorState.availablePresets = list
                listPresetsProc.tempPresets = []
                if (root._afterDeleteRefreshFallback) {
                    root._afterDeleteRefreshFallback = false
                    var rem = list.filter(function(p) { return !PresetSanitizer.isReservedPresetName(p) })
                    if (rem.length > 0) {
                        root.applyPresetAsActive(rem[0])
                    } else {
                        root.editorState.activePresetName = "default"
                        if (typeof LockscreenConfig !== "undefined") {
                            LockscreenConfig.activePreset = "default"
                            if (typeof LockscreenConfig.flush === "function") LockscreenConfig.flush()
                        }
                        if (root.presetsDir && root.fallbackPresetsDir) {
                            applySymlinkProc.command = ["ln", "-sf", "--", root.fallbackPresetsDir + "/default.json", root.presetsDir + "/active.json"]
                            applySymlinkProc.running = false
                            applySymlinkProc.running = true
                        }
                        root.loadPreset("default")
                    }
                    return
                }
                var cur = root.editorState.activePresetName
                if (root.editorState.initialPresetOverride === "" && (cur === "" || (root.builtinNames.indexOf(cur) === -1 && list.indexOf(cur) === -1))) {
                    if (list.length > 0) {
                        root.editorState.activePresetName = list[0]
                        if (typeof LockscreenConfig !== "undefined") {
                            LockscreenConfig.activePreset = list[0]
                        }
                        root.loadPreset(list[0])
                    }
                } else if (cur !== "" && (!root.editorState.objects || root.editorState.objects.length === 0)) {
                    root.loadPreset(cur)
                }
            }
        }
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim().replace(/\.json$/, "")
                if (PresetSanitizer.isValidPresetName(p) && p !== "active" && root.builtinNames.indexOf(p) === -1 && listPresetsProc.tempPresets.indexOf(p) === -1) {
                    listPresetsProc.tempPresets.push(p)
                }
            }
        }
    }

    function refreshPresetsList() {
        if (root.presetsDir !== "") {
            Quickshell.execDetached(["mkdir", "-p", root.presetsDir])
        }
        if (!root._seedRanOnce) {
            seedPresetsProc.running = false
            seedPresetsProc.running = true
            return
        }
        listPresetsProc.tempPresets = []
        listPresetsProc.running = false
        listPresetsProc.running = true
        refreshThumbsList()
    }

    Process {
        id: listThumbsProc
        property var _tempThumbs: ({})
        command: ["find", root.thumbsDir, "-maxdepth", "1", "-name", "*.png", "-printf", "%f\n"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var fn = String(line || "").trim()
                if (fn.endsWith(".png") && fn.length > 4) {
                    listThumbsProc._tempThumbs[fn.slice(0, -4)] = true
                }
            }
        }
        onExited: {
            root.availableThumbs = Object.assign({}, listThumbsProc._tempThumbs)
            listThumbsProc._tempThumbs = ({})
        }
    }

    function refreshThumbsList() {
        if (!root.thumbsDir) return
        listThumbsProc._tempThumbs = ({})
        listThumbsProc.running = false
        listThumbsProc.running = true
    }

    function markThumbnailReady(pName) {
        if (!pName) return
        var next = Object.assign({}, root.availableThumbs)
        delete next[pName]
        root.availableThumbs = next
        next[pName] = true
        root.availableThumbs = next
        root.thumbnailRevision++
    }

    // Serializar estado a JSON
    function serializeState(presetName) {
        if (!root.editorState) return {}
        var es = root.editorState
        var rawObjs = es.objects.length > 0 ? es.objects : [es.createObjectByType("clock")]
        var cleanObjs = rawObjs.map(function(o) {
            if (!o || typeof o !== "object") return o
            var copy = Object.assign({}, o)
            if (copy.screenModels !== undefined) copy.screenModels = {}
            if (copy.wallpaperModels !== undefined) copy.wallpaperModels = {}
            if (copy.gradient !== undefined) copy.gradient = LockGradientUtils.clone(copy.gradient, "accent", "color4")
            if (copy.strokeGradient !== undefined) copy.strokeGradient = LockGradientUtils.clone(copy.strokeGradient, "accent", "text")
            if (copy.maskFeather !== undefined) copy.maskFeather = Number(copy.maskFeather) || 0.0
            return copy
        })
        var out = {
            schemaVersion: (es.schemaVersion > 0) ? es.schemaVersion : 1,
            refWidth: (es.refWidth > 0) ? es.refWidth : 1920,
            refHeight: (es.refHeight > 0) ? es.refHeight : 1080,
            name: presetName || es.activePresetName,
            objects: cleanObjs
        }
        var rootSt = LockStateStore.exportRootState()
        if (rootSt && Object.keys(rootSt).length > 0) {
            out.state = rootSt
        }
        if (es.presetMeta && typeof es.presetMeta === "object" && Object.keys(es.presetMeta).length > 0) {
            out.meta = Object.assign({}, es.presetMeta)
        }
        return out
    }

    function sanitizeObjects(list) {
        return PresetSanitizer.sanitizeObjects(list)
    }

    // Aplicar objeto JSON al EditorState
    function applyJsonObject(obj) {
        if (!obj || !root.editorState) return
        var sanWarnings = []
        PresetSanitizer.migratePreset(obj, sanWarnings)
        var es = root.editorState
        es.schemaVersion = (Number(obj.schemaVersion) > 0) ? Number(obj.schemaVersion) : 1
        es.refWidth = (Number(obj.refWidth) > 0) ? Number(obj.refWidth) : 1920
        es.refHeight = (Number(obj.refHeight) > 0) ? Number(obj.refHeight) : 1080
        es.presetMeta = (obj.meta && typeof obj.meta === "object") ? Object.assign({}, obj.meta) : ({})
        LockStateStore.replaceAll(obj.state, obj.objects)
        if (obj.objects && Array.isArray(obj.objects) && obj.objects.length > 0) {
            es.objects = PresetSanitizer.sanitizeObjects(obj.objects, sanWarnings)
        } else {
            var single = es.createObjectByType("clock", "clock_1", I18n.t("lockscreen.widgets.main_clock", "Main Clock"), 1)
            var fields = ["posX_ratio","posY_ratio","baseWidth","baseHeight","scaleX","scaleY",
                          "uniformScale","rotation","elementOpacity","fontChoice","useSystemFont",
                          "customFontFamily","baseFontSize","timeFormat","letterSpacing","textAlign",
                          "textColorChoice","isCustomColor","customHex","customHue","customSat",
                          "customVal","strokeEnabled","strokeWidth","strokeColorChoice",
                          "shadowEnabled","shadowOffsetX","shadowOffsetY","shadowBlur",
                          "shadowColorChoice","customShadowHex","customShadowAlpha",
                          "blurEnabled","blurAmount","blurMax","glassTintOpacity",
                          "liquidGlassEnabled","liquidBezel","liquidThickness","liquidIor","liquidDispersion",
                          "liquidFrost","liquidSaturation","liquidRim","liquidLightAngle","liquidTintAmount",
                          "gradient","strokeGradient","maskFeather",
                          "targetScreen","focusMode","responsiveScale","glyphOffsetY","glyphOffsetX"]
            for (var i = 0; i < fields.length; i++) {
                var f = fields[i]
                if (obj[f] !== undefined) single[f] = obj[f]
            }
            es.objects = [single]
        }
        es.selectedObjectId = ""
        es.selectedObjectIds = []
        es.syncFromSelectedObject()
        if (typeof es.resetHistory === "function") {
            es.resetHistory()
        }
        root._loadedDiskObjectsJson = JSON.stringify(es.objects || [])
        if (sanWarnings.length > 0) {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_sanitized", "Preset repaired (%1 schema adjustments)").replace("%1", String(sanWarnings.length)), "warn")
        }
        if (root._skipNextAutosaveCheck) {
            root._skipNextAutosaveCheck = false
        } else {
            autosaveReader.reload()
        }
    }

    property double _lastSelfWriteMs: 0
    property var _loadCandidates: []
    property int _loadIdx: 0

    function _buildLoadCandidates(pName) {
        var c = []
        if (PresetSanitizer.isValidPresetName(pName)) {
            if (root.builtinNames.indexOf(pName) !== -1) {
                if (root.fallbackPresetsDir) c.push(root.fallbackPresetsDir + "/" + pName + ".json")
            } else {
                if (root.presetsDir) c.push(root.presetsDir + "/" + pName + ".json")
                if (root.fallbackPresetsDir) c.push(root.fallbackPresetsDir + "/" + pName + ".json")
            }
        }
        if (root.fallbackPresetsDir) c.push(root.fallbackPresetsDir + "/default.json")
        return c.filter(function(p, i) { return p !== "" && (i === 0 || p !== c[i - 1]) })
    }

    function _handlePresetLoadFailure(isParseError) {
        if (isParseError && root._loadIdx === 0 && root.editorState) {
            var badName = root.editorState.activePresetName || ""
            if (badName !== "" && !PresetSanitizer.isReservedPresetName(badName)) {
                root._corruptPresetName = badName
            }
            root.loadedFromFallback = true
            root.editorState.notify(I18n.t("lockscreen.editor.presets_ui.msg_parse_fallback", "Preset '%1' could not be parsed; opened backup safely").replace("%1", badName || "preset"), "warn")
        }
        root._loadIdx++
        if (root._loadIdx > 0) {
            root.loadedFromFallback = true
        }
        if (root._loadIdx < root._loadCandidates.length) {
            var nextPath = root._loadCandidates[root._loadIdx]
            if (presetFileView.path === nextPath) {
                presetFileView.reload()
            } else {
                presetFileView.path = nextPath
            }
        }
    }

    FileView {
        id: presetFileView
        path: ""
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: {
            if (Date.now() - root._lastSelfWriteMs < 1500) return
            if (root.editorState && root.editorState.hasUnsavedChanges && !root._forceNextReload) {
                root.hasExternalFileChange = true
                root.editorState.notify(I18n.t("lockscreen.editor.presets_ui.msg_external_change", "Preset modified externally — unsaved edits preserved"), "warn")
                return
            }
            root._forceNextReload = false
            reload()
        }
        onLoaded: {
            var txt = text()
            if (txt && txt.trim() !== "") {
                if (root._lastSavedJson !== "" && txt === root._lastSavedJson && root._loadIdx === 0 && !root._forceNextReload) {
                    return
                }
                root._forceNextReload = false
                try {
                    var parsed = JSON.parse(txt)
                    if (root._loadIdx === 0) {
                        root.loadedFromFallback = false
                        root._corruptPresetName = ""
                    } else {
                        root.loadedFromFallback = true
                    }
                    root.hasExternalFileChange = false
                    root.applyJsonObject(parsed)
                } catch (e) {
                    console.warn("[PresetManager] Error parseando preset " + path + ":", e)
                    root._handlePresetLoadFailure(true)
                }
            } else if (path !== "") {
                root._handlePresetLoadFailure(false)
            }
        }
        onLoadFailed: {
            if (path !== "") {
                root._handlePresetLoadFailure(false)
            }
        }
    }

    function loadPreset(name) {
        var rawName = name || (root.editorState && root.editorState.activePresetName ? root.editorState.activePresetName : "default")
        var pName = PresetSanitizer.isValidPresetName(rawName) ? rawName.trim() : "default"
        if (rawName && pName === "default" && rawName !== "default") {
            console.warn("[PresetManager] Nombre de preset inválido en loadPreset:", rawName)
        }
        if (root.editorState && root.editorState.activePresetName !== pName) {
            root.editorState.activePresetName = pName
        }
        root.loadedFromFallback = false
        root._corruptPresetName = ""
        root.hasExternalFileChange = false
        root._lastSavedJson = ""
        root._forceNextReload = true
        root._loadCandidates = root._buildLoadCandidates(pName)
        root._loadIdx = 0
        if (root._loadCandidates.length === 0) return
        var newPath = root._loadCandidates[0]
        if (presetFileView.path === newPath) {
            presetFileView.reload()
        } else {
            presetFileView.path = newPath
        }
    }

    Process {
        id: symlinkEnsureDirProc
        property string pendingPreset: ""
        command: ["mkdir", "-p", root.presetsDir]
        running: false
        onExited: code => {
            var pName = symlinkEnsureDirProc.pendingPreset
            if (!PresetSanitizer.isValidPresetName(pName) || pName === "active") return
            checkPresetExistsProc.presetToCheck = pName
            checkPresetExistsProc.running = false
            checkPresetExistsProc.running = true
        }
    }

    // Aplicar preset como activo mediante ConfigBinder + symlink directo (sin bash -c ni sed)
    Process {
        id: checkPresetExistsProc
        property string presetToCheck: ""
        command: ["test", "-f", root.presetsDir + "/" + presetToCheck + ".json"]
        running: false
        onExited: code => {
            var pName = checkPresetExistsProc.presetToCheck
            if (!PresetSanitizer.isValidPresetName(pName)) return
            var target = (!PresetSanitizer.isBuiltinPresetName(pName) && code === 0) ? (pName + ".json") : (root.fallbackPresetsDir + "/" + pName + ".json")
            applySymlinkProc.command = ["ln", "-sf", "--", target, root.presetsDir + "/active.json"]
            applySymlinkProc.running = false
            applySymlinkProc.running = true
        }
    }

    Process {
        id: applySymlinkProc
        command: ["ln", "-sf", "--", "default.json", root.presetsDir + "/active.json"]
        running: false
        onRunningChanged: {
            if (!running) root.refreshPresetsList()
        }
    }

    function _syncActiveConfigAndSymlink(pName) {
        if (!PresetSanitizer.isValidPresetName(pName) || pName === "active") return
        if (typeof LockscreenConfig !== "undefined") {
            LockscreenConfig.activePreset = pName
            if (typeof LockscreenConfig.flush === "function") {
                LockscreenConfig.flush()
            }
        }
        if (root.presetsDir !== "") {
            symlinkEnsureDirProc.pendingPreset = pName
            symlinkEnsureDirProc.running = false
            symlinkEnsureDirProc.running = true
        } else {
            checkPresetExistsProc.presetToCheck = pName
            checkPresetExistsProc.running = false
            checkPresetExistsProc.running = true
        }
    }

    function applyPresetAsActive(name) {
        if (!root.editorState) return
        var es = root.editorState
        var pName = (name || es.activePresetName || "").trim()
        if (!PresetSanitizer.isValidPresetName(pName) || pName === "active") {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_invalid_activate", "'%1' is not a valid preset to activate").replace("%1", (pName || "")), "warn")
            return
        }
        root._syncActiveConfigAndSymlink(pName)
        es.activePresetName = pName
        root.loadPreset(pName)
        es.notify(I18n.t("lockscreen.editor.presets_ui.msg_applied_active", "Preset '%1' applied as active!").replace("%1", pName), "save")
    }

    // Guardar cambios en el preset actual (con clonado automático si se edita un predeterminado)
    property string _pendingSavePresetName: ""
    property string _pendingSaveClonedFrom: ""
    property string _pendingSaveSwitchKind: ""
    property string _pendingSaveSwitchTarget: ""
    property string _pendingSaveObjectsJson: ""
    property bool _saveInProgress: false

    Process {
        id: saveEnsureDirProc
        command: ["mkdir", "-p", root.presetsDir]
        running: false
        onExited: code => {
            var pName = root._pendingSavePresetName
            if (!pName || !root.presetsDir) {
                root._onPresetWritten(false, "invalid presetsDir")
                return
            }
            root._lastSelfWriteMs = Date.now()
            presetWriter.path = root.presetsDir + "/" + pName + ".json"
            presetWriter.setText(root._pendingSaveJson)
        }
    }

    FileView {
        id: presetWriter
        atomicWrites: true
        printErrors: true
        onSaved: root._onPresetWritten(true)
        onSaveFailed: (error) => root._onPresetWritten(false, error)
    }

    function _suggestBuiltinCloneName(tpl) {
        var existing = (root.editorState && root.editorState.availablePresets) ? root.editorState.availablePresets : []
        if (typeof LockscreenConfig !== "undefined" && typeof LockscreenConfig.suggestCloneName === "function") {
            return LockscreenConfig.suggestCloneName(tpl, existing)
        }
        var base = PresetSanitizer.sanitizePresetName(tpl + "_custom") || "custom_preset"
        if (existing.indexOf(base) === -1 && !PresetSanitizer.isReservedPresetName(base)) return base
        var idx = 2
        while (idx < 100) {
            var cand = base + "_" + idx
            if (existing.indexOf(cand) === -1 && !PresetSanitizer.isReservedPresetName(cand)) return cand
            idx++
        }
        return base + "_" + Date.now()
    }

    function _onPresetWritten(success, error) {
        root._saveInProgress = false
        if (!root.editorState) return
        var es = root.editorState
        var pName = root._pendingSavePresetName
        var clonedFrom = root._pendingSaveClonedFrom
        var switchKind = root._pendingSaveSwitchKind
        var switchTarget = root._pendingSaveSwitchTarget
        var savedObjectsJson = root._pendingSaveObjectsJson
        root._pendingSaveClonedFrom = ""
        root._pendingSaveSwitchKind = ""
        root._pendingSaveSwitchTarget = ""
        root._pendingSaveObjectsJson = ""
        root._lastSelfWriteMs = Date.now()
        if (success) {
            root._lastSavedJson = root._pendingSaveJson
            if (savedObjectsJson !== "") {
                root._loadedDiskObjectsJson = savedObjectsJson
            }
            root.loadedFromFallback = false
            root._corruptPresetName = ""
            root.hasExternalFileChange = false

            if (!PresetSanitizer.isBuiltinPresetName(pName)) {
                var curList = (es.availablePresets || []).slice()
                if (curList.indexOf(pName) === -1) {
                    curList.push(pName)
                    curList.sort()
                    es.availablePresets = curList
                }
            }

            if (switchKind !== "") {
                if (typeof es.markPresetSaved === "function") es.markPresetSaved()
                root.discardAutosave()
                root.refreshPresetsList()
                if (clonedFrom !== "") {
                    es.notify(I18n.t("lockscreen.editor.presets_ui.msg_cloned_saved", "Default preset cloned with your changes as '%1'!").replace("%1", pName), "save")
                } else {
                    es.notify(I18n.t("lockscreen.editor.presets_ui.msg_saved", "Preset '%1' saved!").replace("%1", pName), "save")
                }
                if (switchKind === "apply") root.applyPresetAsActive(switchTarget)
                else if (switchKind === "load") root.loadPreset(switchTarget)
                else if (switchKind === "reload") root.loadPreset(es.activePresetName)
                else if (switchKind === "clone") root.cloneBuiltinPreset(switchTarget)
                return
            }

            root._syncActiveConfigAndSymlink(pName)
            es.activePresetName = pName
            if (typeof es.markPresetSaved === "function") es.markPresetSaved()
            root.discardAutosave()
            root.scheduleThumbnailCapture(pName)
            if (clonedFrom !== "") {
                es.notify(I18n.t("lockscreen.editor.presets_ui.msg_cloned_saved", "Default preset cloned with your changes as '%1'!").replace("%1", pName), "save")
            } else {
                es.notify(I18n.t("lockscreen.editor.presets_ui.msg_saved", "Preset '%1' saved!").replace("%1", pName), "save")
            }
        } else {
            console.warn("[PresetManager] Error guardando preset " + pName + ":", error)
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_save_failed", "Could not save"), "warn")
        }
    }

    function saveCurrentPreset(name, postSwitchKind, postSwitchTarget) {
        if (!root.editorState || root._saveInProgress) return
        var es = root.editorState
        var requested = (name || es.activePresetName || "").trim()
        if (!PresetSanitizer.isValidPresetName(requested)) {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_invalid_name", "Invalid preset name: '%1'").replace("%1", requested), "warn")
            return
        }

        var pName = requested
        var clonedFrom = ""
        if (PresetSanitizer.isBuiltinPresetName(requested)) {
            clonedFrom = requested
            pName = root._suggestBuiltinCloneName(requested)
        } else if (PresetSanitizer.isReservedPresetName(pName)) {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_reserved_name", "Cannot save with reserved name '%1'").replace("%1", pName), "warn")
            return
        }

        if (clonedFrom === "" && root.loadedFromFallback && root._corruptPresetName !== "" && pName === root._corruptPresetName) {
            pName = pName + "_recovered"
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_saved_recovered", "Loaded from fallback; saving as '%1' to protect damaged file").replace("%1", pName), "warn")
        }

        if (es.hasDuplicateObjects) {
            var errors = es.duplicateValidationErrors || []
            var desc = errors.length > 0 ? errors.join(", ") : I18n.t("lockscreen.editor.presets_ui.msg_dup_fallback", "duplicate items")
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_dup_err", "Cannot save: duplicate elements (%1)").replace("%1", desc), "warn")
            return
        }

        var data = serializeState(pName)
        var jsonStr = JSON.stringify(data, null, 2)
        root._saveInProgress = true
        root._pendingSaveJson = jsonStr
        root._pendingSaveObjectsJson = JSON.stringify((data && data.objects) ? data.objects : [])
        root._pendingSavePresetName = pName
        root._pendingSaveClonedFrom = clonedFrom
        root._pendingSaveSwitchKind = postSwitchKind || ""
        root._pendingSaveSwitchTarget = postSwitchTarget || ""
        if (root.presetsDir !== "") {
            saveEnsureDirProc.running = false
            saveEnsureDirProc.running = true
        } else {
            root._lastSelfWriteMs = Date.now()
            presetWriter.path = root.presetsDir + "/" + pName + ".json"
            presetWriter.setText(jsonStr)
        }
    }

    // Crear nuevo preset desde plantilla default sin shell ni sed
    property string _pendingCreateName: ""

    FileView {
        id: defaultSeedReader
        path: ""
        preload: false
        printErrors: false
        onLoaded: {
            var pName = root._pendingCreateName
            root._pendingCreateName = ""
            if (!PresetSanitizer.isValidPresetName(pName) || !root.editorState) return
            root.loadedFromFallback = false
            root._corruptPresetName = ""
            var txt = text()
            if (txt && txt.trim() !== "") {
                try {
                    var parsed = JSON.parse(txt)
                    parsed.name = pName
                    root.applyJsonObject(parsed)
                    root.saveCurrentPreset(pName)
                    return
                } catch (e) {
                    console.warn("[PresetManager] Error leyendo plantilla default:", e)
                }
            }
            root.saveCurrentPreset(pName)
        }
        onLoadFailed: {
            var pName = root._pendingCreateName
            root._pendingCreateName = ""
            if (PresetSanitizer.isValidPresetName(pName)) {
                root.loadedFromFallback = false
                root._corruptPresetName = ""
                root.saveCurrentPreset(pName)
            }
        }
    }

    function createNewPresetFromDefault(newName, templateName) {
        if (!root.editorState) return
        var es = root.editorState
        var cleanName = PresetSanitizer.sanitizePresetName(newName || "")
        if (cleanName === "") {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_bad_chars", "Invalid preset name (use letters, numbers, '_' or '-')"), "warn")
            return
        }
        if (PresetSanitizer.isReservedPresetName(cleanName)) {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_name_reserved", "The name '%1' is reserved").replace("%1", cleanName), "warn")
            return
        }
        if (es.availablePresets && es.availablePresets.indexOf(cleanName) !== -1) {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_exists", "A preset named '%1' already exists").replace("%1", cleanName), "warn")
            return
        }
        var tpl = (templateName && root.builtinNames.indexOf(templateName) !== -1) ? templateName : "default"
        root._pendingCreateName = cleanName
        defaultSeedReader.path = root.fallbackPresetsDir + "/" + tpl + ".json"
        defaultSeedReader.reload()
    }

    function cloneBuiltinPreset(templateName) {
        var tpl = (templateName && root.builtinNames.indexOf(templateName) !== -1) ? templateName : "default"
        if (root.editorState && root.editorState.activePresetName === tpl) {
            saveCurrentPreset(tpl)
            return
        }
        var target = root._suggestBuiltinCloneName(tpl)
        createNewPresetFromDefault(target, tpl)
    }

    // Eliminar preset personalizado
    Process {
        id: deletePresetProc
        property string targetFile: ""
        property bool deletedWasActive: false
        command: ["rm", "-f", "--", targetFile]
        running: false
        onExited: code => {
            if (deletePresetProc.deletedWasActive) {
                root._afterDeleteRefreshFallback = true
                deletePresetProc.deletedWasActive = false
            }
            root.refreshPresetsList()
        }
    }

    function deletePreset(name) {
        var clean = (name || "").trim()
        if (!PresetSanitizer.isValidPresetName(clean) || PresetSanitizer.isReservedPresetName(clean)) {
            if (root.editorState) root.editorState.notify(I18n.t("lockscreen.editor.presets_ui.msg_cannot_delete", "Cannot delete preset '%1'").replace("%1", clean), "warn")
            return
        }
        deletePresetProc.deletedWasActive = Boolean(root.editorState && root.editorState.activePresetName === clean)
        deletePresetProc.targetFile = root.presetsDir + "/" + clean + ".json"
        deletePresetProc.running = false
        deletePresetProc.running = true
    }

    // Guardar Como / Thumbnails / Importar y Exportar JSON / Autoguardado 30s
    function savePresetAs(newName) {
        if (!root.editorState) return
        var es = root.editorState
        var clean = PresetSanitizer.sanitizePresetName(newName || "")
        if (clean === "") {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_bad_chars", "Invalid preset name (use letters, numbers, '_' or '-')"), "warn")
            return
        }
        if (PresetSanitizer.isReservedPresetName(clean)) {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_reserved_name", "Cannot save with reserved name '%1'").replace("%1", clean), "warn")
            return
        }
        es.activePresetName = clean
        root.saveCurrentPreset(clean)
    }

    property string _pendingThumbPreset: ""

    Timer {
        id: thumbCaptureDelay
        interval: 120
        repeat: false
        onTriggered: {
            if (!root.editorState || !root.thumbsDir || !root._pendingThumbPreset) return
            var p = root._pendingThumbPreset
            root._pendingThumbPreset = ""
            root.editorState.thumbnailCaptureRequested(p, root.thumbsDir + "/" + p + ".png")
        }
    }

    function scheduleThumbnailCapture(pName) {
        if (!pName || !root.thumbsDir) return
        Quickshell.execDetached(["mkdir", "-p", root.thumbsDir])
        root._pendingThumbPreset = pName
        thumbCaptureDelay.restart()
    }

    // Importar & Exportar vía XDG Desktop Portal (qs-helper file-picker)
    readonly property string qsHelperBin: root.shellRoot + "/bin/qs-helper"
    property string _pendingImportPath: ""
    property string _pendingExportPath: ""

    Process {
        id: importPickerProc
        command: [
            root.qsHelperBin, "file-picker",
            "--title", I18n.t("lockscreen.editor.presets_ui.import_title", "Import Lockscreen Preset (JSON)"),
            "--filter", "JSON:*.json"
        ]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var p = String(line || "").trim()
                if (p !== "" && p !== "undefined") root._pendingImportPath = p
            }
        }
        onExited: code => {
            var sel = root._pendingImportPath
            root._pendingImportPath = ""
            if (code === 0 && sel !== "") {
                importFileReader.path = sel
                importFileReader.reload()
            }
        }
    }

    FileView {
        id: importFileReader
        path: ""
        preload: false
        printErrors: false
        onLoaded: {
            if (!root.editorState) return
            var es = root.editorState
            try {
                var parsed = JSON.parse(text())
                if (!parsed || typeof parsed !== "object") throw new Error("Invalid JSON")
                var rawBase = (parsed.name && String(parsed.name).trim() !== "") ? String(parsed.name) : "imported_preset"
                var cleanName = PresetSanitizer.sanitizePresetName(rawBase) || "imported_preset"
                if (PresetSanitizer.isReservedPresetName(cleanName)) cleanName = cleanName + "_custom"
                if (es.availablePresets && es.availablePresets.indexOf(cleanName) !== -1) {
                    cleanName = cleanName + "_" + (Date.now() % 10000)
                }
                parsed.name = cleanName
                root._skipNextAutosaveCheck = true
                root.applyJsonObject(parsed)
                es.activePresetName = cleanName
                root.saveCurrentPreset(cleanName)
                es.notify(I18n.t("lockscreen.editor.presets_ui.msg_imported", "Imported preset '%1'").replace("%1", cleanName), "save")
            } catch (e) {
                console.warn("[PresetManager] Import error:", e)
                es.notify(I18n.t("lockscreen.editor.presets_ui.msg_import_err", "Invalid or unreadable JSON preset"), "warn")
            }
        }
    }

    function importPresetFromFile() {
        if (importPickerProc.running) return
        root._pendingImportPath = ""
        importPickerProc.running = true
    }

    Process {
        id: exportPickerProc
        command: [
            root.qsHelperBin, "file-picker", "--save",
            "--title", I18n.t("lockscreen.editor.presets_ui.export_title", "Export Lockscreen Preset (JSON)"),
            "--current-name", ((root.editorState && root.editorState.activePresetName) ? root.editorState.activePresetName : "preset") + ".json",
            "--filter", "JSON:*.json"
        ]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var p = String(line || "").trim()
                if (p !== "" && p !== "undefined") root._pendingExportPath = p
            }
        }
        onExited: code => {
            var dest = root._pendingExportPath
            root._pendingExportPath = ""
            if (code === 0 && dest !== "" && root.editorState) {
                if (!dest.toLowerCase().endsWith(".json")) dest += ".json"
                var data = root.serializeState(root.editorState.activePresetName)
                exportFileWriter.path = dest
                exportFileWriter.setText(JSON.stringify(data, null, 2))
            }
        }
    }

    FileView {
        id: exportFileWriter
        atomicWrites: true
        printErrors: true
        onSaved: {
            if (root.editorState) {
                root.editorState.notify(I18n.t("lockscreen.editor.presets_ui.msg_exported", "Preset exported successfully"), "save")
            }
        }
        onSaveFailed: {
            if (root.editorState) {
                root.editorState.notify(I18n.t("lockscreen.editor.presets_ui.msg_export_err", "Could not export preset"), "warn")
            }
        }
    }

    function exportActivePreset() {
        if (exportPickerProc.running) return
        root._pendingExportPath = ""
        exportPickerProc.running = true
    }

    Process {
        id: autosaveMkdirProc
        property string pendingJson: ""
        running: false
        onExited: (code) => {
            if (code === 0 && pendingJson !== "") {
                autosaveWriter.path = root.autosavePath
                autosaveWriter.setText(pendingJson)
            }
            pendingJson = ""
        }
        Component.onDestruction: running = false
    }

    // Autoguardado cada 30s en $XDG_CACHE_HOME/cripertoshell/lockscreen_autosave.json
    Timer {
        id: autosaveTimer
        interval: 30000
        repeat: true
        running: Boolean(root.editorState && root.editorState.hasUnsavedChanges)
        onTriggered: {
            if (!root.editorState || !root.editorState.hasUnsavedChanges) return
            var cacheDir = root.autosavePath.slice(0, root.autosavePath.lastIndexOf("/"))
            var payload = {
                presetName: root.editorState.activePresetName || "",
                savedAtMs: Date.now(),
                data: root.serializeState(root.editorState.activePresetName)
            }
            autosaveMkdirProc.running = false
            autosaveMkdirProc.pendingJson = JSON.stringify(payload)
            autosaveMkdirProc.command = ["mkdir", "-p", cacheDir]
            autosaveMkdirProc.running = true
        }
    }

    FileView {
        id: autosaveWriter
        atomicWrites: true
        printErrors: false
    }

    FileView {
        id: autosaveReader
        path: root.autosavePath
        preload: false
        printErrors: false
        onLoaded: {
            if (!root.editorState) return
            try {
                var txt = (text() || "").trim()
                if (txt === "" || txt === "{}") {
                    root.hasRecoverableAutosave = false
                    root._recoverablePayload = null
                    return
                }
                var parsed = JSON.parse(txt)
                if (!parsed || !parsed.data || !parsed.presetName) return
                var ageMs = Date.now() - (Number(parsed.savedAtMs) || 0)
                if (ageMs < 0 || ageMs > 7 * 86400 * 1000) return
                if (parsed.presetName !== root.editorState.activePresetName) return
                var autoJson = JSON.stringify((parsed.data && parsed.data.objects) ? parsed.data.objects : [])
                if (autoJson !== "" && autoJson !== root._loadedDiskObjectsJson) {
                    root._recoverablePayload = parsed.data
                    root.recoverablePresetName = parsed.presetName
                    root.hasRecoverableAutosave = true
                }
            } catch (e) {
                root.hasRecoverableAutosave = false
            }
        }
    }

    function restoreAutosave() {
        if (!root.hasRecoverableAutosave || !root._recoverablePayload || !root.editorState) return
        var data = root._recoverablePayload
        root._skipNextAutosaveCheck = true
        root.applyJsonObject(data)
        if (typeof root.editorState.markPresetDirty === "function") {
            root.editorState.markPresetDirty()
        }
        root.hasRecoverableAutosave = false
        root._recoverablePayload = null
        root.editorState.notify(I18n.t("lockscreen.editor.presets_ui.msg_autosave_restored", "Autosave restored — remember to Save"), "info")
    }

    function discardAutosave() {
        root.hasRecoverableAutosave = false
        root.recoverablePresetName = ""
        root._recoverablePayload = null
        if (root.autosavePath !== "") {
            Quickshell.execDetached(["rm", "-f", "--", root.autosavePath])
        }
    }

    Component.onDestruction: {
        seedPresetsProc.running = false
        listPresetsProc.running = false
        symlinkEnsureDirProc.running = false
        checkPresetExistsProc.running = false
        applySymlinkProc.running = false
        saveEnsureDirProc.running = false
        deletePresetProc.running = false
        importPickerProc.running = false
        exportPickerProc.running = false
        listThumbsProc.running = false
    }
}
