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
import CripertoShell 1.0

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""
    // Nombre del tema de iconos activo, resuelto en el Process de más
    // abajo (prioridad Qt: qt6ct/qt5ct/kdeglobals, fallback GTK). El
    // nombre de la propiedad se mantiene por compatibilidad con el
    // resto del código que la referencia.
    property string gtkIconTheme: "hicolor"

    readonly property string shellRoot: Quickshell.shellDir.toString().replace("file://", "")
    // Caché persistente en disco. El script lo lee/escribe atómicamente
    // (.tmp + rename) y lo invalida si el theme no coincide o pasaron
    // más de 24h. Forzamos --no-cache en install/uninstall de apps.
    readonly property string cachePath:
        (Quickshell.env("HOME") ?? "") + "/.cache/quickshell/icon-index.json"

    property var existingIcons: ({})
    property var existingNames: ({})
    property var _bestByName: ({})
    property bool ready: false
    property var _pendingSearchArgs: null
    property int _searchGen: 0

    signal resolvedChanged()

    function hasIcon(name) {
        if (!ready) return false
        if (!name) return false
        var nameLower = name.toLowerCase().trim()
        nameLower = nameLower.replace(/\.(svg|png|jpg|jpeg|xpm|ico)$/i, "")
        return !!existingNames[nameLower]
    }

    function _applyIndexOutput(rawText) {
        var iconsMap = ({})
        var namesMap = ({})
        var byName = ({})
        try {
            var parsed = JSON.parse(rawText || "{}")
            var rawUrls = parsed.urls
            if (Array.isArray(rawUrls)) {
                for (var i = 0; i < rawUrls.length; i++) {
                    var u = rawUrls[i]
                    if (!u) continue
                    iconsMap[u] = true
                    var slash = u.lastIndexOf("/")
                    var fname = slash !== -1 ? u.substring(slash + 1) : u
                    var dot = fname.lastIndexOf(".")
                    var stem = (dot !== -1 ? fname.substring(0, dot) : fname).toLowerCase()
                    if (!byName[stem]) {
                        byName[stem] = [u]
                    } else if (byName[stem].indexOf(u) === -1) {
                        byName[stem].push(u)
                    }
                }
            } else if (rawUrls && typeof rawUrls === "object") {
                iconsMap = rawUrls
                for (var keyUrl in rawUrls) {
                    if (!rawUrls[keyUrl]) continue
                    var sl = keyUrl.lastIndexOf("/")
                    var fn = sl !== -1 ? keyUrl.substring(sl + 1) : keyUrl
                    var dt = fn.lastIndexOf(".")
                    var st = (dt !== -1 ? fn.substring(0, dt) : fn).toLowerCase()
                    if (!byName[st]) {
                        byName[st] = [keyUrl]
                    } else if (byName[st].indexOf(keyUrl) === -1) {
                        byName[st].push(keyUrl)
                    }
                }
            }

            var rawNames = parsed.names
            if (Array.isArray(rawNames)) {
                for (var j = 0; j < rawNames.length; j++) {
                    if (rawNames[j]) namesMap[rawNames[j]] = true
                }
            } else if (rawNames && typeof rawNames === "object") {
                namesMap = rawNames
            }
        } catch(e) {
            iconsMap = ({})
            namesMap = ({})
            byName = ({})
        }
        root.existingIcons = iconsMap
        root.existingNames = namesMap
        root._bestByName = byName
        root._clearCandidatesCache()
        root.ready = true
        root.resolvedChanged()
    }

    function startSearch(isInitial, forceRefresh) {
        if (isInitial === true) {
            ready = false
            forceRefresh = true // Forzar escaneo real del disco en inicio/reload
        }
        // cache-path siempre: el script escribe el caché después de
        // re-escanear. --no-cache cuando se instaló/desinstaló una app
        // (señal de DesktopEntries) o cuando se llamó explícitamente.
        // Cambio de tema no necesita --no-cache: el caché lleva el
        // nombre del tema y al cambiar hay miss natural.
        var args = [ConfigIO.qsHelperBin, "icons", root.gtkIconTheme,
                    "--cache-path", root.cachePath]
        if (forceRefresh === true) args.push("--no-cache")
        root._searchGen++
        root._pendingSearchArgs = args
        findIconsLoader.active = false
        findIconsLoader.active = true
    }

    // Loader one-shot: destruye Process + StdioCollector tras parsear para no retener RAM
    Loader {
        id: findIconsLoader
        active: false
        sourceComponent: Process {
            id: findIconsProc
            readonly property int gen: root._searchGen
            command: root._pendingSearchArgs || []
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    root._applyIndexOutput(text)
                    var myGen = findIconsProc.gen
                    Qt.callLater(function() {
                        if (root._searchGen === myGen) {
                            findIconsLoader.active = false
                        }
                    })
                }
            }
            onExited: (code, status) => {
                if (code !== 0) {
                    var myGen = findIconsProc.gen
                    Qt.callLater(function() {
                        if (root._searchGen === myGen) {
                            if (!root.ready) {
                                root.ready = true
                                root.resolvedChanged()
                            }
                            findIconsLoader.active = false
                        }
                    })
                }
            }
        }
    }

    // Detecta el tema de iconos activo. Prioridad:
    // 0. QS_ICON_THEME → override manual explícito
    // 1. qs-icon-theme.txt → caché del sync GTK↔Qt (si ya corrió)
    // 2. qt6ct/qt5ct/kde → según indique $QT_QPA_PLATFORMTHEME
    // 3. qt6ct/qt5ct/kde → probados igual aunque la env var no
    //                            haya llegado al proceso del shell
    //   4. GTK (gsettings / gtk-3.0 settings.ini) → sólo si no hay
    //                            ninguna integración Qt configurada
    //   5. hicolor
    //
    // Se re-ejecuta cuando el watcher (themeConfigWatcher) detecta un
    // cambio en qt6ct.conf / qt5ct.conf / kdeglobals / gtk-3.0/settings.ini
    // o en ~/.cache/quickshell/qs-icon-theme.txt (que el Config App escribe al
    // aplicar un tema via su UI). Si el theme resuelto no cambió, no
    // re-escaneamos iconos.
    Process {
        id: themeDetectProc
        command: ["/bin/sh", "-c", `

ini_val() {
    # $1=archivo $2=seccion(sin corchetes) $3=clave
    [ -f "$1" ] || return 1
    awk -v sec="[$2]" -v key="$3" 'BEGIN{FS="="} $0==sec{in_s=1;next} /^\\[/{in_s=0} in_s && $1==key{print substr($0, length(key)+2); exit}' "$1"
}

if [ -n "$QS_ICON_THEME" ]; then
    echo "$QS_ICON_THEME"; exit 0
fi

CACHE_QS="\${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
if [ -s "$CACHE_QS/qs-icon-theme.txt" ]; then
    cat "$CACHE_QS/qs-icon-theme.txt"; exit 0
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

    // Watcher de archivos de config de tema
    // Detecta cambios en qt6ct.conf, qt5ct.conf, kdeglobals,
    // gtk-3.0/settings.ini y ~/.cache/quickshell/qs-icon-theme.txt (este último es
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
            // El sync cache está en ~/.cache/quickshell/qs-icon-theme.txt.
            if (root._lastWatchedBase !== "qs-icon-theme.txt") {
                var cacheRoot = Quickshell.env("XDG_CACHE_HOME") || ((Quickshell.env("HOME") ?? "") + "/.cache")
                var syncCache = cacheRoot + "/quickshell/qs-icon-theme.txt"
                Quickshell.execDetached(["/bin/rm", "-f", syncCache])
            }
            // Re-detectar el theme. El onStreamFinished de themeDetectProc
            // ya se encarga de comparar y re-escanear si cambió.
            themeDetectProc.running = false
            themeDetectProc.running = true
        }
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
CACHE_QS="\${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
mkdir -p "$CACHE_QS"
# touch los archivos a vigilar si no existen (para que inotifywait los
# pueda ver; inotifywait no vigila inodes que no existen)
[ -f "$HOME/.config/qt6ct/qt6ct.conf" ]      || touch "$HOME/.config/qt6ct/qt6ct.conf"
[ -f "$HOME/.config/qt5ct/qt5ct.conf" ]      || touch "$HOME/.config/qt5ct/qt5ct.conf"
[ -f "$HOME/.config/kdeglobals" ]            || touch "$HOME/.config/kdeglobals"
mkdir -p "$HOME/.config/gtk-3.0"
[ -f "$HOME/.config/gtk-3.0/settings.ini" ]  || touch "$HOME/.config/gtk-3.0/settings.ini"
[ -f "$CACHE_QS/qs-icon-theme.txt" ]         || touch "$CACHE_QS/qs-icon-theme.txt"
mkdir -p "$HOME/.local/share/icons/hicolor/scalable/apps"
PACMAN_WATCH=""
[ -f "/var/log/pacman.log" ] && PACMAN_WATCH="/var/log/pacman.log"

# Vigilar los DIRECTORIOS. --format "%w%f %e" da el path completo del
# archivo afectado + eventos, separados por TAB.
exec inotifywait -m -q -e close_write,create,moved_to,delete \
    --include '(\.(svg|png)|qt6ct\.conf|qt5ct\.conf|kdeglobals|settings\.ini|qs-icon-theme\.txt|pacman\.log)$' \
    "$HOME/.config/qt6ct/" \
    "$HOME/.config/qt5ct/" \
    "$HOME/.config/" \
    "$HOME/.config/gtk-3.0/" \
    "$CACHE_QS/" \
    "$HOME/.local/share/icons/hicolor/scalable/apps/" \
    $PACMAN_WATCH 2>/dev/null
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
                if (fname === "pacman.log" || fname.endsWith(".svg") || fname.endsWith(".png")) {
                    searchDebounceTimer.restart()
                    return
                }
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
        root._searchGen++
        if (themeConfigWatcher.running) themeConfigWatcher.running = false
        if (findIconsLoader.active)     findIconsLoader.active     = false
        if (themeDetectProc.running)    themeDetectProc.running    = false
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

    // Almacén interno no-reactivo para evitar binding loops al cachear desde bindings de Image.source
    readonly property var _candidatesStore: ({ map: {}, order: [] })
    readonly property int _maxCandidatesCache: 500

    function _clearCandidatesCache() {
        var m = root._candidatesStore.map
        for (var k in m) delete m[k]
        root._candidatesStore.order.length = 0
    }

    function _cacheCandidates(key, val) {
        var store = root._candidatesStore
        if (!(key in store.map)) {
            if (store.order.length >= root._maxCandidatesCache) {
                var oldest = store.order.shift()
                if (oldest !== undefined) delete store.map[oldest]
            }
            store.order.push(key)
        }
        store.map[key] = val
    }

    // Devuelve lista de URLs candidatas para `name`.
    // Cadena: tema activo (Qt-first, ver gtkIconTheme) → heredados → hicolor → pixmaps.
    function candidates(name) {
        if (!name) return []
        var cacheKey = name.toString().trim()
        var cacheMap = root._candidatesStore.map
        if (cacheKey in cacheMap) {
            return cacheMap[cacheKey]
        }
        if (!root.ready) return []

        var b = cacheKey.replace(/\.(svg|png|jpg|jpeg|xpm|ico)$/i, "")
        var bl = b.toLowerCase()
        var lastDot = bl.lastIndexOf(".")
        var lastSeg = (lastDot !== -1 && lastDot < bl.length - 1) ? bl.substring(lastDot + 1) : ""

        // Fast path: si el nombre no existe en el índice del tema, retornar de inmediato
        var hasAny = root.hasIcon(b) || root.hasIcon(bl)
        if (!hasAny && lastSeg && root.hasIcon(lastSeg)) hasAny = true

        if (!hasAny) {
            root._cacheCandidates(cacheKey, [])
            return []
        }

        var keys = [bl, bl + "-symbolic"]
        if (lastSeg && lastSeg !== bl) {
            keys.push(lastSeg)
            keys.push(lastSeg + "-symbolic")
        }

        var filtered = []
        var seen = ({})
        for (var ki = 0; ki < keys.length; ki++) {
            var list = root._bestByName[keys[ki]]
            if (!list) continue
            for (var li = 0; li < list.length; li++) {
                var url = list[li]
                if (!seen[url]) {
                    seen[url] = true
                    filtered.push(url)
                }
            }
        }

        root._cacheCandidates(cacheKey, filtered)
        return filtered
    }
}
