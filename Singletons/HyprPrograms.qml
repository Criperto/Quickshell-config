pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""

    property string browser: "zen-browser"
    property string mail: 'zen-browser "mail.proton.me/u/0/inbox"'
    property string terminal: "kitty"
    property string fileManager: "pcmanfm-qt"
    property string calculator: "gnome-calculator"
    property string tools: "sone"
    property string taskManager: "kitty --title btm btm"

    FileView {
        path: root.homeDir + "/.config/hypr/programs.lua"
        watchChanges: true
        preload: true
        onFileChanged: reload()
        onLoaded: parseConfig(text())
    }

    function parseConfig(content) {
        if (!content) return
        var lines = content.split("\n")
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i].trim()
            if (l.startsWith("--") || l === "") continue
            var m = l.match(/M\.(\w+)\s*=\s*(["'])(.*)\2/)
            if (m) {
                var key = m[1]
                var val = m[3]
                if (key === "browser") root.browser = val
                else if (key === "mail") root.mail = val
                else if (key === "terminal") root.terminal = val
                else if (key === "fileManager") root.fileManager = val
                else if (key === "calculator") root.calculator = val
                else if (key === "tools") root.tools = val
                else if (key === "taskManager") root.taskManager = val
            }
        }
    }
}
