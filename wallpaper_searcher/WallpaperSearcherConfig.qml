pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string searcherWindowMode: "window"
    property bool   disableNotifications: false
    property string sfwDir: "$XDG_PICTURES_DIR/Wallpapers/SFW"
    property string nsfwDir: "$XDG_PICTURES_DIR/Wallpapers/NSFW"
    property int    cacheMaxMb: 50
    property bool   _loaded: false

    readonly property string configPath:
        (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/config/wallpaper_searcher.conf"

    FileView {
        path: root.configPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            root.searcherWindowMode = "window"
            root.disableNotifications = false
            root.sfwDir = "$XDG_PICTURES_DIR/Wallpapers/SFW"
            root.nsfwDir = "$XDG_PICTURES_DIR/Wallpapers/NSFW"
            root.cacheMaxMb = 50
            text().split("\n").forEach(line => {
                const m = line.match(/^\s*(?:searcherWindowMode|windowMode|animeWindowMode)\s*=\s*(\S+)/)
                if (m && ["window", "panel-left", "panel-right"].includes(m[1]))
                    root.searcherWindowMode = m[1]
                const m2 = line.match(/^\s*disableNotifications\s*=\s*(\S+)/)
                if (m2) root.disableNotifications = m2[1] === "true" || m2[1] === "1" || m2[1] === "yes"
                const m3 = line.match(/^\s*sfwDir\s*=\s*(.*)/)
                if (m3) root.sfwDir = m3[1].trim()
                const m4 = line.match(/^\s*nsfwDir\s*=\s*(.*)/)
                if (m4) root.nsfwDir = m4[1].trim()
                const m5 = line.match(/^\s*cacheMaxMb\s*=\s*(\d+)/)
                if (m5) {
                    const v = parseInt(m5[1], 10)
                    if (!isNaN(v) && v > 0) root.cacheMaxMb = v
                }
            })
            root._loaded = true
        }
        onLoadFailed: root._loaded = true
        onFileChanged: reload()
    }
}

