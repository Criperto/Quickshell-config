// IconResolver.qml — resuelve nombre/class de app → URL de ícono.
// Estrategia:
//   1. Detectar el tema de iconos activo priorizando la fuente Qt
//      (qt6ct/qt5ct/kdeglobals — la misma que usa internamente el
//      provider image://icon/ de Quickshell), cayendo a GTK sólo si
//      no hay integración Qt configurada en el sistema.
//   2. Cadena de candidatos <tema activo> → hicolor → pixmaps.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""
    // Nombre del tema de iconos activo, resuelto en el Process de más
    // abajo (prioridad Qt: qt6ct/qt5ct/kdeglobals, fallback GTK). El
    // nombre de la propiedad se mantiene por compatibilidad con el
    // resto del código que la referencia.
    property string gtkIconTheme: "hicolor"

    readonly property string shellRoot: Quickshell.shellDir.toString().replace("file://", "")
    readonly property string findIconsScript: shellRoot + "/scripts/find-existing-icons.py"
    // Caché persistente en disco. El script lo lee/escribe atómicamente
    // (.tmp + rename) y lo invalida si el theme no coincide o pasaron
    // más de 24h. Forzamos --no-cache en install/uninstall de apps.
    readonly property string cachePath:
        (Quickshell.env("HOME") ?? "") + "/.cache/quickshell/icon-index.json"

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

    function startSearch(isInitial, forceRefresh) {
        if (isInitial === true) {
            ready = false
        }
        // --cache-path siempre: el script escribe el caché después de
        // re-escanear. --no-cache cuando se instaló/desinstaló una app
        // (señal de DesktopEntries) o cuando se llamó explícitamente.
        // Cambio de tema no necesita --no-cache: el caché lleva el
        // nombre del tema y al cambiar hay miss natural.
        var args = ["python3", findIconsScript, root.gtkIconTheme,
                    "--cache-path", root.cachePath]
        if (forceRefresh === true) args.push("--no-cache")
        findIconsProc.command = args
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

    // Detecta el tema de iconos activo. Prioridad:
    //   0. QS_ICON_THEME       → override manual explícito
    //   1. qs-icon-theme.txt   → caché del sync GTK↔Qt (si ya corrió)
    //   2. qt6ct/qt5ct/kde     → según indique $QT_QPA_PLATFORMTHEME
    //   3. qt6ct/qt5ct/kde     → probados igual aunque la env var no
    //                            haya llegado al proceso del shell
    //   4. GTK (gsettings / gtk-3.0 settings.ini) → sólo si no hay
    //                            ninguna integración Qt configurada
    //   5. hicolor
    Process {
        command: ["/bin/sh", "-c", `
ini_val() {
    # $1=archivo $2=seccion(sin corchetes) $3=clave
    [ -f "$1" ] || return 1
    awk -F'=' -v section="[$2]" -v key="$3" '
        { sub(/\r$/, "") }
        $0 == section { insec=1; next }
        /^\[/ { insec=0 }
        insec && $1 == key && $2 != "" { print $2; exit }
    ' "$1"
}

if [ -n "$QS_ICON_THEME" ]; then
    echo "$QS_ICON_THEME"; exit 0
fi

if [ -s "$HOME/.cache/qs-icon-theme.txt" ]; then
    cat "$HOME/.cache/qs-icon-theme.txt"; exit 0
fi

case "$QT_QPA_PLATFORMTHEME" in
    *qt6ct*) v=$(ini_val "$HOME/.config/qt6ct/qt6ct.conf" Appearance icon_theme) ;;
    *qt5ct*) v=$(ini_val "$HOME/.config/qt5ct/qt5ct.conf" Appearance icon_theme) ;;
    *kde*)   v=$(ini_val "$HOME/.config/kdeglobals" Icons Theme) ;;
esac
[ -n "$v" ] && { echo "$v"; exit 0; }

v=$(ini_val "$HOME/.config/qt6ct/qt6ct.conf" Appearance icon_theme)
[ -n "$v" ] && { echo "$v"; exit 0; }
v=$(ini_val "$HOME/.config/qt5ct/qt5ct.conf" Appearance icon_theme)
[ -n "$v" ] && { echo "$v"; exit 0; }
v=$(ini_val "$HOME/.config/kdeglobals" Icons Theme)
[ -n "$v" ] && { echo "$v"; exit 0; }

v=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'")
[ -n "$v" ] && { echo "$v"; exit 0; }
v=$(grep '^gtk-icon-theme-name' "$HOME/.config/gtk-3.0/settings.ini" 2>/dev/null | cut -d= -f2)
[ -n "$v" ] && { echo "$v"; exit 0; }

echo hicolor
        `]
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
        // valuesChanged se dispara al instalar/desinstalar una app
        // (la librería DesktopEntries re-escanea /usr/share/applications
        // y similares). En ese caso forzamos --no-cache para que la
        // próxima corrida traiga los iconos de las apps nuevas
        // (no estarán en el caché porque el escaneo previo era
        // anterior al install). El debounceTimer evita spam cuando
        // llegan varios events seguidos.
        function onValuesChanged() {
            if (root.ready) {
                searchDebounceTimer.restart()
            }
        }
    }

    Timer {
        id: searchDebounceTimer
        interval: 500
        running: false
        repeat: false
        onTriggered: {
            root.startSearch(false, true)
        }
    }

    // Devuelve lista de URLs candidatas para `name`.
    // Cadena: tema activo (Qt-first, ver gtkIconTheme) → hicolor.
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
        // 'symbolic' al final: en muchos temas los iconos full-color NO
        // existen pero los symbolic sí (p.ej. Win11-black-dark para
        // Nautilus). El sufijo -symbolic se prueba aparte más abajo.
        var sizes = ["scalable","256x256","128x128","96x96",
                     "64x64","48x48","32x32","22x22","16x16","symbolic"]

        for (var ti = 0; ti < themes.length; ti++) {
            for (var di = 0; di < bases.length; di++) {
                for (var si = 0; si < sizes.length; si++) {
                    var prefix = bases[di] + themes[ti] + "/" + sizes[si] + "/apps/"
                    for (var vi = 0; vi < variants.length; vi++) {
                        var v = variants[vi]
                        srcs.push(prefix + v + ".svg")
                        srcs.push(prefix + v + ".png")
                        // En /symbolic/apps/ los archivos suelen llevar
                        // sufijo -symbolic en el nombre. Cubrimos ambos.
                        if (sizes[si] === "symbolic") {
                            srcs.push(prefix + v + "-symbolic.svg")
                            srcs.push(prefix + v + "-symbolic.png")
                        }
                    }
                }
            }
        }

        for (var vi2 = 0; vi2 < variants.length; vi2++) {
            srcs.push("file:///usr/share/pixmaps/" + variants[vi2] + ".svg")
            srcs.push("file:///usr/share/pixmaps/" + variants[vi2] + ".png")
        }

        if (!root.ready) {
            return []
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
