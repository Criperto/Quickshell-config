import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import ".."

// ─────────────────────────────────────────────────────────────────────────────
// PresetManager — Gestión de Presets JSON + config/lockscreen.conf
//
// Separado de EditorState para reducir su tamaño. Requiere inyección
// de la referencia al EditorState padre via la propiedad `editorState`.
// ─────────────────────────────────────────────────────────────────────────────
Item {
    id: root

    // ── Referencia al EditorState padre (inyectada por el instanciador) ───────
    property var editorState: null

    // ── Alias de conveniencia ─────────────────────────────────────────────────
    readonly property string shellRoot: (editorState ? editorState._configDir : (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell"
    readonly property string configDir: (editorState ? editorState._configDir : (Quickshell.env("HOME") + "/.config")) + "/cripertoshell"
    readonly property string presetsDir: editorState ? editorState.presetsDir : ""
    readonly property string fallbackPresetsDir: editorState ? editorState.fallbackPresetsDir : ""
    readonly property string lockscreenConfPath: editorState ? editorState.lockscreenConfPath : ""
    readonly property string seedScriptPath: shellRoot + "/scripts/seed-lockscreen-presets.sh"
    readonly property var builtinNames: ["default", "default_liquidglass"]
    readonly property var reservedNames: ["default", "default_liquidglass", "active"]

    // ── Listar Presets disponibles (solo usuario; defaults internos ocultos) ─
    Process {
        id: listPresetsProc
        property var tempPresets: []
        command: ["bash", "-c",
            'mkdir -p "$1" && if [ -x "$2" ]; then "$2" "$3" "$4" >/dev/null 2>&1 || true; fi && find "$1" -maxdepth 1 -name "*.json" ! -name "active.json" ! -name "default.json" ! -name "default_liquidglass.json" -printf "%f\\n" 2>/dev/null | sed "s/\\.json$//" | sort -u',
            "_", root.presetsDir, root.seedScriptPath, root.shellRoot, root.configDir]
        running: false
        onRunningChanged: {
            if (!running && root.editorState) {
                var list = listPresetsProc.tempPresets.slice()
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
                var p = line.trim()
                if (p !== "" && p !== "active" && root.builtinNames.indexOf(p) === -1 && listPresetsProc.tempPresets.indexOf(p) === -1) {
                    listPresetsProc.tempPresets.push(p)
                }
            }
        }
    }

    function refreshPresetsList() {
        listPresetsProc.tempPresets = []
        listPresetsProc.running = false
        listPresetsProc.running = true
    }

    // ── Serializar estado a JSON ──────────────────────────────────────────────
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
        if (!Array.isArray(list)) return []
        var out = []
        for (var i = 0; i < list.length; i++) {
            var o = list[i]
            if (o && typeof o === "object" && typeof o.id === "string" && o.id !== "") out.push(o)
            else console.warn("[sanitize] objeto inválido descartado en índice", i)
        }
        var byId = {}
        for (var a = 0; a < out.length; a++) byId[out[a].id] = out[a]
        for (var j = 0; j < out.length; j++) {
            var seen = {}
            var cur = out[j]
            seen[cur.id] = true
            var hops = 0
            while (cur.groupId && byId[cur.groupId] && hops++ < 256) {
                if (seen[cur.groupId]) {          // ciclo: cortar el vínculo del objeto original
                    console.warn("[sanitize] ciclo de grupos en", out[j].id, "-> groupId vaciado")
                    out[j].groupId = ""
                    break
                }
                seen[cur.groupId] = true
                cur = byId[cur.groupId]
            }
        }
        return out
    }

    // ── Aplicar objeto JSON al EditorState ────────────────────────────────────
    function applyJsonObject(obj) {
        if (!obj || !root.editorState) return
        var es = root.editorState
        LockStateStore.replaceAll(obj.state, obj.objects)
        if (obj.objects && Array.isArray(obj.objects)) {
            LockAnimSlots.scanPreset(obj.objects)
            LockEnv.scanForMediaProgress(obj.objects)
        }
        if (obj.objects && Array.isArray(obj.objects) && obj.objects.length > 0) {
            var sanitized = sanitizeObjects(obj.objects)
            if (es.objects && es.objects.length === sanitized.length) {
                var identical = true
                for (var si = 0; si < sanitized.length; si++) {
                    if (!es.objects[si] || es.objects[si].id !== sanitized[si].id) {
                        identical = false
                        break
                    }
                }
                if (identical && es.objects.length > 0) {
                    return
                }
            }
            es.objects = sanitized
        } else {
            var single = es.createObjectByType("clock", "clock_1", "Reloj Principal", 1)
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
        if (root.presetsDir && pName) c.push(root.presetsDir + "/" + pName + ".json")
        if (root.fallbackPresetsDir && pName) c.push(root.fallbackPresetsDir + "/" + pName + ".json")
        if (root.fallbackPresetsDir) c.push(root.fallbackPresetsDir + "/default.json")
        return c.filter(function(p, i) { return p !== "" && (i === 0 || p !== c[i - 1]) })
    }

    // ── Cargar Preset desde archivo JSON con FileView (local o fallback) ──────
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
        var pName = name || (root.editorState && root.editorState.activePresetName ? root.editorState.activePresetName : "default")
        if (!pName || pName === "") pName = "default"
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

    // ── Aplicar preset como activo en config/lockscreen.conf ─────────────────
    Process {
        id: applyPresetProc
        property string presetToApply: ""
        command: ["bash", "-c",
            "mkdir -p \"$3\" \"$(dirname \"$2\")\" && (grep -q '^[[:space:]]*activePreset[[:space:]]*=' \"$2\" 2>/dev/null && sed -i \"s|^[[:space:]]*activePreset[[:space:]]*=.*|activePreset = $1|\" \"$2\" || printf 'activePreset = %s\\n' \"$1\" >> \"$2\") && if [ -f \"$3/$1.json\" ]; then ln -sf \"$1.json\" \"$3/active.json\"; elif [ -f \"$4/$1.json\" ]; then ln -sf \"$4/$1.json\" \"$3/active.json\"; fi",
            "_", presetToApply, root.lockscreenConfPath, root.presetsDir, root.fallbackPresetsDir]
        running: false
        onRunningChanged: { if (!running) root.refreshPresetsList() }
    }

    function applyPresetAsActive(name) {
        if (!root.editorState) return
        var es = root.editorState
        var pName = name || es.activePresetName
        if (!pName || pName === "active") {
            es.notify("'" + (pName || "") + "' no es un preset válido para activar", "warn")
            return
        }
        applyPresetProc.presetToApply = pName
        applyPresetProc.running = false
        applyPresetProc.running = true
        es.activePresetName = pName
        if (typeof LockscreenConfig !== "undefined") {
            LockscreenConfig.activePreset = pName
        }
        root.loadPreset(pName)
        es.saveFeedback = true
        es.saveMsg = "¡Preset '" + pName + "' aplicado como activo!"
        feedbackTimer.restart()
    }

    // ── Guardar cambios en el preset actual ───────────────────────────────────
    property string _pendingSavePresetName: ""

    FileView {
        id: presetWriter
        atomicWrites: true
        printErrors: true
        onSaved: root._onPresetWritten(true)
        onSaveFailed: (error) => root._onPresetWritten(false, error)
    }

    Process {
        id: savePostProc
        property string presetName: ""
        property string targetFile: ""
        command: ["bash", "-c", "mkdir -p \"$4\" \"$(dirname \"$2\")\" && (grep -q '^[[:space:]]*activePreset[[:space:]]*=' \"$2\" 2>/dev/null && sed -i \"s|^[[:space:]]*activePreset[[:space:]]*=.*|activePreset = $1|\" \"$2\" || printf 'activePreset = %s\\n' \"$1\" >> \"$2\") && ln -sf \"$1.json\" \"$4/active.json\"", "_", presetName, root.lockscreenConfPath, targetFile, root.presetsDir]
        running: false
        onRunningChanged: { if (!running) root.refreshPresetsList() }
    }

    function _onPresetWritten(success, error) {
        if (!root.editorState) return
        var es = root.editorState
        var pName = root._pendingSavePresetName
        root._lastSelfWriteMs = Date.now()
        if (success) {
            savePostProc.presetName = pName
            savePostProc.targetFile = root.presetsDir + "/" + pName + ".json"
            savePostProc.running = false
            savePostProc.running = true
            es.activePresetName = pName
            if (typeof LockscreenConfig !== "undefined") {
                LockscreenConfig.activePreset = pName
            }
            es.saveFeedback = true
            es.saveMsg = "¡Preset '" + pName + "' guardado!"
            feedbackTimer.restart()
        } else {
            console.warn("[PresetManager] Error guardando preset " + pName + ":", error)
            es.notify("No se pudo guardar", "warn")
        }
    }

    function saveCurrentPreset(name) {
        if (!root.editorState) return
        var es = root.editorState
        var pName = name || es.activePresetName
        if (!pName || root.reservedNames.indexOf(pName) !== -1) {
            es.notify("No se puede guardar con el nombre reservado '" + (pName || "") + "'", "warn")
            return
        }

        // ── Validación de Elementos Duplicados ──
        if (es.hasDuplicateObjects) {
            var errors = es.duplicateValidationErrors || []
            var desc = errors.length > 0 ? errors.join(", ") : "elementos repetidos"
            es.notify("No se puede guardar: elementos duplicados (" + desc + ")", "warn")
            return
        }

        var data = serializeState(pName)
        var jsonStr = JSON.stringify(data, null, 2)
        root._lastSelfWriteMs = Date.now()
        root._pendingSavePresetName = pName
        presetWriter.path = root.presetsDir + "/" + pName + ".json"
        presetWriter.setText(jsonStr)
    }

    // ── Crear nuevo preset usando el preset actual en pantalla (o default.json) de base ──
    Process {
        id: createPresetProc
        property string newPresetName: ""
        command: ["bash", "-c",
            'mkdir -p "$3" "$(dirname "$2")" && SRC="$4/default.json"; [ -f "$3/default.json" ] && SRC="$3/default.json"; cp -n "$SRC" "$3/$1.json" && (grep -q "^[[:space:]]*activePreset[[:space:]]*=" "$2" 2>/dev/null && sed -i "s|^[[:space:]]*activePreset[[:space:]]*=.*|activePreset = $1|" "$2" || printf "activePreset = %s\\n" "$1" >> "$2") && ln -sf "$1.json" "$3/active.json"',
            "_", newPresetName, root.lockscreenConfPath, root.presetsDir, root.fallbackPresetsDir]
        running: false
        onRunningChanged: {
            if (!running && root.editorState) {
                var es = root.editorState
                var p = createPresetProc.newPresetName
                root.refreshPresetsList()
                es.activePresetName = p
                if (typeof LockscreenConfig !== "undefined") {
                    LockscreenConfig.activePreset = p
                }
                root.loadPreset(p)
                es.saveFeedback = true
                es.saveMsg = "¡Preset '" + p + "' creado!"
                feedbackTimer.restart()
            }
        }
    }

    function createNewPresetFromDefault(newName) {
        if (!root.editorState) return
        var es = root.editorState
        var cleanName = (newName || "").trim().replace(/[^\p{L}\p{N}_-]+/gu, "_").replace(/^_+|_+$/g, "")
        if (cleanName === "") {
            es.notify("El nombre del preset no puede estar vacío", "warn")
            return
        }
        if (root.reservedNames.indexOf(cleanName) !== -1) {
            es.notify("El nombre '" + cleanName + "' está reservado", "warn")
            return
        }
        if (es.availablePresets && es.availablePresets.indexOf(cleanName) !== -1) {
            es.notify("Ya existe un preset llamado '" + cleanName + "'", "warn")
            return
        }
        if (es.objects && es.objects.length > 0) {
            saveCurrentPreset(cleanName)
            return
        }
        createPresetProc.newPresetName = cleanName
        createPresetProc.running = false
        createPresetProc.running = true
    }

    // ── Eliminar preset personalizado ─────────────────────────────────────────
    Process {
        id: deletePresetProc
        property string targetFile: ""
        command: ["rm", "-f", targetFile]
        running: false
        onRunningChanged: { if (!running) root.refreshPresetsList() }
    }

    function deletePreset(name) {
        if (!name || root.reservedNames.indexOf(name) !== -1) {
            if (root.editorState) root.editorState.notify("No se puede eliminar el preset reservado '" + (name || "") + "'", "warn")
            return
        }
        deletePresetProc.targetFile = root.presetsDir + "/" + name + ".json"
        deletePresetProc.running = false
        deletePresetProc.running = true
        if (root.editorState && root.editorState.activePresetName === name) {
            var rem = root.editorState.availablePresets.filter(function(p) { return p !== name && root.reservedNames.indexOf(p) === -1 })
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

    // ── Timer de feedback visual ──────────────────────────────────────────────
    Timer {
        id: feedbackTimer
        interval: 2200
        onTriggered: { if (root.editorState) root.editorState.saveFeedback = false }
    }
}
