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
    //
    // Se re-ejecuta cuando el watcher (themeConfigWatcher) detecta un
    // cambio en qt6ct.conf / qt5ct.conf / kdeglobals / gtk-3.0/settings.ini
    // o en ~/.cache/qs-icon-theme.txt (que el Config App escribe al
    // aplicar un tema via su UI). Si el theme resuelto no cambió, no
    // re-escaneamos iconos.
    Process {
        id: themeDetectProc
        command: ["/bin/sh", "-c", `

ini_val() {
    # $1=archivo $2=seccion(sin corchetes) $3=clave
    # Usamos grep en vez de awk para evitar regex chars que QML
    # interpreta como escapes (\\d, \\xNN) en el template literal.
    # Estrategia: encontrar la seccion, tomar la primera clave dentro.
    [ -f "$1" ] || return 1
    grep -A 9999 "^\\[$2\\]" "$1" 2>/dev/null \
        | grep "^$3=" \
        | head -1 \
        | cut -d= -f2-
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
                if (v && v !== root.gtkIconTheme) {
                    // Theme realment cambió → re-escaneo. La cache del
                    // script usa el nombre del theme como key, así que
                    // el miss es natural y se re-indexa para el nuevo.
                    root.gtkIconTheme = v
                    root.startSearch(true)
                } else if (!root.ready) {
                    // Primera detección: aún si el theme "coincide" con
                    // el default (hicolor), necesitamos el primer escaneo.
                    root.startSearch(true)
                }
            }
        }
    }

    // ── Watcher de archivos de config de tema ─────────────────────────────────
    // Detecta cambios en qt6ct.conf, qt5ct.conf, kdeglobals,
    // gtk-3.0/settings.ini y ~/.cache/qs-icon-theme.txt (este último es
    // el que escribe el Config App al aplicar un tema via UI).
    //
    // Por qué vigilar DIRECTORIOS y no los archivos: `sed -i`, los
    // editores, y muchas herramientas hacen "atomic save" (crean un
    // tempfile + rename). Esto reemplaza el inodo del archivo original
    // sin disparar close_write sobre el path. Vigilar el directorio
    // captura los CREATE/CLOSE_WRITE del tempfile Y los MOVED_TO del
    // rename. Filtramos por nombre para no reaccionar a otros archivos
    // en el mismo directorio.
    //
    // Por qué inotifywait y no FileView (QFileSystemWatcher): el watcher
    // de Qt pierde el watch en algunos casos de replace, y consume más
    // CPU. inotifywait a nivel kernel es robusto.
    property int _themeWatchFailures: 0
    property string _lastWatchedBase: ""
    Timer {
        id: themeWatchRestartTimer
        interval: 5000
        running: false
        repeat: false
        onTriggered: themeConfigWatcher.running = true
    }
    Timer {
        id: themeWatchDebounce
        interval: 300
        running: false
        repeat: false
        onTriggered: {
            // Si lo que cambió fue un config real (qt6ct.conf, kdeglobals,
            // gtk-3.0/settings.ini) y NO el sync cache del Config App,
            // invalidar el sync cache: tiene prioridad 1 en la detección
            // y un valor stale enmascararía el cambio real.
            // El sync cache está en ~/.cache/qs-icon-theme.txt.
            if (root._lastWatchedBase !== "qs-icon-theme.txt") {
                var syncCache = (Quickshell.env("HOME") ?? "") + "/.cache/qs-icon-theme.txt"
                try { Qt.resolvedUrl("file://" + syncCache) } catch(e) {}
                // Borrar via un Process ephemeral para no bloquear el UI thread
                rmSyncCacheProc.command = ["/bin/rm", "-f", syncCache]
                rmSyncCacheProc.running = false
                rmSyncCacheProc.running = true
            }
            // Re-detectar el theme. El onStreamFinished de themeDetectProc
            // ya se encarga de comparar y re-escanear si cambió.
            themeDetectProc.running = false
            themeDetectProc.running = true
        }
    }
    Process {
        id: rmSyncCacheProc
        command: ["/bin/rm", "-f", "/dev/null"]
        running: false
    }
    // Archivos que nos interesan. El watcher emite líneas tipo
    // "DIR CREATE|CLOSE_WRITE|MOVED_TO filename" — matcheamos basename.
    readonly property var _watchedBasenames: ({
        "qt6ct.conf":         true,
        "qt5ct.conf":         true,
        "kdeglobals":         true,
        "settings.ini":       true,
        "qs-icon-theme.txt":  true
    })
    Process {
        id: themeConfigWatcher
        command: ["/bin/sh", "-c", `
mkdir -p "$HOME/.cache/quickshell"
# touch los archivos a vigilar si no existen (para que inotifywait los
# pueda ver; inotifywait no vigila inodes que no existen)
[ -f "$HOME/.config/qt6ct/qt6ct.conf" ]      || touch "$HOME/.config/qt6ct/qt6ct.conf"
[ -f "$HOME/.config/qt5ct/qt5ct.conf" ]      || touch "$HOME/.config/qt5ct/qt5ct.conf"
[ -f "$HOME/.config/kdeglobals" ]            || touch "$HOME/.config/kdeglobals"
mkdir -p "$HOME/.config/gtk-3.0"
[ -f "$HOME/.config/gtk-3.0/settings.ini" ]  || touch "$HOME/.config/gtk-3.0/settings.ini"
[ -f "$HOME/.cache/qs-icon-theme.txt" ]      || touch "$HOME/.cache/qs-icon-theme.txt"

# Vigilar los DIRECTORIOS. --format "%w%f %e" da el path completo del
# archivo afectado + eventos, separados por TAB.
exec inotifywait -m -q -e close_write,create,moved_to,delete \
    "$HOME/.config/qt6ct/" \
    "$HOME/.config/qt5ct/" \
    "$HOME/.config/" \
    "$HOME/.config/gtk-3.0/" \
    "$HOME/.cache/" 2>/dev/null
        `]
        running: true
        // StdioCollector (no SplitParser) para recibir lineas completas con TABs
        // o espacios — SplitParser parte por newline, lo que está bien.
        stdout: SplitParser {
            onRead: function(line) {
                if (!line) return
                // Formato: "DIR EVENT filename" o "DIR EVENT,OTHER filename"
                // Filtramos por basename. Como varios archivos en el
                // directorio pueden dispararse, el debounce los colapsa.
                var parts = line.split(/\s+/)
                if (parts.length < 3) return
                var fname = parts[parts.length - 1]
                if (root._watchedBasenames[fname]) {
                    // Trackear qué archivo disparó el evento más reciente
                    // para que el onTriggered del debounce sepa si fue
                    // el sync cache (no invalidar) o un config real
                    // (invalidar el sync cache para que no enmascare).
                    root._lastWatchedBase = fname
                    themeWatchDebounce.restart()
                }
            }
        }
        onRunningChanged: {
            if (running) {
                _themeWatchFailures = 0
            }
        }
        onExited: {
            _themeWatchFailures++
            if (_themeWatchFailures <= 3) {
                themeWatchRestartTimer.start()
            } else {
                console.warn("[IconResolver] themeConfigWatcher falló "
                    + _themeWatchFailures + " veces (¿inotifywait no instalado?). "
                    + "Los cambios de tema en runtime no se detectarán.")
            }
        }
    }

    Component.onDestruction: {
        if (themeConfigWatcher.running) themeConfigWatcher.running = false
        if (findIconsProc.running)      findIconsProc.running      = false
        if (themeDetectProc.running)    themeDetectProc.running    = false
        if (rmSyncCacheProc.running)    rmSyncCacheProc.running    = false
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
                    // CRÍTICO: generar URLs en AMBAS estructuras de
                    // directorios porque distintos themes usan convenciones
                    // diferentes:
                    //   Antigua (hicolor):       <theme>/<size>/<category>/
                    //   Moderna (KDE / user's):  <theme>/<category>/<size>/
                    // El script Python indexa las dos (escanea on-disk), pero
                    // aquí tenemos que generar AMBAS formas para que el
                    // filtro existingIcons[url] matchee. Si solo generamos
                    // la antigua, los themes KDE (Win11-black-dark,
                    // Tela-red, etc.) no devuelven candidatos aunque
                    // existan los archivos → la app cae al image://icon/
                    // genérico o al fallback "primera letra".
                    var prefixOld    = bases[di] + themes[ti] + "/" + sizes[si] + "/apps/"
                    var prefixModern = bases[di] + themes[ti] + "/apps/" + sizes[si] + "/"
                    for (var vi = 0; vi < variants.length; vi++) {
                        var v = variants[vi]
                        srcs.push(prefixOld    + v + ".svg")
                        srcs.push(prefixOld    + v + ".png")
                        srcs.push(prefixModern + v + ".svg")
                        srcs.push(prefixModern + v + ".png")
                        // En /symbolic/apps/ los archivos suelen llevar
                        // sufijo -symbolic en el nombre. Cubrimos ambos.
                        if (sizes[si] === "symbolic") {
                            srcs.push(prefixOld    + v + "-symbolic.svg")
                            srcs.push(prefixOld    + v + "-symbolic.png")
                            srcs.push(prefixModern + v + "-symbolic.svg")
                            srcs.push(prefixModern + v + "-symbolic.png")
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

    Component.onDestruction: {
        if (themeConfigWatcher.running) themeConfigWatcher.running = false
    }
}
