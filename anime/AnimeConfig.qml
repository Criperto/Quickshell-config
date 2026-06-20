pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string animeWindowMode: "window"
    property bool   disableNotifications: false
    property string sfwDir: "$XDG_PICTURES_DIR/anime/SFW"
    property string nsfwDir: "$XDG_PICTURES_DIR/anime/NSFW"
    property bool   _loaded: false

    readonly property string configPath:
        (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/config/anime.conf"

    FileView {
        path: root.configPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            root.animeWindowMode = "window"
            root.disableNotifications = false
            root.sfwDir = "$XDG_PICTURES_DIR/anime/SFW"
            root.nsfwDir = "$XDG_PICTURES_DIR/anime/NSFW"
            text().split("\n").forEach(line => {
                const m = line.match(/^\s*animeWindowMode\s*=\s*(\S+)/)
                if (m && ["window", "panel-left", "panel-right"].includes(m[1]))
                    root.animeWindowMode = m[1]
                const m2 = line.match(/^\s*disableNotifications\s*=\s*(\S+)/)
                if (m2) root.disableNotifications = m2[1] === "true" || m2[1] === "1" || m2[1] === "yes"
                const m3 = line.match(/^\s*sfwDir\s*=\s*(.*)/)
                if (m3) root.sfwDir = m3[1].trim()
                const m4 = line.match(/^\s*nsfwDir\s*=\s*(.*)/)
                if (m4) root.nsfwDir = m4[1].trim()
            })
            root._loaded = true
        }
        onLoadFailed: root._loaded = true
        onFileChanged: reload()
    }
}

