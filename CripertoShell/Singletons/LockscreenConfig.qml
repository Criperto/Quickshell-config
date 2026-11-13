pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    readonly property var schema: [
        { "header": "Lockscreen Config" },
        {
            "key": "activePreset",
            "type": "string",
            "default": "default",
            "label": "Active Preset",
            "comment": "Preset activo del lockscreen guardado en presets/lockscreens/"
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

    // ── Gestión y Descubrimiento de Presets ────────────────────────────────────
    readonly property string shellRoot: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell"
    readonly property string presetsDir: shellRoot + "/presets/lockscreens"
    readonly property string fallbackPresetsDir: shellRoot + "/modules/lockscreen/presets"
    readonly property var builtinPresets: ["default", "default_liquidglass"]
    property var availablePresets: []

    function isBuiltinPreset(name) {
        return builtinPresets.indexOf(name) !== -1
    }

    Process {
        id: listPresetsProc
        property var tempPresets: []
        command: ["bash", "-c",
            "mkdir -p \"$1\" && " +
            "if [ ! -e \"$1/active.json\" ]; then " +
            "  if [ -f \"$1/$3.json\" ]; then ln -sf \"$3.json\" \"$1/active.json\"; " +
            "  elif [ -f \"$2/$3.json\" ]; then ln -sf \"$2/$3.json\" \"$1/active.json\"; " +
            "  elif [ -f \"$2/default.json\" ]; then ln -sf \"$2/default.json\" \"$1/active.json\"; fi; " +
            "fi && " +
            "find \"$1\" \"$2\" -maxdepth 1 -name \"*.json\" ! -name \"active.json\" ! -name \"default.json\" -printf \"%f\\n\" 2>/dev/null | sed 's/\\.json$//' | sort -u",
            "_", root.presetsDir, root.fallbackPresetsDir, root.activePreset || "default"]
        running: false
        onRunningChanged: {
            if (!running) {
                root.availablePresets = listPresetsProc.tempPresets.slice()
                listPresetsProc.tempPresets = []
            }
        }
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim()
                if (p !== "" && p !== "active" && p !== "default" && listPresetsProc.tempPresets.indexOf(p) === -1) {
                    listPresetsProc.tempPresets.push(p)
                }
            }
        }
    }

    Process {
        id: applyPresetProc
        property string presetToApply: ""
        command: ["bash", "-c",
            "mkdir -p \"$1\" && " +
            "if [ -f \"$1/$2.json\" ]; then ln -sf \"$2.json\" \"$1/active.json\"; " +
            "elif [ -f \"$3/$2.json\" ]; then ln -sf \"$3/$2.json\" \"$1/active.json\"; fi",
            "_", root.presetsDir, presetToApply, root.fallbackPresetsDir]
        running: false
        onRunningChanged: {
            if (!running) root.refreshPresets()
        }
    }

    Process {
        id: deletePresetProc
        property string targetFile: ""
        command: ["rm", "-f", targetFile]
        running: false
        onRunningChanged: {
            if (!running) root.refreshPresets()
        }
    }

    function refreshPresets() {
        listPresetsProc.tempPresets = []
        listPresetsProc.running = false
        listPresetsProc.running = true
    }

    function applyPreset(name) {
        if (!name || name === "") return
        applyPresetProc.presetToApply = name
        applyPresetProc.running = false
        applyPresetProc.running = true
        if (root.activePreset !== name) {
            root.activePreset = name
        }
    }

    function deletePreset(name) {
        if (!name || root.isBuiltinPreset(name)) return
        deletePresetProc.targetFile = root.presetsDir + "/" + name + ".json"
        deletePresetProc.running = false
        deletePresetProc.running = true
        if (root.activePreset === name) {
            root.applyPreset("default")
        }
    }

    Component.onCompleted: {
        refreshPresets()
    }

    Component.onDestruction: {
        listPresetsProc.running = false
        applyPresetProc.running = false
        deletePresetProc.running = false
    }
}
