// HyprConfig.qml — singleton que parsea ~/.config/hypr/theme.conf y expone
// border_size + colores activos/inactivos como propiedades reactivas.
// (Colores reales vienen de Theme.qml — este solo trae el grosor y la forma.)

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""
    property int borderSize: 3
    property bool activeIsGradient: true
    property real activeGradientAngle: 90

    FileView {
        path: root.homeDir + "/.config/hypr/theme.lua"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: parseConfig(text())
    }

    function parseConfig(content) {
        if (!content) return
        var lines = content.split("\n")
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i].trim()
            if (l.startsWith("--") || l === "") continue
            var m = l.match(/border_size\s*=\s*(\d+)/)
            if (m) {
                root.borderSize = parseInt(m[1])
                continue
            }
            // En Lua: active_border = { colors = {...}, angle = N }
            if (l.indexOf("active_border") !== -1) {
                root.activeIsGradient = l.indexOf("colors") !== -1
                var ang = l.match(/angle\s*=\s*(\d+)/)
                if (ang) root.activeGradientAngle = parseInt(ang[1])
            }
        }
    }
}
