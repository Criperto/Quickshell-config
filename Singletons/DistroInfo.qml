// DistroInfo.qml — parsea /etc/os-release para la vista "Acerca de → Distribución".
//
// Campos relevantes: NAME, ID, HOME_URL, DOCUMENTATION_URL, SUPPORT_URL,
// BUG_REPORT_URL, PRIVACY_POLICY_URL, LOGO. Botones con URL vacía se ocultan.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string name: ""
    property string id: ""
    property string homeUrl: ""
    property string docsUrl: ""
    property string supportUrl: ""
    property string bugUrl: ""
    property string privacyUrl: ""
    property string logoName: ""
    property string logoPath: ""

    // Resuelve logo probando (directorios estándar) × (extensiones).
    // Usa Process + shell `[ -f ]` por candidate. Primer hit imprime el path.
    function _resolveLogo() {
        if (logoName === "") return
        var dirs = [
            "/usr/share/icons/",
            "/usr/share/pixmaps/",
            "/usr/share/icons/hicolor/scalable/apps/",
            "/usr/share/icons/hicolor/512x512/apps/",
            "/usr/share/icons/hicolor/256x256/apps/",
            "/usr/share/icons/hicolor/128x128/apps/",
        ]
        var exts = [".svg", ".png", ".webp", ".jpg", ".jpeg", ".xpm", ".ico"]
        var paths = []
        for (var d = 0; d < dirs.length; d++)
            for (var e = 0; e < exts.length; e++)
                paths.push(dirs[d] + logoName + exts[e])

        // Shell: itera paths, primer existente imprime + break
        var script = ""
        for (var i = 0; i < paths.length; i++)
            script += '[ -f "' + paths[i] + '" ] && echo "' + paths[i] + '" && exit 0\n'
        script += 'exit 1'

        logoProbe.command = ["sh", "-c", script]
        logoProbe.running = true
    }

    Process {
        id: logoProbe
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var p = text.trim()
                root.logoPath = p !== "" ? "file://" + p : ""
            }
        }
    }

    function _unquote(v) {
        v = v.trim()
        if (v.length >= 2 && (v.charAt(0) === "\"" || v.charAt(0) === "'") &&
            v.charAt(v.length - 1) === v.charAt(0)) {
            return v.substring(1, v.length - 1)
        }
        return v
    }

    function _parse(src) {
        var lines = (src || "").split("\n")
        var map = ({})
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].trim()
            if (line === "" || line.charAt(0) === "#") continue
            var eq = line.indexOf("=")
            if (eq < 0) continue
            var key = line.substring(0, eq).trim()
            var val = _unquote(line.substring(eq + 1))
            map[key] = val
        }
        root.name       = map["NAME"]               ?? ""
        root.id         = map["ID"]                 ?? ""
        root.homeUrl    = map["HOME_URL"]           ?? ""
        root.docsUrl    = map["DOCUMENTATION_URL"]  ?? ""
        root.supportUrl = map["SUPPORT_URL"]        ?? ""
        root.bugUrl     = map["BUG_REPORT_URL"]     ?? ""
        root.privacyUrl = map["PRIVACY_POLICY_URL"] ?? ""
        root.logoName   = map["LOGO"]               ?? (map["ID"] ?? "")
        _resolveLogo()
    }

    FileView {
        path: "/etc/os-release"
        preload: true
        onLoaded: root._parse(text())
        onLoadFailed: { /* sin /etc/os-release → propiedades quedan vacías */ }
    }
}
