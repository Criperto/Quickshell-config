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
        return {
            name: presetName || es.activePresetName,
            objects: cleanObjs
        }
    }

    function sanitizeObjects(list) {
        return PresetSanitizer.sanitizeObjects(list)
    }

    // Aplicar objeto JSON al EditorState
    function applyJsonObject(obj) {
        if (!obj || !root.editorState) return
        var es = root.editorState
        LockStateStore.replaceAll(obj.state, obj.objects)
        if (obj.objects && Array.isArray(obj.objects)) {
            LockAnimSlots.scanPreset(obj.objects)
            LockEnv.scanForMediaProgress(obj.objects)
        }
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

    function _handlePresetLoadFailure() {
        root._loadIdx++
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
            reload()
        }
        onLoaded: {
            var txt = text()
            if (txt && txt.trim() !== "") {
                try {
                    var parsed = JSON.parse(txt)
                    root.applyJsonObject(parsed)
                } catch (e) {
                    console.warn("[PresetManager] Error parseando preset " + path + ":", e)
                    root._handlePresetLoadFailure()
                }
            } else if (path !== "") {
                root._handlePresetLoadFailure()
            }
        }
        onLoadFailed: {
            if (path !== "") {
                root._handlePresetLoadFailure()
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
        if (root.presetsDir !== "") {
            Quickshell.execDetached(["mkdir", "-p", root.presetsDir])
        }
        if (typeof LockscreenConfig !== "undefined") {
            LockscreenConfig.activePreset = pName
            if (typeof LockscreenConfig.flush === "function") {
                LockscreenConfig.flush()
            }
        }
        checkPresetExistsProc.presetToCheck = pName
        checkPresetExistsProc.running = false
        checkPresetExistsProc.running = true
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
        es.saveFeedback = true
        es.saveMsg = I18n.t("lockscreen.editor.presets_ui.msg_applied_active", "Preset '%1' applied as active!").replace("%1", pName)
        feedbackTimer.restart()
    }

    // Guardar cambios en el preset actual
    property string _pendingSavePresetName: ""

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
            root._syncActiveConfigAndSymlink(pName)
            es.activePresetName = pName
            if (typeof es.markPresetSaved === "function") es.markPresetSaved()
            es.saveFeedback = true
            es.saveMsg = I18n.t("lockscreen.editor.presets_ui.msg_saved", "Preset '%1' saved!").replace("%1", pName)
            feedbackTimer.restart()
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

        if (es.hasDuplicateObjects) {
            var errors = es.duplicateValidationErrors || []
            var desc = errors.length > 0 ? errors.join(", ") : I18n.t("lockscreen.editor.presets_ui.msg_dup_fallback", "duplicate items")
            es.notify(I18n.t("lockscreen.editor.presets_ui.msg_dup_err", "Cannot save: duplicate elements (%1)").replace("%1", desc), "warn")
            return
        }

        if (root.presetsDir !== "") {
            Quickshell.execDetached(["mkdir", "-p", root.presetsDir])
        }

        var data = serializeState(pName)
        var jsonStr = JSON.stringify(data, null, 2)
        root._lastSelfWriteMs = Date.now()
        root._pendingSavePresetName = pName
        presetWriter.path = root.presetsDir + "/" + pName + ".json"
        presetWriter.setText(jsonStr)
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
        if (es.objects && es.objects.length > 0) {
            saveCurrentPreset(cleanName)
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
        command: ["rm", "-f", "--", targetFile]
        running: false
        onRunningChanged: { if (!running) root.refreshPresetsList() }
    }

    function deletePreset(name) {
        var clean = (name || "").trim()
        if (!PresetSanitizer.isValidPresetName(clean) || PresetSanitizer.isReservedPresetName(clean)) {
            if (root.editorState) root.editorState.notify(I18n.t("lockscreen.editor.presets_ui.msg_cannot_delete", "Cannot delete preset '%1'").replace("%1", clean), "warn")
            return
        }
        deletePresetProc.targetFile = root.presetsDir + "/" + clean + ".json"
        deletePresetProc.running = false
        deletePresetProc.running = true
        if (root.editorState && root.editorState.activePresetName === clean) {
            var rem = root.editorState.availablePresets.filter(function(p) { return p !== clean && !PresetSanitizer.isReservedPresetName(p) })
            if (rem.length > 0) {
                root.applyPresetAsActive(rem[0])
            } else {
                root.editorState.activePresetName = ""
                if (typeof LockscreenConfig !== "undefined") {
                    LockscreenConfig.activePreset = ""
                }
            }
        }
    }

    Timer {
        id: feedbackTimer
        interval: 2200
        onTriggered: { if (root.editorState) root.editorState.saveFeedback = false }
    }

    Component.onDestruction: {
        feedbackTimer.stop()
        seedPresetsProc.running = false
        listPresetsProc.running = false
        checkPresetExistsProc.running = false
        applySymlinkProc.running = false
        deletePresetProc.running = false
    }
}
