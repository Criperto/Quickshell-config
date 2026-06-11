// IconResolver.qml — resuelve nombre/class de app → URL de ícono.
// Estrategia:
//   1. Cadena de candidatos GTK theme → hicolor → pixmaps.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""
    property string gtkIconTheme: "hicolor"

    readonly property string shellRoot: Quickshell.shellDir.toString().replace("file://", "")
    readonly property string findIconsScript: shellRoot + "/scripts/find-existing-icons.py"

    property var existingIcons: ({})
    property var existingNames: ({})
    property bool ready: false

    signal resolvedChanged()

    function hasIcon(name) {
        if (!ready) return true // fallback to safe true during loading
        if (!name) return false
        var nameLower = name.toLowerCase().trim()
        nameLower = nameLower.replace(/\.(svg|png|jpg|jpeg|xpm|ico)$/i, "")
        return !!existingNames[nameLower]
    }

    function startSearch(isInitial) {
        if (isInitial === true) {
            ready = false
        }
        findIconsProc.command = ["python3", findIconsScript, root.gtkIconTheme]
        findIconsProc.running = false
        findIconsProc.running = true
    }

    Process {
        id: findIconsProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var parsed = JSON.parse(text)
                    root.existingIcons = parsed.urls || {}
                    root.existingNames = parsed.names || {}
                } catch(e) {
                    root.existingIcons = {}
                    root.existingNames = {}
                }
                root.ready = true
                root.resolvedChanged()
            }
        }
    }

    Process {
        command: ["/bin/sh", "-c",
            "cat \"$HOME/.cache/qs-icon-theme.txt\" 2>/dev/null || gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d \"'\" || grep '^gtk-icon-theme-name' \"$HOME/.config/gtk-3.0/settings.ini\" 2>/dev/null | cut -d= -f2 || echo hicolor"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                var v = text.trim()
                if (v) {
                    root.gtkIconTheme = v
                }
                root.startSearch(true)
            }
        }
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            if (root.ready) {
                searchDebounceTimer.restart()
            }
        }
    }

    Timer {
        id: searchDebounceTimer
        interval: 1000
        running: false
        repeat: false
        onTriggered: {
            root.startSearch(false)
        }
    }

    // Devuelve lista de URLs candidatas para `name`.
    // Cadena GTK theme.
    function candidates(name) {
        if (!name) return []
        var srcs = []

        // Strip extensiones de imagen reales (preserva reverse-domain como
        // "org.gnome.Nautilus" — el último punto NO es separador de extensión).
        var b = name.replace(/\.(svg|png|jpg|jpeg|xpm|ico)$/i, "")
        var bl = b.toLowerCase()

        var variants = [b, bl]
        var lastDot = bl.lastIndexOf(".")
        if (lastDot !== -1 && lastDot < bl.length - 1) {
            variants.push(bl.substring(lastDot + 1))
        }

        var bases = []
        if (root.homeDir) {
            bases.push("file://" + root.homeDir + "/.local/share/icons/")
            bases.push("file://" + root.homeDir + "/.icons/")
            bases.push("file://" + root.homeDir + "/.local/share/flatpak/exports/share/icons/")
        }
        bases.push("file:///var/lib/flatpak/exports/share/icons/")
        bases.push("file:///usr/local/share/icons/")
        bases.push("file:///usr/share/icons/")

        var theme = root.gtkIconTheme || "hicolor"
        var themes = (theme !== "hicolor") ? [theme, "hicolor"] : ["hicolor"]
        var sizes = ["scalable","256x256","128x128","96x96",
                     "64x64","48x48","32x32","22x22","16x16"]

        for (var ti = 0; ti < themes.length; ti++) {
            for (var di = 0; di < bases.length; di++) {
                for (var si = 0; si < sizes.length; si++) {
                    var prefix = bases[di] + themes[ti] + "/" + sizes[si] + "/apps/"
                    for (var vi = 0; vi < variants.length; vi++) {
                        srcs.push(prefix + variants[vi] + ".svg")
                        srcs.push(prefix + variants[vi] + ".png")
                    }
                }
            }
        }

        for (var vi2 = 0; vi2 < variants.length; vi2++) {
            srcs.push("file:///usr/share/pixmaps/" + variants[vi2] + ".svg")
            srcs.push("file:///usr/share/pixmaps/" + variants[vi2] + ".png")
        }

        if (!root.ready) {
            return srcs
        }

        var filtered = []
        for (var i = 0; i < srcs.length; i++) {
            var url = srcs[i]
            if (url.startsWith("file://")) {
                if (root.existingIcons[url]) {
                    filtered.push(url)
                }
            } else {
                filtered.push(url)
            }
        }
        return filtered
    }
}
