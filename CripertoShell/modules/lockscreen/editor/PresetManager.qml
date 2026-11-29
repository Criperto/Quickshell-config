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
    readonly property string fallbackPresetsDir: editorState ? editorState.fallbackPresetsDir : ""
    readonly property string lockscreenConfPath: editorState ? editorState.lockscreenConfPath : ""
    readonly property string seedScriptPath: shellRoot + "/scripts/settings/seed-lockscreen-presets.sh"
    readonly property var builtinNames: ["default", "default_liquidglass"]
    readonly property var reservedNames: ["default", "default_liquidglass", "active"]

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
        command: ["find", root.presetsDir, "-maxdepth", "1", "-name", "*.json", "!", "-name", "active.json", "!", "-name", "default.json", "!", "-name", "default_liquidglass.json", "-printf", "%f\n"]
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
                if (root.editorState.initialPresetOverride === "" && (cur === "" || root.builtinNames.indexOf(cur) !== -1 || list.indexOf(cur) === -1)) {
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
        PresetSanitizer.migratePreset(obj)
        var es = root.editorState
        es.schemaVersion = (Number(obj.schemaVersion) > 0) ? Number(obj.schemaVersion) : 1
        es.refWidth = (Number(obj.refWidth) > 0) ? Number(obj.refWidth) : 1920
        es.refHeight = (Number(obj.refHeight) > 0) ? Number(obj.refHeight) : 1080
        es.presetMeta = (obj.meta && typeof obj.meta === "object") ? Object.assign({}, obj.meta) : ({})
        LockStateStore.replaceAll(obj.state, obj.objects)
        if (obj.objects && Array.isArray(obj.objects) && obj.objects.length > 0) {
            es.objects = PresetSanitizer.sanitizeObjects(obj.objects)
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
    }

    property double _lastSelfWriteMs: 0
    property var _loadCandidates: []
    property int _loadIdx: 0

    function _buildLoadCandidates(pName) {
        var c = []
        if (PresetSanitizer.isValidPresetName(pName)) {
            if (root.presetsDir) c.push(root.presetsDir + "/" + pName + ".json")
            if (root.fallbackPresetsDir) c.push(root.fallbackPresetsDir + "/" + pName + ".json")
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
            var target = (code === 0) ? (pName + ".json") : (root.fallbackPresetsDir + "/" + pName + ".json")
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

    // Guardar cambios en el preset actual (con creación sincronizada de directorio y protección contra sobrescritura)
    property string _pendingSavePresetName: ""

    Process {
        id: saveEnsureDirProc
        command: ["mkdir", "-p", root.presetsDir]
        running: false
        onExited: code => {
            var pName = root._pendingSavePresetName
            if (!pName || !root.presetsDir) return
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

    function _onPresetWritten(success, error) {
        if (!root.editorState) return
        var es = root.editorState
        var pName = root._pendingSavePresetName
        root._lastSelfWriteMs = Date.now()
        if (success) {
            root._lastSavedJson = root._pendingSaveJson
            root.loadedFromFallback = false
            root._corruptPresetName = ""
            root.hasExternalFileChange = false
            root._syncActiveConfigAndSymlink(pName)
            es.activePresetName = pName
            if (typeof es.markPresetSaved === "function") es.markPresetSaved()
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_saved", "Preset '%1' saved!").replace("%1", pName), "save")
        } else {
            console.warn("[PresetManager] Error guardando preset " + pName + ":", error)
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_save_failed", "Could not save"), "warn")
        }
    }

    function saveCurrentPreset(name) {
        if (!root.editorState) return
        var es = root.editorState
        var pName = (name || es.activePresetName || "").trim()
        if (!PresetSanitizer.isValidPresetName(pName)) {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_invalid_name", "Invalid preset name: '%1'").replace("%1", pName), "warn")
            return
        }
        if (PresetSanitizer.isReservedPresetName(pName)) {
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_reserved_name", "Cannot save with reserved name '%1'").replace("%1", pName), "warn")
            return
        }

        if (root.loadedFromFallback && root._corruptPresetName !== "" && pName === root._corruptPresetName) {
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
        root._pendingSaveJson = jsonStr
        root._pendingSavePresetName = pName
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

    function createNewPresetFromDefault(newName) {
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
        root._pendingCreateName = cleanName
        defaultSeedReader.path = root.fallbackPresetsDir + "/default.json"
        defaultSeedReader.reload()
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

    Component.onDestruction: {
        seedPresetsProc.running = false
        listPresetsProc.running = false
        symlinkEnsureDirProc.running = false
        checkPresetExistsProc.running = false
        applySymlinkProc.running = false
        saveEnsureDirProc.running = false
        deletePresetProc.running = false
    }
}
