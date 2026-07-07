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
        path: root.homeDir + "/.config/hypr/keybinduser.lua"
        watchChanges: true
        preload: true
        onFileChanged: reload()
        onLoaded: parseConfig(text())
    }

    function parseConfig(content) {
        if (!content) return
        var lines = content.split("\n")
        var lastName = ""
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i].trim()
            if (l === "") continue
            if (l.startsWith("--Name:")) {
                var mName = l.match(/--Name:\s*"([^"]*)"/)
                if (mName) lastName = mName[1]
                continue
            }
            if (lastName !== "" && l.indexOf("hl.bind") !== -1) {
                var mCmd = l.match(/hl\.dsp\.exec_cmd\(\s*(?:(["'])(.*)\1|\[\[([\s\S]*?)\]\])\s*\)/)
                if (mCmd) {
                    var val = mCmd[2] || mCmd[3]
                    if (lastName === "config.shortcuts.browser") root.browser = val
                    else if (lastName === "config.shortcuts.mail") root.mail = val
                    else if (lastName === "config.shortcuts.terminal") root.terminal = val
                    else if (lastName === "config.shortcuts.filemanager") root.fileManager = val
                    else if (lastName === "config.shortcuts.calculator") root.calculator = val
                    else if (lastName === "config.shortcuts.tools") root.tools = val
                    else if (lastName === "config.shortcuts.taskmanager") root.taskManager = val
                }
                lastName = ""
            }
        }
    }
}
