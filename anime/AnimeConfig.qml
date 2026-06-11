pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string animeWindowMode: "window"
    property bool   _loaded: false

    readonly property string configPath:
        Quickshell.env("HOME") + "/.config/quickshell/config/anime.conf"

    FileView {
        path: root.configPath
        preload: true
        watchChanges: false
        printErrors: false

        onLoaded: {
            text().split("\n").forEach(line => {
                const m = line.match(/^\s*animeWindowMode\s*=\s*(\S+)/)
                if (m && ["window", "panel-left", "panel-right"].includes(m[1]))
                    root.animeWindowMode = m[1]
            })
            root._loaded = true
        }
        onLoadFailed: root._loaded = true
    }
}
