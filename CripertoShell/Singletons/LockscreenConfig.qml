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
    readonly property var builtinPresets: ["default", "default_liquidglass"]
    property var availablePresets: []

    function isBuiltinPreset(name) {
        return builtinPresets.indexOf(name) !== -1
    }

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

    Process {
        id: listPresetsProc
        property var tempPresets: []
        command: ["find", root.presetsDir, "-maxdepth", "1", "-name", "*.json", "!", "-name", "active.json", "!", "-name", "default.json", "!", "-name", "default_liquidglass.json", "-printf", "%f\n"]
        running: false
        onRunningChanged: {
            if (!running) {
                var list = listPresetsProc.tempPresets.slice().sort()
                root.availablePresets = list
                listPresetsProc.tempPresets = []
                if (list.length > 0 && (!root.activePreset || root.isBuiltinPreset(root.activePreset) || list.indexOf(root.activePreset) === -1)) {
                    root.applyPreset(list[0])
                }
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

    property string _pendingApplyPreset: ""

    Process {
        id: checkPresetExistsProc
        property string presetToCheck: ""
        command: ["test", "-f", root.presetsDir + "/" + presetToCheck + ".json"]
        running: false
        onExited: code => {
            var pName = checkPresetExistsProc.presetToCheck
            if (!PresetSanitizer.isValidPresetName(pName)) return
            var target = (code === 0) ? (pName + ".json") : (root.fallbackPresetsDir + "/" + pName + ".json")
            applyPresetProc.command = ["ln", "-sf", "--", target, root.presetsDir + "/active.json"]
            applyPresetProc.running = false
            applyPresetProc.running = true
        }
    }

    Process {
        id: applyPresetProc
        command: ["ln", "-sf", "--", "default.json", root.presetsDir + "/active.json"]
        running: false
        onRunningChanged: {
            if (!running) root.refreshPresets()
        }
    }

    Process {
        id: deletePresetProc
        property string targetFile: ""
        command: ["rm", "-f", "--", targetFile]
        running: false
        onRunningChanged: {
            if (!running) root.refreshPresets()
        }
    }

    function refreshPresets() {
        Quickshell.execDetached(["mkdir", "-p", root.presetsDir])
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
        Quickshell.execDetached(["mkdir", "-p", root.presetsDir])
        checkPresetExistsProc.presetToCheck = name
        checkPresetExistsProc.running = false
        checkPresetExistsProc.running = true
        if (root.activePreset !== name) {
            root.activePreset = name
            root.flush()
        }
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

    Component.onCompleted: {
        refreshPresets()
    }

    Component.onDestruction: {
        seedPresetsProc.running = false
        listPresetsProc.running = false
        checkPresetExistsProc.running = false
        applyPresetProc.running = false
        deletePresetProc.running = false
    }
}
