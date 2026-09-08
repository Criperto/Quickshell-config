import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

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
    readonly property string presetsDir: editorState ? editorState.presetsDir : ""
    readonly property string lockscreenConfPath: editorState ? editorState.lockscreenConfPath : ""

    // ── Listar Presets disponibles ────────────────────────────────────────────
    Process {
        id: listPresetsProc
        property var tempPresets: []
        command: ["bash", "-c", "mkdir -p \"" + root.presetsDir + "\" && find \"" + root.presetsDir + "\" -name \"*.json\" -printf \"%f\\n\" | sed 's/\\.json$//' | grep -v '^default$' | sort"]
        running: false
        onRunningChanged: {
            if (!running && root.editorState) {
                var list = listPresetsProc.tempPresets.slice()
                if (list.indexOf("custom") === -1) list.unshift("custom")
                root.editorState.availablePresets = list
                listPresetsProc.tempPresets = []
            }
        }
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim()
                if (p !== "" && p !== "default") listPresetsProc.tempPresets.push(p)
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
        return {
            name: presetName || es.activePresetName,
            objects: es.objects.length > 0 ? es.objects : [es.createObjectByType("clock")]
        }
    }

    // ── Aplicar objeto JSON al EditorState ────────────────────────────────────
    function applyJsonObject(obj) {
        if (!obj || !root.editorState) return
        var es = root.editorState
        if (obj.objects && Array.isArray(obj.objects) && obj.objects.length > 0) {
            es.objects = obj.objects
        } else {
            var single = es.createObjectByType("clock", "clock_1", "Reloj Principal", 1)
            var fields = ["posX_ratio","posY_ratio","baseWidth","baseHeight","scaleX","scaleY",
                          "uniformScale","rotation","elementOpacity","fontChoice","useSystemFont",
                          "customFontFamily","baseFontSize","timeFormat","letterSpacing",
                          "textColorChoice","isCustomColor","customHex","customHue","customSat",
                          "customVal","strokeEnabled","strokeWidth","strokeColorChoice",
                          "shadowEnabled","shadowOffsetX","shadowOffsetY","shadowBlur",
                          "shadowColorChoice","customShadowHex","customShadowAlpha",
                          "blurEnabled","blurAmount","blurMax","glassTintOpacity"]
            for (var i = 0; i < fields.length; i++) {
                var f = fields[i]
                if (obj[f] !== undefined) single[f] = obj[f]
            }
            es.objects = [single]
        }
        if (es.objects.length > 0) es.selectedObjectId = es.objects[0].id
        es.syncFromSelectedObject()
    }

    // ── Cargar Preset desde archivo JSON ──────────────────────────────────────
    Process {
        id: readPresetProc
        property string presetToLoad: ""
        command: ["bash", "-c", "cat \"" + root.presetsDir + "/$1.json\"", "_", presetToLoad]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (text && text.trim() !== "") {
                    try {
                        var parsed = JSON.parse(text)
                        root.applyJsonObject(parsed)
                        if (root.editorState) root.editorState.activePresetName = readPresetProc.presetToLoad
                    } catch (e) {
                        console.warn("[PresetManager] Error parseando preset " + readPresetProc.presetToLoad + ":", e)
                    }
                }
            }
        }
    }

    function loadPreset(name) {
        var pName = name || "custom"
        readPresetProc.presetToLoad = pName
        readPresetProc.running = false
        readPresetProc.running = true
    }

    // ── Aplicar preset como activo en config/lockscreen.conf ─────────────────
    Process {
        id: applyPresetProc
        property string presetToApply: ""
        command: ["bash", "-c", "sed -i 's/^activePreset =.*/activePreset = '\"$1\"'/' \"$2\"", "_", presetToApply, root.lockscreenConfPath]
        running: false
        onRunningChanged: { if (!running) root.refreshPresetsList() }
    }

    function applyPresetAsActive(name) {
        if (!root.editorState) return
        var es = root.editorState
        var pName = name || es.activePresetName || "custom"
        applyPresetProc.presetToApply = pName
        applyPresetProc.running = false
        applyPresetProc.running = true
        es.activePresetName = pName
        LockscreenConfig.activePreset = pName
        root.loadPreset(pName)
        es.saveFeedback = true
        es.saveMsg = "¡Preset '" + pName + "' aplicado como activo!"
        feedbackTimer.restart()
    }

    // ── Guardar cambios en el preset actual ───────────────────────────────────
    Process {
        id: savePresetProc
        property string pendingJson: ""
        property string targetFile: ""
        property string presetName: ""
        command: ["bash", "-c", "printf '%s' \"$1\" > \"$2\" && sed -i 's/^activePreset =.*/activePreset = '\"$3\"'/' \"$4\"", "_", pendingJson, targetFile, presetName, root.lockscreenConfPath]
        running: false
        onRunningChanged: { if (!running) root.refreshPresetsList() }
    }

    function saveCurrentPreset(name) {
        if (!root.editorState) return
        var es = root.editorState
        var pName = name || es.activePresetName || "custom"
        if (pName === "default") pName = "custom"
        var data = serializeState(pName)
        var jsonStr = JSON.stringify(data, null, 2)
        savePresetProc.targetFile = root.presetsDir + "/" + pName + ".json"
        savePresetProc.pendingJson = jsonStr
        savePresetProc.presetName = pName
        savePresetProc.running = false
        savePresetProc.running = true
        es.activePresetName = pName
        LockscreenConfig.activePreset = pName
        es.saveFeedback = true
        es.saveMsg = "¡Preset '" + pName + "' guardado!"
        feedbackTimer.restart()
    }

    // ── Crear nuevo preset desde default.json ─────────────────────────────────
    Process {
        id: createPresetProc
        property string newPresetName: ""
        command: ["bash", "-c", "cp \"" + root.presetsDir + "/default.json\" \"" + root.presetsDir + "/$1.json\" && sed -i 's/^activePreset =.*/activePreset = '\"$1\"'/' \"$2\"", "_", newPresetName, root.lockscreenConfPath]
        running: false
        onRunningChanged: {
            if (!running && root.editorState) {
                var es = root.editorState
                root.refreshPresetsList()
                es.activePresetName = createPresetProc.newPresetName
                LockscreenConfig.activePreset = createPresetProc.newPresetName
                root.loadPreset(createPresetProc.newPresetName)
                es.saveFeedback = true
                es.saveMsg = "¡Preset '" + createPresetProc.newPresetName + "' creado!"
                feedbackTimer.restart()
            }
        }
    }

    function createNewPresetFromDefault(newName) {
        var cleanName = newName.trim().replace(/[^a-zA-Z0-9_-]/g, "_")
        if (cleanName === "" || cleanName === "default") return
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
        if (!name || name === "default" || name === "custom") return
        deletePresetProc.targetFile = root.presetsDir + "/" + name + ".json"
        deletePresetProc.running = false
        deletePresetProc.running = true
        if (root.editorState && root.editorState.activePresetName === name) {
            root.loadPreset("custom")
        }
    }

    // ── Timer de feedback visual ──────────────────────────────────────────────
    Timer {
        id: feedbackTimer
        interval: 2200
        onTriggered: { if (root.editorState) root.editorState.saveFeedback = false }
    }
}
