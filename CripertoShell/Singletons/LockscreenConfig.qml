pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import "../modules/lockscreen/PresetSanitizer.js" as PresetSanitizer

Singleton {
    id: root

    readonly property var schema: [
        { "header": "Lockscreen Config" },
        {
            "key": "activePreset",
            "type": "string",
            "default": "default",
            "label": "Active Preset",
            "comment": "Preset activo del lockscreen guardado en ~/.config/cripertoshell/presets/lockscreens/"
        },
        {
            "key": "requirePowerAuth",
            "type": "bool",
            "default": true,
            "label": "Require Auth for Power Actions",
            "comment": "Solicitar contraseña antes de apagar, reiniciar, suspender o cerrar sesión"
        },
        {
            "key": "blurWallpaper",
            "type": "bool",
            "default": false,
            "label": "Blur Wallpaper",
            "comment": "Difuminar el fondo de pantalla en el lockscreen en todos los modos (desactiva el recorte de máscara)"
        },
        {
            "key": "lockscreenVideoMode",
            "type": "enum",
            "values": ["live", "poster"],
            "default": "live",
            "labels": ["Video en vivo", "Poster estático"],
            "label": "Lockscreen Video Mode",
            "comment": "Reproducir videos en vivo en el lockscreen o mostrar el frame de portada congelado (máscara rembg siempre desactivada en videos)"
        },
        {
            "key": "lockscreenVideoGlass",
            "type": "enum",
            "values": ["live", "poster"],
            "default": "live",
            "labels": ["En vivo (más GPU)", "Poster estático"],
            "label": "Liquid Glass on Video",
            "comment": "Textura que refracta Liquid Glass cuando el lockscreen reproduce video en vivo"
        },
        {
            "key": "enableFingerprint",
            "type": "bool",
            "default": true,
            "label": "Fingerprint Unlock",
            "comment": "Habilitar desbloqueo por huella dactilar (fprintd) cuando exista un lector con huellas registradas"
        },
        {
            "key": "allowNotifDismissOnLock",
            "type": "bool",
            "default": false,
            "label": "Allow Notification Dismiss on Lockscreen",
            "comment": "Permitir deslizar o presionar X para descartar notificaciones mientras la pantalla está bloqueada"
        },
        {
            "key": "notifPrivacyMode",
            "type": "string",
            "default": "hide_body",
            "label": "Lockscreen Notification Privacy",
            "comment": "Nivel de privacidad de notificaciones bloqueado: full | hide_body | count_only"
        },
        { "header": "Idle & Screen Power" },
        {
            "key": "lockIdleDpmsEnabled",
            "type": "bool",
            "default": false,
            "label": "Lockscreen Idle Dim & DPMS",
            "comment": "Atenuar y apagar la pantalla por inactividad mientras la sesión está bloqueada"
        },
        {
            "key": "lockIdleDimSeconds",
            "type": "int",
            "default": 20,
            "label": "Idle Dim Delay (s)",
            "comment": "Segundos de inactividad antes de atenuar la pantalla bloqueada (0 = desactivado)"
        },
        {
            "key": "lockIdleDpmsSeconds",
            "type": "int",
            "default": 45,
            "label": "Idle DPMS Off Delay (s)",
            "comment": "Segundos de inactividad antes de apagar los monitores (DPMS) con pantalla bloqueada"
        },
        { "header": "Editor Guides & Snapping" },
        {
            "key": "guidelinesVisible",
            "type": "bool",
            "default": false,
            "label": "Show Guidelines",
            "comment": "Mostrar guías de encuadre en el editor"
        },
        {
            "key": "showThirds",
            "type": "bool",
            "default": true,
            "label": "Rule of Thirds",
            "comment": "Regla de los tercios (3x3)"
        },
        {
            "key": "showCenter",
            "type": "bool",
            "default": true,
            "label": "Center Crosshair",
            "comment": "Eje central y mirilla (+)"
        },
        {
            "key": "showSafeZone",
            "type": "bool",
            "default": true,
            "label": "Safe Area",
            "comment": "Zona segura (Safe Area 5%)"
        },
        {
            "key": "snapEnabled",
            "type": "bool",
            "default": true,
            "label": "Magnetic Snapping",
            "comment": "Snapping magnético activo"
        },
        {
            "key": "snapThreshold",
            "type": "int",
            "default": 10,
            "label": "Snap Threshold",
            "comment": "Umbral de atracción magnética en píxeles"
        }
    ]

    property string activePreset: "default"
    property bool requirePowerAuth: true
    property bool blurWallpaper: false
    property string lockscreenVideoMode: "live"
    property string lockscreenVideoGlass: "live"
    property bool enableFingerprint: true
    property bool allowNotifDismissOnLock: false
    property string notifPrivacyMode: "hide_body"
    property bool lockIdleDpmsEnabled: false
    property int lockIdleDimSeconds: 20
    property int lockIdleDpmsSeconds: 45
    property bool guidelinesVisible: false
    property bool showThirds: true
    property bool showCenter: true
    property bool showSafeZone: true
    property bool snapEnabled: true
    property int snapThreshold: 10

    ConfigBinder {
        id: binder
        target: root
        configName: "lockscreen"
    }

    function flush() {
        binder.flushSave()
    }

    // Gestión y Descubrimiento de Presets
    readonly property string shellRoot: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell"
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell"
    readonly property string presetsDir: configDir + "/presets/lockscreens"
    readonly property string fallbackPresetsDir: shellRoot + "/modules/lockscreen/presets"
    readonly property string seedScriptPath: shellRoot + "/scripts/settings/seed-lockscreen-presets.sh"
    readonly property var builtinPresets: ["default", "default_liquidglass", "default_classic"]
    property var availablePresets: []
    signal presetApplied(string name)

    function isBuiltinPreset(name) {
        return builtinPresets.indexOf(name) !== -1
    }

    function getBuiltinDisplayName(name) {
        if (name === "default") return I18n.t("lockscreen.editor.presets_ui.builtin_default_name", "Modern (Default)")
        if (name === "default_liquidglass") return I18n.t("lockscreen.editor.presets_ui.builtin_liquidglass_name", "Liquid Glass")
        if (name === "default_classic") return I18n.t("lockscreen.editor.presets_ui.builtin_classic_name", "Classic")
        return name || ""
    }

    function getPresetDisplayName(name) {
        return isBuiltinPreset(name) ? getBuiltinDisplayName(name) : (name || I18n.t("config.lockscreen.default_preset_name", "por_defecto"))
    }

    property bool _seedRanOnce: false
    property bool _destroyed: false

    Process {
        id: seedPresetsProc
        command: ["bash", root.seedScriptPath, root.shellRoot, root.configDir]
        running: false
        onExited: {
            if (root._destroyed) return
            root._seedRanOnce = true
            listPresetsProc.tempPresets = []
            listPresetsProc.running = false
            listPresetsProc.running = true
        }
    }

    Process {
        id: listPresetsProc
        property var tempPresets: []
        command: ["sh", "-c", "mkdir -p \"$1\" && exec find \"$1\" -maxdepth 1 -name '*.json' ! -name 'active.json' ! -name 'default.json' ! -name 'default_liquidglass.json' ! -name 'default_classic.json' -printf '%f\\n'", "sh", root.presetsDir]
        running: false
        onExited: {
            if (root._destroyed) return
            var list = listPresetsProc.tempPresets.slice().sort()
            root.availablePresets = list
            listPresetsProc.tempPresets = []
            if (list.length > 0 && (!root.activePreset || (!root.isBuiltinPreset(root.activePreset) && list.indexOf(root.activePreset) === -1))) {
                root.applyPreset(list[0])
            }
        }
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim().replace(/\.json$/, "")
                if (PresetSanitizer.isValidPresetName(p) && p !== "active" && !root.isBuiltinPreset(p) && listPresetsProc.tempPresets.indexOf(p) === -1) {
                    listPresetsProc.tempPresets.push(p)
                }
            }
        }
    }

    Process {
        id: checkPresetExistsProc
        property string presetToCheck: ""
        command: ["test", "-f", root.presetsDir + "/" + presetToCheck + ".json"]
        running: false
        onExited: code => {
            if (root._destroyed) return
            var pName = checkPresetExistsProc.presetToCheck
            if (!PresetSanitizer.isValidPresetName(pName)) return
            var target = (!root.isBuiltinPreset(pName) && code === 0) ? (pName + ".json") : (root.fallbackPresetsDir + "/" + pName + ".json")
            applyPresetProc.command = ["sh", "-c", "mkdir -p \"$1\" && exec ln -sf -- \"$2\" \"$1/active.json\"", "sh", root.presetsDir, target]
            applyPresetProc.running = false
            applyPresetProc.running = true
        }
    }

    Process {
        id: applyPresetProc
        command: ["sh", "-c", "mkdir -p \"$1\" && exec ln -sf -- \"$2\" \"$1/active.json\"", "sh", root.presetsDir, "default.json"]
        running: false
        onExited: {
            if (root._destroyed) return
            root.refreshPresets()
        }
    }

    Process {
        id: deletePresetProc
        property string targetFile: ""
        command: ["rm", "-f", "--", targetFile]
        running: false
        onExited: {
            if (root._destroyed) return
            root.refreshPresets()
        }
    }

    Process {
        id: mkdirCloneDirProc
        property string templatePath: ""
        command: ["mkdir", "-p", root.presetsDir]
        running: false
        onExited: {
            if (root._destroyed || mkdirCloneDirProc.templatePath === "") return
            builtinCloneReader.path = mkdirCloneDirProc.templatePath
            builtinCloneReader.reload()
        }
    }

    function refreshPresets() {
        if (!root._seedRanOnce) {
            seedPresetsProc.running = false
            seedPresetsProc.running = true
            return
        }
        listPresetsProc.tempPresets = []
        listPresetsProc.running = false
        listPresetsProc.running = true
    }

    function applyPreset(name) {
        if (!PresetSanitizer.isValidPresetName(name) || name === "active") {
            console.warn("[LockscreenConfig] Nombre de preset rechazado en applyPreset:", name)
            return
        }
        checkPresetExistsProc.presetToCheck = name
        checkPresetExistsProc.running = false
        checkPresetExistsProc.running = true
        if (root.activePreset !== name) {
            root.activePreset = name
            root.flush()
        }
        root.presetApplied(name)
    }

    function deletePreset(name) {
        if (!PresetSanitizer.isValidPresetName(name) || PresetSanitizer.isReservedPresetName(name) || root.isBuiltinPreset(name)) {
            console.warn("[LockscreenConfig] Operación deletePreset rechazada para:", name)
            return
        }
        var rem = root.availablePresets.filter(function(p) { return p !== name && !root.isBuiltinPreset(p) })
        deletePresetProc.targetFile = root.presetsDir + "/" + name + ".json"
        deletePresetProc.running = false
        deletePresetProc.running = true
        if (root.activePreset === name) {
            if (rem.length > 0) {
                root.applyPreset(rem[0])
            } else {
                root.activePreset = ""
            }
        }
    }

    property string _pendingCloneTarget: ""
    property bool _pendingCloneApply: true

    FileView {
        id: builtinCloneReader
        path: ""
        preload: false
        printErrors: false
        onLoaded: {
            var targetName = root._pendingCloneTarget
            root._pendingCloneTarget = ""
            if (!PresetSanitizer.isValidPresetName(targetName) || PresetSanitizer.isReservedPresetName(targetName)) return
            var txt = text()
            if (!txt || txt.trim() === "") return
            try {
                var parsed = JSON.parse(txt)
                parsed.name = targetName
                builtinCloneWriter.path = root.presetsDir + "/" + targetName + ".json"
                builtinCloneWriter.setText(JSON.stringify(parsed, null, 2))
            } catch (e) {
                console.warn("[LockscreenConfig] Error clonando preset builtin:", e)
            }
        }
    }

    FileView {
        id: builtinCloneWriter
        atomicWrites: true
        printErrors: true
        onSaved: {
            var savedName = ""
            var p = String(path || "")
            var slash = p.lastIndexOf("/")
            if (slash !== -1) savedName = p.slice(slash + 1).replace(/\.json$/, "")
            if (root._pendingCloneApply && savedName !== "") {
                root.applyPreset(savedName)
            } else {
                root.refreshPresets()
            }
        }
    }

    function suggestCloneName(templateName, existingList) {
        var lang = (typeof I18n !== "undefined" && I18n.currentLanguage) ? String(I18n.currentLanguage).toLowerCase() : "en"
        var classicSlug = lang.startsWith("es") ? "clasico" : (lang === "pt" ? "classico" : (lang === "fr" ? "classique" : (lang === "de" ? "klassisch" : "classic")))
        var base = templateName === "default_classic"
            ? classicSlug
            : (templateName === "default_liquidglass"
                ? "liquidglass"
                : I18n.t("config.lockscreen.default_preset_name", "por_defecto"))
        base = PresetSanitizer.sanitizePresetName(base) || "custom_preset"
        var list = existingList || root.availablePresets || []
        if (list.indexOf(base) === -1 && !PresetSanitizer.isReservedPresetName(base)) return base
        var idx = 2
        while (idx < 100) {
            var cand = base + "_" + idx
            if (list.indexOf(cand) === -1 && !PresetSanitizer.isReservedPresetName(cand)) return cand
            idx++
        }
        return base + "_" + Date.now()
    }

    function cloneBuiltinPreset(templateName, applyAfterClone) {
        if (!root.isBuiltinPreset(templateName)) return ""
        var targetName = suggestCloneName(templateName, root.availablePresets)
        root._pendingCloneTarget = targetName
        root._pendingCloneApply = (applyAfterClone !== false)
        mkdirCloneDirProc.templatePath = root.fallbackPresetsDir + "/" + templateName + ".json"
        mkdirCloneDirProc.running = false
        mkdirCloneDirProc.running = true
        return targetName
    }

    Component.onCompleted: {
        refreshPresets()
    }

    Component.onDestruction: {
        _destroyed = true
        seedPresetsProc.running = false
        listPresetsProc.running = false
        checkPresetExistsProc.running = false
        applyPresetProc.running = false
        deletePresetProc.running = false
        mkdirCloneDirProc.running = false
    }
}
