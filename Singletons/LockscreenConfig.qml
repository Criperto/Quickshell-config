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
            "default": "",
            "label": "Active Preset",
            "comment": "Preset activo del lockscreen guardado en presets/lockscreens/"
        },
        {
            "key": "requirePowerAuth",
            "type": "bool",
            "default": true,
            "label": "Require Auth for Power Actions",
            "comment": "Solicitar contraseña antes de apagar, reiniciar, suspender o cerrar sesión"
        }
    ]

    property string activePreset: ""
    property bool requirePowerAuth: true

    ConfigBinder {
        id: binder
        target: root
        configName: "lockscreen"
    }
}
