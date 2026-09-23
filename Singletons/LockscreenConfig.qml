pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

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
}
