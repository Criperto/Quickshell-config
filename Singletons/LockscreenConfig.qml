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
            "default": "custom",
            "label": "Active Preset",
            "comment": "Preset activo del lockscreen guardado en presets/lockscreens/"
        }
    ]

    property string activePreset: "custom"

    ConfigBinder {
        id: binder
        target: root
        configName: "lockscreen"
    }
}
